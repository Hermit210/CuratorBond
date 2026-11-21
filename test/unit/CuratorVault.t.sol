// SPDX-License-Identifier: MIT
pragma solidity ^0.8.26;

import {Hooks} from "@uniswap/v4-core/src/libraries/Hooks.sol";
import {IPoolManager} from "@uniswap/v4-core/src/interfaces/IPoolManager.sol";
import {IHooks} from "@uniswap/v4-core/src/interfaces/IHooks.sol";
import {PoolId, PoolIdLibrary} from "@uniswap/v4-core/src/types/PoolId.sol";
import {PoolKey} from "@uniswap/v4-core/src/types/PoolKey.sol";
import {Currency, CurrencyLibrary} from "@uniswap/v4-core/src/types/Currency.sol";
import {TickMath} from "@uniswap/v4-core/src/libraries/TickMath.sol";
import {StateLibrary} from "@uniswap/v4-core/src/libraries/StateLibrary.sol";
import {LiquidityAmounts} from "@uniswap/v4-core/test/utils/LiquidityAmounts.sol";
import {Constants} from "@uniswap/v4-core/test/utils/Constants.sol";
import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import {MockERC20} from "solmate/src/test/utils/mocks/MockERC20.sol";

import {CuratorBondHook} from "../../src/CuratorBondHook.sol";
import {CuratorVault} from "../../src/CuratorVault.sol";
import {Mandate} from "../../src/interfaces/ICuratorBond.sol";
import {BaseTest} from "../utils/BaseTest.sol";

contract CuratorVaultTest is BaseTest {
    using CurrencyLibrary for Currency;
    using PoolIdLibrary for PoolKey;
    using StateLibrary for IPoolManager;

    uint128 private constant POSITION_LIQUIDITY = 1e18;
    int24 private constant TICK_LOWER = -60;
    int24 private constant TICK_UPPER = 60;

    Currency private currency0;
    Currency private currency1;
    MockERC20 private bondToken;
    CuratorBondHook private hook;
    CuratorVault private vault;
    PoolKey private poolKey;
    PoolId private poolId;
    address private curator;

    function setUp() public {
        deployArtifactsAndLabel();
        (currency0, currency1) = deployCurrencyPair();

        curator = address(0xCAFE);
        bondToken = new MockERC20("Bond", "BOND", 18);
        bondToken.mint(curator, 10_000 ether);

        address hookAddress = address(
            uint160(Hooks.BEFORE_ADD_LIQUIDITY_FLAG | Hooks.BEFORE_REMOVE_LIQUIDITY_FLAG) ^ (uint160(0x4444) << 144)
        );
        bytes memory constructorArgs = abi.encode(poolManager, bondToken, 100 ether, 0.1 ether, uint64(7 days));
        deployCodeTo("CuratorBondHook.sol:CuratorBondHook", constructorArgs, hookAddress);
        hook = CuratorBondHook(hookAddress);

        vault = new CuratorVault(poolManager, curator, address(this));
        poolKey = PoolKey(currency0, currency1, 3000, 60, IHooks(address(hook)));
        poolId = poolKey.toId();

        vm.prank(curator);
        bondToken.approve(address(hook), type(uint256).max);
        vm.prank(curator);
        hook.register(address(vault), poolId, _mandate());

        poolManager.initialize(poolKey, Constants.SQRT_PRICE_1_1);
        MockERC20(Currency.unwrap(currency0)).approve(address(vault), type(uint256).max);
        MockERC20(Currency.unwrap(currency1)).approve(address(vault), type(uint256).max);
    }

    function testCuratorDepositsAndCreatesPositionThroughPoolManagerUnlock() public {
        _depositAndAddLiquidity();

        bytes32 salt = vault.positionSalt();
        (uint128 positionLiquidity,,) =
            poolManager.getPositionInfo(poolId, address(vault), TICK_LOWER, TICK_UPPER, salt);
        assertEq(positionLiquidity, POSITION_LIQUIDITY);
        assertEq(vault.positionLiquidity(), POSITION_LIQUIDITY);
        assertEq(vault.sharesOf(address(this)), POSITION_LIQUIDITY);
        assertEq(vault.totalShares(), POSITION_LIQUIDITY);
        assertEq(hook.registeredVault(address(vault)), true);

        (,,,, uint24 rebalances,,) = hook.curators(curator);
        assertEq(rebalances, 3);
        assertEq(MockERC20(Currency.unwrap(currency0)).balanceOf(address(vault)), 0);
        assertEq(MockERC20(Currency.unwrap(currency1)).balanceOf(address(vault)), 0);
    }

    function testInitializesTwinAnchorsAndRecordsTheEpochPosition() public {
        _depositAndAddLiquidity();

        uint64 epochStart = vault.currentTwinEpochStart();
        CuratorVault.TwinPosition memory twin = vault.getTwinPosition(epochStart);
        assertEq(epochStart, _hookEpochStart());
        assertEq(PoolId.unwrap(twin.poolId), PoolId.unwrap(poolId));
        assertEq(twin.tickLower, TICK_LOWER);
        assertEq(twin.tickUpper, TICK_UPPER);
        assertEq(twin.liquidity, POSITION_LIQUIDITY);
        assertTrue(vault.isTwinAnchorInitialized(poolId, -600, 600));
        assertTrue(vault.isTwinAnchorInitialized(poolId, TICK_LOWER, TICK_UPPER));

        _assertAnchorLiquidity(-600, 600);
        _assertAnchorLiquidity(TICK_LOWER, TICK_UPPER);

        (uint256 feeGrowth0, uint256 feeGrowth1) = poolManager.getFeeGrowthInside(poolId, TICK_LOWER, TICK_UPPER);
        assertEq(twin.feeGrowthInside0StartX128, feeGrowth0);
        assertEq(twin.feeGrowthInside1StartX128, feeGrowth1);
    }

    function testAnchorFundingIsIncludedInDepositMaxima() public {
        (uint256 amount0Max, uint256 amount1Max) = LiquidityAmounts.getAmountsForLiquidity(
            Constants.SQRT_PRICE_1_1,
            TickMath.getSqrtPriceAtTick(TICK_LOWER),
            TickMath.getSqrtPriceAtTick(TICK_UPPER),
            POSITION_LIQUIDITY
        );
        amount0Max += 1;
        amount1Max += 1;
        uint256 balance0Before = MockERC20(Currency.unwrap(currency0)).balanceOf(address(this));
        uint256 balance1Before = MockERC20(Currency.unwrap(currency1)).balanceOf(address(this));

        vm.expectRevert(CuratorVault.InsufficientTokenFunding.selector);
        vm.prank(curator);
        vault.depositAndAddLiquidity(poolKey, TICK_LOWER, TICK_UPPER, POSITION_LIQUIDITY, amount0Max, amount1Max);

        assertEq(poolManager.getLiquidity(poolId), 0);
        assertEq(vault.totalShares(), 0);
        assertEq(MockERC20(Currency.unwrap(currency0)).balanceOf(address(this)), balance0Before);
        assertEq(MockERC20(Currency.unwrap(currency1)).balanceOf(address(this)), balance1Before);
    }

    function testCuratorRebalanceLeavesPassiveTwinAndAnchorUnchanged() public {
        _depositAndAddLiquidity();
        uint64 epochStart = vault.currentTwinEpochStart();
        CuratorVault.TwinPosition memory twinBefore = vault.getTwinPosition(epochStart);
        (uint256 amount0Max, uint256 amount1Max) = _amountsForPosition(-120, 120, POSITION_LIQUIDITY);

        vm.prank(curator);
        vault.rebalance(-120, 120, POSITION_LIQUIDITY, amount0Max, amount1Max);

        CuratorVault.TwinPosition memory twinAfter = vault.getTwinPosition(epochStart);
        assertEq(twinAfter.tickLower, twinBefore.tickLower);
        assertEq(twinAfter.tickUpper, twinBefore.tickUpper);
        assertEq(twinAfter.liquidity, twinBefore.liquidity);
        assertEq(twinAfter.feeGrowthInside0StartX128, twinBefore.feeGrowthInside0StartX128);
        assertEq(twinAfter.feeGrowthInside1StartX128, twinBefore.feeGrowthInside1StartX128);
        assertEq(vault.positionTickLower(), -120);
        assertEq(vault.positionTickUpper(), 120);

        (uint128 oldLiquidity,,) =
            poolManager.getPositionInfo(poolId, address(vault), TICK_LOWER, TICK_UPPER, vault.positionSalt());
        (uint128 newLiquidity,,) = poolManager.getPositionInfo(poolId, address(vault), -120, 120, vault.positionSalt());
        assertEq(oldLiquidity, 0);
        assertEq(newLiquidity, POSITION_LIQUIDITY);
        _assertAnchorLiquidity(TICK_LOWER, TICK_UPPER);
    }

    function testTwinFeeGrowthMatchesStateLibraryAcrossBoundaryCrossing() public {
        (uint256 amount0Max, uint256 amount1Max) = _amountsForPosition(-600, 600, 50e18);
        vm.prank(curator);
        vault.depositAndAddLiquidity(poolKey, -600, 600, 50e18, amount0Max, amount1Max);
        CuratorVault supportVault = _addWideSupportVault();

        CuratorVault.TwinPosition memory twin = vault.getTwinPosition(vault.currentTwinEpochStart());
        _assertTwinFeeGrowthMatchesStateLibrary(twin);
        _swap(1e18, true);
        _swap(1e18, false);
        _assertTwinFeeGrowthMatchesStateLibrary(twin);
        (uint256 insideDelta0, uint256 insideDelta1) = vault.getCurrentTwinFeeGrowthDelta();
        assertTrue(insideDelta0 > 0 || insideDelta1 > 0, "inside swaps should accrue twin fee growth");
        _swap(7e18, true);
        _assertTickBelowRange(poolId, -600);
        _assertTwinFeeGrowthMatchesStateLibrary(twin);
        _swap(8e18, false);
        _assertTickInsideRange(poolId, -600, 600);
        _assertTwinFeeGrowthMatchesStateLibrary(twin);

        assertTrue(vault.isTwinAnchorInitialized(poolId, -600, 600));
        _assertAnchorLiquidityForVault(vault, poolId, -600, 600);
        assertEq(supportVault.positionLiquidity(), 100e18);
    }

    function testEpochRolloverCheckpointsTwinAndStartsFreshFeeGrowthDelta() public {
        (uint256 amount0Max, uint256 amount1Max) = _amountsForPosition(-600, 600, 50e18);
        vm.prank(curator);
        vault.depositAndAddLiquidity(poolKey, -600, 600, 50e18, amount0Max, amount1Max);
        _addWideSupportVault();
        _swap(1e18, true);
        _swap(1e18, false);

        uint64 previousEpoch = vault.currentTwinEpochStart();
        CuratorVault.TwinPosition memory previousTwin = vault.getTwinPosition(previousEpoch);
        (uint256 previousGrowth0, uint256 previousGrowth1) =
            poolManager.getFeeGrowthInside(poolId, previousTwin.tickLower, previousTwin.tickUpper);
        vm.warp(uint256(previousEpoch) + hook.epochLength());

        (uint256 newAmount0Max, uint256 newAmount1Max) = _amountsForPosition(-300, 300, 50e18);
        vm.prank(curator);
        vault.rebalance(-300, 300, 50e18, newAmount0Max, newAmount1Max);

        uint64 newEpoch = vault.currentTwinEpochStart();
        CuratorVault.TwinPosition memory closedTwin = vault.getTwinPosition(previousEpoch);
        CuratorVault.TwinPosition memory currentTwin = vault.getTwinPosition(newEpoch);
        assertGt(newEpoch, previousEpoch);
        assertEq(newEpoch, _hookEpochStart());
        assertEq(closedTwin.feeGrowthInside0EndX128, previousGrowth0);
        assertEq(closedTwin.feeGrowthInside1EndX128, previousGrowth1);
        assertEq(currentTwin.tickLower, -300);
        assertEq(currentTwin.tickUpper, 300);
        assertEq(currentTwin.liquidity, 50e18);

        (uint256 delta0, uint256 delta1) = vault.getCurrentTwinFeeGrowthDelta();
        assertEq(delta0, 0);
        assertEq(delta1, 0);

        _swap(1e18, true);
        _assertTwinFeeGrowthMatchesStateLibrary(currentTwin);
        (delta0, delta1) = vault.getCurrentTwinFeeGrowthDelta();
        assertTrue(delta0 > 0 || delta1 > 0, "new epoch swap should accrue twin fee growth");
        assertTrue(vault.isTwinAnchorInitialized(poolId, -600, 600));
        assertTrue(vault.isTwinAnchorInitialized(poolId, -300, 300));
        _assertAnchorLiquidityForVault(vault, poolId, -600, 600);
        _assertAnchorLiquidityForVault(vault, poolId, -300, 300);
    }

    function testEpochBoundaryWithdrawalCheckpointsAndDefersNewTwinUntilNextPosition() public {
        _depositAndAddLiquidity();
        _addWideSupportVault();
        _swap(1e18, true);
        _swap(1e18, false);

        uint64 previousEpoch = vault.currentTwinEpochStart();
        CuratorVault.TwinPosition memory previousTwin = vault.getTwinPosition(previousEpoch);
        (uint256 previousGrowth0, uint256 previousGrowth1) =
            poolManager.getFeeGrowthInside(poolId, previousTwin.tickLower, previousTwin.tickUpper);
        vm.warp(uint256(previousEpoch) + hook.epochLength());

        vault.withdrawAll();

        uint64 newEpoch = _hookEpochStart();
        CuratorVault.TwinPosition memory closedTwin = vault.getTwinPosition(previousEpoch);
        assertGt(newEpoch, previousEpoch);
        assertEq(vault.currentTwinEpochStart(), newEpoch);
        assertEq(closedTwin.feeGrowthInside0EndX128, previousGrowth0);
        assertEq(closedTwin.feeGrowthInside1EndX128, previousGrowth1);
        vm.expectRevert(CuratorVault.TwinPositionNotInitialized.selector);
        vault.getCurrentTwinFeeGrowthDelta();

        _assertAnchorLiquidity(TICK_LOWER, TICK_UPPER);
        _assertAnchorLiquidity(-600, 600);

        (uint256 amount0Max, uint256 amount1Max) = _amountsForPositionAtCurrentPrice(-120, 120, POSITION_LIQUIDITY);
        vm.prank(curator);
        vault.depositAndAddLiquidity(poolKey, -120, 120, POSITION_LIQUIDITY, amount0Max, amount1Max);

        CuratorVault.TwinPosition memory currentTwin = vault.getTwinPosition(newEpoch);
        assertEq(currentTwin.tickLower, -120);
        assertEq(currentTwin.tickUpper, 120);
        assertEq(currentTwin.liquidity, POSITION_LIQUIDITY);
        (uint256 delta0, uint256 delta1) = vault.getCurrentTwinFeeGrowthDelta();
        assertEq(delta0, 0);
        assertEq(delta1, 0);
        _assertAnchorLiquidity(-120, 120);
        _assertAnchorLiquidity(TICK_LOWER, TICK_UPPER);
        _assertAnchorLiquidity(-600, 600);
    }

    function testRejectsUnauthorizedLiquidityManagement() public {
        (uint256 amount0Max, uint256 amount1Max) = _amountsForPosition();

        vm.expectRevert(CuratorVault.UnauthorizedCurator.selector);
        vm.prank(address(0xBEEF));
        vault.depositAndAddLiquidity(poolKey, TICK_LOWER, TICK_UPPER, POSITION_LIQUIDITY, amount0Max, amount1Max);

        assertEq(vault.totalShares(), 0);
        assertEq(poolManager.getLiquidity(poolId), 0);

        vm.expectRevert(CuratorVault.UnauthorizedCurator.selector);
        vm.prank(address(0xBEEF));
        vault.rebalance(TICK_LOWER, TICK_UPPER, POSITION_LIQUIDITY, amount0Max, amount1Max);
    }

    function testOnlyDepositorCanWithdrawPosition() public {
        _depositAndAddLiquidity();

        vm.expectRevert(CuratorVault.UnauthorizedDepositor.selector);
        vm.prank(address(0xBEEF));
        vault.withdrawAll();
    }

    function testRejectsUnauthorizedUnlockCallback() public {
        vm.expectRevert(CuratorVault.OnlyPoolManager.selector);
        vm.prank(address(0xBEEF));
        vault.unlockCallback(bytes(""));
    }

    function testRejectsWithdrawalWhenNoPositionExists() public {
        vm.expectRevert(CuratorVault.InvalidPosition.selector);
        vault.withdrawAll();
    }

    function testDepositorCanWithdrawAndBurnSoleOwnerShares() public {
        _depositAndAddLiquidity();
        vault.withdrawAll();

        (uint128 positionLiquidity,,) =
            poolManager.getPositionInfo(poolId, address(vault), TICK_LOWER, TICK_UPPER, vault.positionSalt());
        assertEq(positionLiquidity, 0);
        assertEq(vault.positionLiquidity(), 0);
        assertEq(vault.sharesOf(address(this)), 0);
        assertEq(vault.totalShares(), 0);
        _assertAnchorLiquidity(TICK_LOWER, TICK_UPPER);
        _assertAnchorLiquidity(-600, 600);
    }

    function testSecondWithdrawalAfterFullWithdrawalReverts() public {
        _depositAndAddLiquidity();
        vault.withdrawAll();

        vm.expectRevert(CuratorVault.InvalidPosition.selector);
        vault.withdrawAll();

        (uint128 positionLiquidity,,) =
            poolManager.getPositionInfo(poolId, address(vault), TICK_LOWER, TICK_UPPER, vault.positionSalt());
        assertEq(positionLiquidity, 0);
        assertEq(vault.positionLiquidity(), 0);
        assertEq(vault.sharesOf(address(this)), 0);
        assertEq(vault.totalShares(), 0);
    }

    function testWithdrawalRollsBackWhenUnderlyingTokenTransferFails() public {
        _depositAndAddLiquidity();
        MockERC20 token0 = MockERC20(Currency.unwrap(currency0));
        uint256 depositorBalanceBefore = token0.balanceOf(address(this));
        bytes memory transferCall = abi.encodeWithSelector(IERC20.transfer.selector, address(this));
        vm.mockCallRevert(address(token0), transferCall, bytes("forced transfer failure"));

        vm.expectRevert();
        vault.withdrawAll();

        (uint128 positionLiquidity,,) =
            poolManager.getPositionInfo(poolId, address(vault), TICK_LOWER, TICK_UPPER, vault.positionSalt());
        assertEq(positionLiquidity, POSITION_LIQUIDITY);
        assertEq(vault.positionLiquidity(), POSITION_LIQUIDITY);
        assertEq(vault.sharesOf(address(this)), POSITION_LIQUIDITY);
        assertEq(vault.totalShares(), POSITION_LIQUIDITY);
        assertEq(token0.balanceOf(address(this)), depositorBalanceBefore);
    }

    function _depositAndAddLiquidity() private {
        (uint256 amount0Max, uint256 amount1Max) = _amountsForPosition();
        vm.prank(curator);
        vault.depositAndAddLiquidity(poolKey, TICK_LOWER, TICK_UPPER, POSITION_LIQUIDITY, amount0Max, amount1Max);
    }

    function _amountsForPosition() private pure returns (uint256 amount0Max, uint256 amount1Max) {
        return _amountsForPosition(TICK_LOWER, TICK_UPPER, POSITION_LIQUIDITY);
    }

    function _amountsForPosition(int24 tickLower, int24 tickUpper, uint128 liquidity)
        private
        pure
        returns (uint256 amount0Max, uint256 amount1Max)
    {
        (amount0Max, amount1Max) = LiquidityAmounts.getAmountsForLiquidity(
            Constants.SQRT_PRICE_1_1,
            TickMath.getSqrtPriceAtTick(tickLower),
            TickMath.getSqrtPriceAtTick(tickUpper),
            liquidity
        );
        amount0Max += 4;
        amount1Max += 4;
    }

    function _amountsForPositionAtCurrentPrice(int24 tickLower, int24 tickUpper, uint128 liquidity)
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

    function _addWideSupportVault() private returns (CuratorVault supportVault) {
        address supportCurator = address(0xD00D);
        bondToken.mint(supportCurator, 10_000 ether);
        supportVault = new CuratorVault(poolManager, supportCurator, address(this));

        vm.prank(supportCurator);
        bondToken.approve(address(hook), type(uint256).max);
        vm.prank(supportCurator);
        hook.register(
            address(supportVault),
            poolId,
            Mandate({maxRangeWidthTicks: 2400, maxRebalancesPerEpoch: 10, feeBps: 100, maxSlashBpsPerEpoch: 1000})
        );

        MockERC20(Currency.unwrap(currency0)).approve(address(supportVault), type(uint256).max);
        MockERC20(Currency.unwrap(currency1)).approve(address(supportVault), type(uint256).max);
        (uint256 amount0Max, uint256 amount1Max) = _amountsForPosition(-1200, 1200, 100e18);
        vm.prank(supportCurator);
        supportVault.depositAndAddLiquidity(poolKey, -1200, 1200, 100e18, amount0Max, amount1Max);
    }

    function _assertAnchorLiquidity(int24 tickLower, int24 tickUpper) private view {
        _assertAnchorLiquidityForVault(vault, poolId, tickLower, tickUpper);
    }

    function _assertAnchorLiquidityForVault(
        CuratorVault targetVault,
        PoolId targetPoolId,
        int24 tickLower,
        int24 tickUpper
    ) private view {
        (uint128 liquidity,,) = poolManager.getPositionInfo(
            targetPoolId,
            address(targetVault),
            tickLower,
            tickUpper,
            targetVault.anchorPositionSalt(targetPoolId, tickLower, tickUpper)
        );
        assertEq(liquidity, targetVault.TWIN_ANCHOR_LIQUIDITY());
    }

    function _assertTwinFeeGrowthMatchesStateLibrary(CuratorVault.TwinPosition memory twin) private view {
        (uint256 feeGrowth0, uint256 feeGrowth1) =
            poolManager.getFeeGrowthInside(twin.poolId, twin.tickLower, twin.tickUpper);
        (uint256 delta0, uint256 delta1) = vault.getCurrentTwinFeeGrowthDelta();
        assertEq(delta0, feeGrowth0 - twin.feeGrowthInside0StartX128);
        assertEq(delta1, feeGrowth1 - twin.feeGrowthInside1StartX128);
    }

    function _assertTickBelowRange(PoolId targetPoolId, int24 tick) private view {
        (, int24 currentTick,,) = poolManager.getSlot0(targetPoolId);
        assertLt(currentTick, tick);
    }

    function _assertTickInsideRange(PoolId targetPoolId, int24 lower, int24 upper) private view {
        (, int24 currentTick,,) = poolManager.getSlot0(targetPoolId);
        assertGt(currentTick, lower);
        assertLt(currentTick, upper);
    }

    function _swap(uint256 amountIn, bool zeroForOne) private {
        swapRouter.swapExactTokensForTokens({
            amountIn: amountIn,
            amountOutMin: 0,
            zeroForOne: zeroForOne,
            poolKey: poolKey,
            hookData: Constants.ZERO_BYTES,
            receiver: address(this),
            deadline: block.timestamp + 30
        });
    }

    function _hookEpochStart() private view returns (uint64 epochStart) {
        (,,,,, epochStart,) = hook.curators(curator);
    }

    function _mandate() private pure returns (Mandate memory) {
        return Mandate({maxRangeWidthTicks: 1200, maxRebalancesPerEpoch: 10, feeBps: 100, maxSlashBpsPerEpoch: 1000});
    }
}
