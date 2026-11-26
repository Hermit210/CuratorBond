// SPDX-License-Identifier: MIT
pragma solidity ^0.8.26;

import {Hooks} from "@uniswap/v4-core/src/libraries/Hooks.sol";
import {IPoolManager} from "@uniswap/v4-core/src/interfaces/IPoolManager.sol";
import {IHooks} from "@uniswap/v4-core/src/interfaces/IHooks.sol";
import {PoolId, PoolIdLibrary} from "@uniswap/v4-core/src/types/PoolId.sol";
import {PoolKey} from "@uniswap/v4-core/src/types/PoolKey.sol";
import {Currency} from "@uniswap/v4-core/src/types/Currency.sol";
import {TickMath} from "@uniswap/v4-core/src/libraries/TickMath.sol";
import {StateLibrary} from "@uniswap/v4-core/src/libraries/StateLibrary.sol";
import {LiquidityAmounts} from "@uniswap/v4-core/test/utils/LiquidityAmounts.sol";
import {Constants} from "@uniswap/v4-core/test/utils/Constants.sol";
import {MockERC20} from "solmate/src/test/utils/mocks/MockERC20.sol";

import {CuratorBondHook} from "../../src/CuratorBondHook.sol";
import {CuratorVault} from "../../src/CuratorVault.sol";
import {Mandate} from "../../src/interfaces/ICuratorBond.sol";
import {SettlementOracle} from "../../src/oracle/SettlementOracle.sol";
import {MockAggregatorV3} from "../mocks/MockAggregatorV3.sol";
import {BaseTest} from "../utils/BaseTest.sol";

/// @notice Reproducible end-to-end prototype demo covering registration, LP deposit,
///         rebalance, swap activity, epoch settlement, HWM/alpha fee accrual,
///         curator fee claim, loss/recovery HWM preservation, and LP withdrawal.
contract CuratorBondE2EDemoTest is BaseTest {
    using PoolIdLibrary for PoolKey;
    using StateLibrary for IPoolManager;

    int256 private constant INITIAL_FEED_ANSWER = 1e8;
    uint128 private constant POSITION_LIQUIDITY = 1e18;

    CuratorBondHook private hook;
    CuratorVault private vault;
    SettlementOracle private oracle;
    MockAggregatorV3 private feed0;
    MockAggregatorV3 private feed1;
    MockAggregatorV3 private bondFeed;
    MockERC20 private bondToken;
    Currency private currency0;
    Currency private currency1;
    PoolKey private poolKey;
    PoolId private poolId;
    address private curator = address(0xCAFE);
    uint80 private roundId = 1;

    function setUp() public {
        vm.warp(10 days);
        deployArtifactsAndLabel();
        (currency0, currency1) = deployCurrencyPair();

        bondToken = new MockERC20("Curator Bond", "CBOND", 18);
        bondToken.mint(curator, 20_000 ether);

        feed0 = new MockAggregatorV3(8);
        feed1 = new MockAggregatorV3(8);
        bondFeed = new MockAggregatorV3(8);
        feed0.setRound(roundId, INITIAL_FEED_ANSWER, block.timestamp, block.timestamp, roundId);
        feed1.setRound(roundId, INITIAL_FEED_ANSWER, block.timestamp, block.timestamp, roundId);
        bondFeed.setRound(roundId, INITIAL_FEED_ANSWER, block.timestamp, block.timestamp, roundId);
        oracle = new SettlementOracle(
            Currency.unwrap(currency0), Currency.unwrap(currency1), address(bondToken), feed0, feed1, bondFeed
        );

        address flags =
            address(uint160(Hooks.BEFORE_ADD_LIQUIDITY_FLAG | Hooks.BEFORE_REMOVE_LIQUIDITY_FLAG) ^ (0x5555 << 144));
        bytes memory args = abi.encode(poolManager, bondToken, 100 ether, 1 ether, uint64(7 days));
        deployCodeTo("CuratorBondHook.sol:CuratorBondHook", args, flags);
        hook = CuratorBondHook(flags);

        poolKey = PoolKey(currency0, currency1, 3000, 60, IHooks(address(hook)));
        poolId = poolKey.toId();
        poolManager.initialize(poolKey, Constants.SQRT_PRICE_1_1);

        vault = new CuratorVault(poolManager, curator, address(this), oracle);

        MockERC20(Currency.unwrap(currency0)).approve(address(vault), type(uint256).max);
        MockERC20(Currency.unwrap(currency1)).approve(address(vault), type(uint256).max);
    }

    function testEndToEndPrototypeLifecycle() public {
        // 1. Curator registers vault and posts required bond
        Mandate memory mandate =
            Mandate({maxRangeWidthTicks: 1200, maxRebalancesPerEpoch: 10, feeBps: 1000, maxSlashBpsPerEpoch: 1000});
        uint256 requiredBond = hook.requiredBond(mandate);
        vm.startPrank(curator);
        bondToken.approve(address(hook), requiredBond);
        hook.register(address(vault), poolId, mandate);
        vm.stopPrank();
        assertEq(bondToken.balanceOf(address(hook)), requiredBond);

        // 2. LP/Curator deposits capital and initializes [-600, 600] position + twin baseline
        (uint256 dep0Max, uint256 dep1Max) = _amountsForPosition(-600, 600, POSITION_LIQUIDITY);
        vm.prank(curator);
        vault.depositAndAddLiquidity(poolKey, -600, 600, POSITION_LIQUIDITY, dep0Max, dep1Max);
        uint64 epoch1 = vault.currentTwinEpochStart();

        // 3. Epoch 1: Curator concentrates into [-120, 120] and swaps generate positive alpha
        (uint256 reb0Max, uint256 reb1Max) = _amountsForPosition(-120, 120, POSITION_LIQUIDITY * 2);
        vm.prank(curator);
        vault.rebalance(-120, 120, POSITION_LIQUIDITY * 2, reb0Max, reb1Max);

        _swap(0.002e18, true);
        _swap(0.002e18, false);
        _swap(0.002e18, true);
        _swap(0.002e18, false);

        // 4. Epoch 1 expires -> permissionless settlement -> HWM & 10% alpha fee accrued
        vm.warp(uint256(epoch1) + hook.epochLength());
        _syncOracle();
        int256 alpha1 = vault.settleEpoch();
        assertGt(alpha1, 0);

        CuratorVault.EpochSettlement memory s1 = vault.getEpochSettlement(epoch1);
        assertGt(s1.feeUsdWad, 0);
        (,, int256 cum1, int256 hwm1,,,) = hook.curators(curator);
        assertEq(cum1, alpha1);
        assertEq(hwm1, alpha1);

        // 5. Epoch 2: Roll into Epoch 2 on [-600, 600], then rebalance out-of-range [1200, 1800] -> negative alpha -> 0 fee, HWM preserved
        (uint256 r2Start0, uint256 r2Start1) = _amountsForPosition(-600, 600, POSITION_LIQUIDITY);
        vm.prank(curator);
        vault.rebalance(-600, 600, POSITION_LIQUIDITY, r2Start0, r2Start1);
        uint64 epoch2 = vault.currentTwinEpochStart();

        (uint256 r2_0, uint256 r2_1) = _amountsForPosition(1200, 1800, POSITION_LIQUIDITY);
        vm.prank(curator);
        vault.rebalance(1200, 1800, POSITION_LIQUIDITY, r2_0, r2_1);

        // Curator can claim funded fees from Epoch 1 mid-Epoch 2 without breaking comparability
        if (vault.claimableFees0() > 0 || vault.claimableFees1() > 0) {
            vm.prank(curator);
            vault.claimFees();
        }

        _swap(0.002e18, true);
        _swap(0.002e18, false);
        vm.warp(uint256(epoch2) + hook.epochLength());
        _syncOracle();
        int256 alpha2 = vault.settleEpoch();
        assertLt(alpha2, 0);

        CuratorVault.EpochSettlement memory s2 = vault.getEpochSettlement(epoch2);
        assertEq(s2.feeUsdWad, 0);
        assertGt(s2.slashAmount, 0);
        assertEq(vault.claimableSlashedBond(), s2.slashAmount);
        (,, int256 cum2, int256 hwm2,,,) = hook.curators(curator);
        assertEq(cum2, alpha1 + alpha2);
        assertEq(hwm2, hwm1); // HWM never decreases

        // 6. LP withdraws all -> receives LP assets; any remaining curator fees and slashed bond stay reserved and claimable
        vault.withdrawAll();
        assertEq(vault.positionLiquidity(), 0);
        assertEq(vault.totalShares(), 0);
        assertEq(vault.claimSlashedBond(), s2.slashAmount);
        assertEq(vault.claimableSlashedBond(), 0);

        if (vault.claimableFees0() > 0 || vault.claimableFees1() > 0) {
            vm.prank(curator);
            vault.claimFees();
        }
        assertEq(vault.claimableFees0(), 0);
        assertEq(vault.claimableFees1(), 0);
        assertEq(vault.accruedFeeLiability0(), 0);
        assertEq(vault.accruedFeeLiability1(), 0);
    }

    function _amountsForPosition(int24 tickLower, int24 tickUpper, uint128 liquidity)
        private
        view
        returns (uint256 amount0Max, uint256 amount1Max)
    {
        (uint160 sqrtPriceX96,,,) = poolManager.getSlot0(poolId);
        (amount0Max, amount1Max) = LiquidityAmounts.getAmountsForLiquidity(
            sqrtPriceX96, TickMath.getSqrtPriceAtTick(tickLower), TickMath.getSqrtPriceAtTick(tickUpper), liquidity
        );
        amount0Max += 4;
        amount1Max += 4;
    }

    function _swap(uint256 amountIn, bool zeroForOne) private {
        swapRouter.swapExactTokensForTokens({
            amountIn: amountIn,
            amountOutMin: 0,
            zeroForOne: zeroForOne,
            poolKey: poolKey,
            hookData: Constants.ZERO_BYTES,
            receiver: address(this),
            deadline: block.timestamp + 1
        });
    }

    function _syncOracle() private {
        (uint160 sqrtPriceX96,,,) = poolManager.getSlot0(poolId);
        uint256 price0Answer = oracle.poolPriceToken1PerToken0Wad(sqrtPriceX96) / 1e10;
        roundId += 1;
        feed0.setRound(roundId, int256(price0Answer), block.timestamp, block.timestamp, roundId);
        feed1.setRound(roundId, INITIAL_FEED_ANSWER, block.timestamp, block.timestamp, roundId);
        bondFeed.setRound(roundId, INITIAL_FEED_ANSWER, block.timestamp, block.timestamp, roundId);
    }
}
