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
import {PortfolioValuation} from "../../src/libraries/PortfolioValuation.sol";
import {SettlementOracle} from "../../src/oracle/SettlementOracle.sol";
import {MockAggregatorV3} from "../mocks/MockAggregatorV3.sol";
import {BaseTest} from "../utils/BaseTest.sol";

contract CuratorVaultTest is BaseTest {
    using CurrencyLibrary for Currency;
    using PoolIdLibrary for PoolKey;
    using StateLibrary for IPoolManager;

    uint128 private constant POSITION_LIQUIDITY = 1e18;
    int24 private constant TICK_LOWER = -60;
    int24 private constant TICK_UPPER = 60;
    uint80 private _roundId = 1;

    Currency private currency0;
    Currency private currency1;
    MockERC20 private bondToken;
    CuratorBondHook private hook;
    CuratorVault private vault;
    SettlementOracle private oracle;
    MockAggregatorV3 private feed0;
    MockAggregatorV3 private feed1;
    MockAggregatorV3 private bondFeed;
    PoolKey private poolKey;
    PoolId private poolId;
    address private curator;

    function setUp() public {
        vm.warp(10 days);
        deployArtifactsAndLabel();
        (currency0, currency1) = deployCurrencyPair();
        curator = address(0xCAFE);
        bondToken = new MockERC20("Bond", "BOND", 18);
        bondToken.mint(curator, 10_000 ether);

        feed0 = new MockAggregatorV3(8);
        feed1 = new MockAggregatorV3(8);
        bondFeed = new MockAggregatorV3(8);
        feed0.setRound(1, 1e8, block.timestamp, block.timestamp, 1);
        feed1.setRound(1, 1e8, block.timestamp, block.timestamp, 1);
        bondFeed.setRound(1, 1e8, block.timestamp, block.timestamp, 1);
        oracle = new SettlementOracle(
            Currency.unwrap(currency0), Currency.unwrap(currency1), address(bondToken), feed0, feed1, bondFeed
        );

        address hookAddress = address(
            uint160(Hooks.BEFORE_ADD_LIQUIDITY_FLAG | Hooks.BEFORE_REMOVE_LIQUIDITY_FLAG) ^ (uint160(0x4444) << 144)
        );
        bytes memory constructorArgs = abi.encode(poolManager, bondToken, 100 ether, 0.1 ether, uint64(7 days));
        deployCodeTo("CuratorBondHook.sol:CuratorBondHook", constructorArgs, hookAddress);
        hook = CuratorBondHook(hookAddress);

        vault = new CuratorVault(poolManager, curator, address(this), oracle);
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
        assertEq(twin.idleToken0Start, 0);
        assertEq(twin.idleToken1Start, 0);
        assertTrue(vault.isTwinAnchorInitialized(poolId, -600, 600));
        assertTrue(vault.isTwinAnchorInitialized(poolId, TICK_LOWER, TICK_UPPER));

        _assertAnchorLiquidity(-600, 600);
        _assertAnchorLiquidity(TICK_LOWER, TICK_UPPER);

        (uint256 feeGrowth0, uint256 feeGrowth1) = poolManager.getFeeGrowthInside(poolId, TICK_LOWER, TICK_UPPER);
        assertEq(twin.feeGrowthInside0StartX128, feeGrowth0);
        assertEq(twin.feeGrowthInside1StartX128, feeGrowth1);
    }

    function testRecordsBaselineAndReportsPersistentAnchorReserve() public {
        _depositAndAddLiquidity();

        uint64 epochStart = vault.currentTwinEpochStart();
        CuratorVault.ValuationSnapshot memory baseline = vault.getEpochValuationSnapshot(epochStart);
        assertEq(baseline.epochStart, epochStart);
        assertEq(baseline.observedAt, block.timestamp);
        assertTrue(baseline.comparable);
        assertEq(baseline.curatorPrincipal0, baseline.twinPrincipal0);
        assertEq(baseline.curatorPrincipal1, baseline.twinPrincipal1);
        assertEq(baseline.twinIdle0, baseline.curatorIdle0);
        assertEq(baseline.twinIdle1, baseline.curatorIdle1);
        assertEq(baseline.anchorReserveValueUsdWad, baseline.anchorReserve0 + baseline.anchorReserve1);
        assertGt(baseline.anchorReserveValueUsdWad, 0);
        assertEq(
            baseline.curatorGrossValueUsdWad, baseline.curatorStrategyValueUsdWad + baseline.anchorReserveValueUsdWad
        );
        assertEq(baseline.twinGrossValueUsdWad, baseline.twinStrategyValueUsdWad + baseline.anchorReserveValueUsdWad);
        assertEq(vault.anchorPositionCount(), 2);

        CuratorVault.AnchorPosition memory firstAnchor = vault.getAnchorPosition(0);
        CuratorVault.AnchorPosition memory secondAnchor = vault.getAnchorPosition(1);
        assertEq(PoolId.unwrap(firstAnchor.poolId), PoolId.unwrap(poolId));
        assertEq(PoolId.unwrap(secondAnchor.poolId), PoolId.unwrap(poolId));
    }

    function testPermissionlessSettlementRecordsObservedValuesAndRelativeAlpha() public {
        _depositPosition(-120, 120, POSITION_LIQUIDITY);
        uint64 epochStart = vault.currentTwinEpochStart();
        CuratorVault.ValuationSnapshot memory start = vault.getEpochValuationSnapshot(epochStart);
        (uint256 amount0Max, uint256 amount1Max) = _amountsForPosition(TICK_LOWER, TICK_UPPER, POSITION_LIQUIDITY);
        vm.prank(curator);
        vault.rebalance(TICK_LOWER, TICK_UPPER, POSITION_LIQUIDITY, amount0Max, amount1Max);
        vm.warp(uint256(epochStart) + hook.epochLength() + 17);
        _syncOracleToPoolPrice();
        CuratorVault.ValuationSnapshot memory end = vault.getCurrentValuation();
        int256 expectedAlpha = PortfolioValuation.relativeAlphaUsdWad(
            start.curatorGrossValueUsdWad,
            end.curatorGrossValueUsdWad,
            start.twinGrossValueUsdWad,
            end.twinGrossValueUsdWad
        );

        int256 alphaUsdWad = vault.settleEpoch();
        CuratorVault.EpochSettlement memory settlement = vault.getEpochSettlement(epochStart);
        assertTrue(settlement.settled);
        assertEq(settlement.observedAt, block.timestamp);
        assertEq(settlement.observedAt, start.observedAt + hook.epochLength() + 17);
        assertEq(settlement.curatorEndValueUsdWad, end.curatorGrossValueUsdWad);
        assertEq(settlement.twinEndValueUsdWad, end.twinGrossValueUsdWad);
        assertEq(settlement.roundId0, _roundId);
        assertEq(settlement.roundId1, _roundId);
        assertEq(settlement.updatedAt0, block.timestamp);
        assertEq(settlement.updatedAt1, block.timestamp);
        assertEq(alphaUsdWad, expectedAlpha);
        assertEq(settlement.alphaUsdWad, alphaUsdWad);
    }

    function testSettlementCannotBeCalledBeforeEpochExpiry() public {
        _depositAndAddLiquidity();

        vm.expectRevert(CuratorVault.EpochNotExpired.selector);
        vault.settleEpoch();
    }

    function testSettlementRequiresValidOraclePrices() public {
        _depositAndAddLiquidity();
        uint64 epochStart = vault.currentTwinEpochStart();
        vm.warp(uint256(epochStart) + hook.epochLength());
        feed0.setRound(2, 1e8, block.timestamp - 1 hours - 1, block.timestamp - 1 hours - 1, 2);

        vm.expectRevert(SettlementOracle.StalePrice.selector);
        vault.settleEpoch();

        vm.expectRevert(CuratorVault.EpochSettlementNotFound.selector);
        vault.getEpochSettlement(epochStart);
    }

    function testSettlementRejectsUntrackedBalanceChanges() public {
        _depositAndAddLiquidity();
        uint64 epochStart = vault.currentTwinEpochStart();
        MockERC20(Currency.unwrap(currency0)).mint(address(vault), 1);
        vm.warp(uint256(epochStart) + hook.epochLength());
        _syncOracleToPoolPrice();

        vm.expectRevert(CuratorVault.EpochNotComparable.selector);
        vault.settleEpoch();

        vm.expectRevert(CuratorVault.EpochSettlementNotFound.selector);
        vault.getEpochSettlement(epochStart);
    }

    function testSettlementCannotBeRepeated() public {
        _depositAndAddLiquidity();
        uint64 epochStart = vault.currentTwinEpochStart();
        vm.warp(uint256(epochStart) + hook.epochLength());
        _syncOracleToPoolPrice();
        vault.settleEpoch();

        vm.expectRevert(CuratorVault.EpochAlreadySettled.selector);
        vault.settleEpoch();
    }

    function testExpiredEpochBlocksDepositAndRebalanceUntilSettled() public {
        _depositAndAddLiquidity();
        uint64 epochStart = vault.currentTwinEpochStart();
        vm.warp(uint256(epochStart) + hook.epochLength());
        _syncOracleToPoolPrice();
        (uint256 amount0Max, uint256 amount1Max) = _amountsForPosition(TICK_LOWER, TICK_UPPER, POSITION_LIQUIDITY);

        vm.expectRevert(CuratorVault.SettlementRequired.selector);
        vm.prank(curator);
        vault.rebalance(TICK_LOWER, TICK_UPPER, POSITION_LIQUIDITY, amount0Max, amount1Max);

        vm.expectRevert(CuratorVault.SettlementRequired.selector);
        vm.prank(curator);
        vault.depositAndAddLiquidity(poolKey, TICK_LOWER, TICK_UPPER, POSITION_LIQUIDITY, amount0Max, amount1Max);

        assertEq(vault.currentTwinEpochStart(), epochStart);
        assertEq(vault.positionLiquidity(), POSITION_LIQUIDITY);
        assertTrue(vault.getEpochValuationSnapshot(epochStart).comparable);
    }

    function testWithdrawAllRemainsAvailableForExpiredUnsettledEpochWithoutOracle() public {
        _depositAndAddLiquidity();
        uint64 epochStart = vault.currentTwinEpochStart();
        vm.warp(uint256(epochStart) + hook.epochLength());
        feed0.setRound(2, 1e8, block.timestamp - 1 hours - 1, block.timestamp - 1 hours - 1, 2);

        vault.withdrawAll();

        assertEq(vault.positionLiquidity(), 0);
        assertEq(vault.totalShares(), 0);
        assertEq(MockERC20(Currency.unwrap(currency0)).balanceOf(address(vault)), 0);
        assertEq(MockERC20(Currency.unwrap(currency1)).balanceOf(address(vault)), 0);
        assertFalse(vault.getEpochValuationSnapshot(epochStart).comparable);
    }

    function testCurrentValuationIncludesIdleBalancesAndDoesNotOverwriteBaseline() public {
        _depositAndAddLiquidity();

        uint64 epochStart = vault.currentTwinEpochStart();
        CuratorVault.ValuationSnapshot memory baselineBefore = vault.getEpochValuationSnapshot(epochStart);
        MockERC20(Currency.unwrap(currency0)).mint(address(vault), 2e18);
        MockERC20(Currency.unwrap(currency1)).mint(address(vault), 3e18);

        CuratorVault.ValuationSnapshot memory current = vault.getCurrentValuation();
        CuratorVault.ValuationSnapshot memory baselineAfter = vault.getEpochValuationSnapshot(epochStart);
        assertEq(current.curatorIdle0, 2e18);
        assertEq(current.curatorIdle1, 3e18);
        assertFalse(current.comparable);
        assertFalse(baselineAfter.comparable);
        assertEq(baselineAfter.observedAt, baselineBefore.observedAt);
        assertEq(baselineAfter.curatorStrategyValueUsdWad, baselineBefore.curatorStrategyValueUsdWad);
        assertEq(current.curatorStrategyValueUsdWad - baselineBefore.curatorStrategyValueUsdWad, 5e18);
    }

    function testAdditionalDepositDuringActiveEpochRevertsWithoutChangingBaseline() public {
        _depositAndAddLiquidity();
        uint64 epochStart = vault.currentTwinEpochStart();
        CuratorVault.ValuationSnapshot memory baselineBefore = vault.getEpochValuationSnapshot(epochStart);

        (uint256 amount0Max, uint256 amount1Max) = _amountsForPosition(TICK_LOWER, TICK_UPPER, POSITION_LIQUIDITY);
        vm.expectRevert(CuratorVault.DepositDuringActiveEpoch.selector);
        vm.prank(curator);
        vault.depositAndAddLiquidity(poolKey, TICK_LOWER, TICK_UPPER, POSITION_LIQUIDITY, amount0Max, amount1Max);

        CuratorVault.ValuationSnapshot memory baselineAfter = vault.getEpochValuationSnapshot(epochStart);
        CuratorVault.ValuationSnapshot memory current = vault.getCurrentValuation();
        assertEq(baselineAfter.observedAt, baselineBefore.observedAt);
        assertEq(baselineAfter.curatorStrategyValueUsdWad, baselineBefore.curatorStrategyValueUsdWad);
        assertTrue(baselineAfter.comparable);
        assertTrue(current.comparable);
        assertEq(vault.getTwinPosition(epochStart).liquidity, POSITION_LIQUIDITY);
        assertEq(vault.totalShares(), POSITION_LIQUIDITY);
    }

    function testTwinValuationUsesRecordedRangeAndLiquidityAfterRebalance() public {
        _depositPosition(-120, 120, POSITION_LIQUIDITY);
        uint64 epochStart = vault.currentTwinEpochStart();
        CuratorVault.ValuationSnapshot memory beforeRebalance = vault.getCurrentValuation();
        CuratorVault.ValuationSnapshot memory baselineBefore = vault.getEpochValuationSnapshot(epochStart);
        CuratorVault.TwinPosition memory twin = vault.getTwinPosition(epochStart);
        uint256 depositor0Before = MockERC20(Currency.unwrap(currency0)).balanceOf(address(this));
        uint256 depositor1Before = MockERC20(Currency.unwrap(currency1)).balanceOf(address(this));

        (uint256 amount0Max, uint256 amount1Max) = _amountsForPosition(TICK_LOWER, TICK_UPPER, POSITION_LIQUIDITY);
        vm.prank(curator);
        vault.rebalance(TICK_LOWER, TICK_UPPER, POSITION_LIQUIDITY, amount0Max, amount1Max);

        CuratorVault.ValuationSnapshot memory afterRebalance = vault.getCurrentValuation();
        CuratorVault.ValuationSnapshot memory baselineAfter = vault.getEpochValuationSnapshot(epochStart);
        assertEq(twin.tickLower, -120);
        assertEq(twin.tickUpper, 120);
        assertEq(twin.liquidity, POSITION_LIQUIDITY);
        assertEq(afterRebalance.twinPrincipal0, beforeRebalance.twinPrincipal0);
        assertEq(afterRebalance.twinPrincipal1, beforeRebalance.twinPrincipal1);
        assertEq(afterRebalance.twinEstimatedFees0, beforeRebalance.twinEstimatedFees0);
        assertEq(afterRebalance.twinEstimatedFees1, beforeRebalance.twinEstimatedFees1);
        assertEq(afterRebalance.anchorReserveValueUsdWad, beforeRebalance.anchorReserveValueUsdWad);
        assertGt(afterRebalance.curatorIdle0 + afterRebalance.curatorIdle1, 0);
        assertEq(MockERC20(Currency.unwrap(currency0)).balanceOf(address(this)), depositor0Before);
        assertEq(MockERC20(Currency.unwrap(currency1)).balanceOf(address(this)), depositor1Before);
        assertEq(baselineAfter.observedAt, baselineBefore.observedAt);
        assertTrue(afterRebalance.comparable);
    }

    function testTwinSnapshotRecordsStartingIdleCapital() public {
        MockERC20(Currency.unwrap(currency0)).mint(address(vault), 2e18);
        MockERC20(Currency.unwrap(currency1)).mint(address(vault), 3e18);
        _depositAndAddLiquidity();

        uint64 epochStart = vault.currentTwinEpochStart();
        CuratorVault.TwinPosition memory twin = vault.getTwinPosition(epochStart);
        CuratorVault.ValuationSnapshot memory baseline = vault.getEpochValuationSnapshot(epochStart);

        assertEq(twin.idleToken0Start, 2e18);
        assertEq(twin.idleToken1Start, 3e18);
        assertEq(baseline.curatorIdle0, twin.idleToken0Start);
        assertEq(baseline.curatorIdle1, twin.idleToken1Start);
        assertEq(baseline.twinIdle0, twin.idleToken0Start);
        assertEq(baseline.twinIdle1, twin.idleToken1Start);
        assertTrue(baseline.comparable);
    }

    function testRebalanceMaximaCapVaultSpendAndFailureRollsBack() public {
        _depositPosition(-120, 120, POSITION_LIQUIDITY);
        uint256 depositor0Before = MockERC20(Currency.unwrap(currency0)).balanceOf(address(this));
        uint256 depositor1Before = MockERC20(Currency.unwrap(currency1)).balanceOf(address(this));

        vm.expectRevert(CuratorVault.RebalanceAmountExceeded.selector);
        vm.prank(curator);
        vault.rebalance(TICK_LOWER, TICK_UPPER, POSITION_LIQUIDITY, 1, 1);

        (uint128 oldLiquidity,,) = poolManager.getPositionInfo(poolId, address(vault), -120, 120, vault.positionSalt());
        (uint128 attemptedLiquidity,,) =
            poolManager.getPositionInfo(poolId, address(vault), TICK_LOWER, TICK_UPPER, vault.positionSalt());
        assertEq(oldLiquidity, POSITION_LIQUIDITY);
        assertEq(attemptedLiquidity, 0);
        assertEq(vault.positionTickLower(), -120);
        assertEq(vault.positionTickUpper(), 120);
        assertEq(MockERC20(Currency.unwrap(currency0)).balanceOf(address(this)), depositor0Before);
        assertEq(MockERC20(Currency.unwrap(currency1)).balanceOf(address(this)), depositor1Before);
    }

    function testRebalanceLiquidityChangeDoesNotMintOrBurnDepositorShares() public {
        _depositPosition(-120, 120, POSITION_LIQUIDITY);
        uint128 newLiquidity = POSITION_LIQUIDITY + POSITION_LIQUIDITY / 2;
        (uint256 amount0Max, uint256 amount1Max) = _amountsForPosition(TICK_LOWER, TICK_UPPER, newLiquidity);
        vm.prank(curator);
        vault.rebalance(TICK_LOWER, TICK_UPPER, newLiquidity, amount0Max, amount1Max);

        assertEq(vault.positionLiquidity(), newLiquidity);
        assertEq(vault.totalShares(), POSITION_LIQUIDITY);
        assertEq(vault.sharesOf(address(this)), POSITION_LIQUIDITY);
    }

    function testPositionPrincipalValuationBelowInsideAndAboveRange() public {
        (uint256 amount0Max, uint256 amount1Max) = _amountsForPosition(-600, 600, 50e18);
        vm.prank(curator);
        vault.depositAndAddLiquidity(poolKey, -600, 600, 50e18, amount0Max, amount1Max);
        _addWideSupportVault();

        CuratorVault.ValuationSnapshot memory inside = vault.getCurrentValuation();
        assertGt(inside.curatorPrincipal0, 0);
        assertGt(inside.curatorPrincipal1, 0);

        _swap(7e18, true);
        _assertTickBelowRange(poolId, -600);
        _syncOracleToPoolPrice();
        CuratorVault.ValuationSnapshot memory below = vault.getCurrentValuation();
        assertGt(below.curatorPrincipal0, 0);
        assertEq(below.curatorPrincipal1, 0);

        _swap(8e18, false);
        _swap(7e18, false);
        _assertTickAboveRange(poolId, 600);
        _syncOracleToPoolPrice();
        CuratorVault.ValuationSnapshot memory above = vault.getCurrentValuation();
        assertEq(above.curatorPrincipal0, 0);
        assertGt(above.curatorPrincipal1, 0);
    }

    function testPendingFeesUseLivePositionCheckpointsAndAreNotCountedAfterCollection() public {
        _depositAndAddLiquidity();
        _addWideSupportVault();
        _swap(0.002e18, true);
        _swap(0.002e18, false);
        _swap(0.002e18, true);
        _swap(0.002e18, false);
        _syncOracleToPoolPrice();

        CuratorVault.ValuationSnapshot memory beforeCollection = vault.getCurrentValuation();
        (uint128 liveLiquidity, uint256 checkpoint0, uint256 checkpoint1) =
            poolManager.getPositionInfo(poolId, address(vault), TICK_LOWER, TICK_UPPER, vault.positionSalt());
        (uint256 growth0, uint256 growth1) = poolManager.getFeeGrowthInside(poolId, TICK_LOWER, TICK_UPPER);
        (uint256 expectedFees0, uint256 expectedFees1) =
            PortfolioValuation.feeAmountsFromGrowth(liveLiquidity, checkpoint0, checkpoint1, growth0, growth1);
        assertGt(expectedFees0 + expectedFees1, 0);
        assertEq(beforeCollection.curatorPendingFees0, expectedFees0);
        assertEq(beforeCollection.curatorPendingFees1, expectedFees1);
        assertGt(beforeCollection.twinEstimatedFees0 + beforeCollection.twinEstimatedFees1, 0);

        uint256 depositor0Before = MockERC20(Currency.unwrap(currency0)).balanceOf(address(this));
        uint256 depositor1Before = MockERC20(Currency.unwrap(currency1)).balanceOf(address(this));
        (uint256 amount0Max, uint256 amount1Max) =
            _amountsForPositionAtCurrentPrice(TICK_LOWER, TICK_UPPER, POSITION_LIQUIDITY);
        vm.prank(curator);
        vault.rebalance(TICK_LOWER, TICK_UPPER, POSITION_LIQUIDITY, amount0Max, amount1Max);

        CuratorVault.ValuationSnapshot memory afterCollection = vault.getCurrentValuation();
        assertEq(afterCollection.curatorPendingFees0, 0);
        assertEq(afterCollection.curatorPendingFees1, 0);
        assertGe(afterCollection.curatorIdle0 + 1, expectedFees0);
        assertGe(afterCollection.curatorIdle1 + 1, expectedFees1);
        assertTrue(afterCollection.comparable);
        assertEq(MockERC20(Currency.unwrap(currency0)).balanceOf(address(this)), depositor0Before);
        assertEq(MockERC20(Currency.unwrap(currency1)).balanceOf(address(this)), depositor1Before);
    }

    function testTwinAndBaselineResetOnlyWhenLazyHookEpochIsObserved() public {
        _depositPosition(-120, 120, POSITION_LIQUIDITY);
        uint64 previousEpoch = vault.currentTwinEpochStart();
        vm.warp(uint256(previousEpoch) + hook.epochLength());
        _syncOracleToPoolPrice();
        vault.settleEpoch();

        (uint256 amount0Max, uint256 amount1Max) = _amountsForPosition(TICK_LOWER, TICK_UPPER, POSITION_LIQUIDITY);
        vm.prank(curator);
        vault.rebalance(TICK_LOWER, TICK_UPPER, POSITION_LIQUIDITY, amount0Max, amount1Max);

        uint64 observedEpoch = vault.currentTwinEpochStart();
        CuratorVault.ValuationSnapshot memory baseline = vault.getEpochValuationSnapshot(observedEpoch);
        assertEq(baseline.observedAt, block.timestamp);
        assertGe(baseline.observedAt, observedEpoch);
        assertEq(observedEpoch, _hookEpochStart());
        assertEq(baseline.epochStart, observedEpoch);
        assertEq(vault.getTwinPosition(observedEpoch).tickLower, TICK_LOWER);
        assertEq(vault.getTwinPosition(observedEpoch).tickUpper, TICK_UPPER);
        assertTrue(baseline.comparable);
        assertTrue(vault.getEpochValuationSnapshot(previousEpoch).comparable);
        assertTrue(vault.isTwinAnchorInitialized(poolId, TICK_LOWER, TICK_UPPER));
        assertTrue(vault.isTwinAnchorInitialized(poolId, -120, 120));
        assertEq(vault.anchorPositionCount(), 3);
    }

    function testWithdrawalLeavesZeroCuratorLiquidityAndDoesNotNeedOracle() public {
        _depositPosition(-120, 120, POSITION_LIQUIDITY);
        uint64 epochStart = vault.currentTwinEpochStart();
        (uint256 amount0Max, uint256 amount1Max) = _amountsForPosition(TICK_LOWER, TICK_UPPER, POSITION_LIQUIDITY);
        vm.prank(curator);
        vault.rebalance(TICK_LOWER, TICK_UPPER, POSITION_LIQUIDITY, amount0Max, amount1Max);
        feed0.setRound(2, 1e8, block.timestamp - 1 hours - 1, block.timestamp - 1 hours - 1, 2);
        vm.expectRevert(SettlementOracle.StalePrice.selector);
        vault.getCurrentValuation();

        vault.withdrawAll();

        (uint128 liveLiquidity,,) =
            poolManager.getPositionInfo(poolId, address(vault), TICK_LOWER, TICK_UPPER, vault.positionSalt());
        assertEq(liveLiquidity, 0);
        assertEq(vault.positionLiquidity(), 0);
        assertEq(MockERC20(Currency.unwrap(currency0)).balanceOf(address(vault)), 0);
        assertEq(MockERC20(Currency.unwrap(currency1)).balanceOf(address(vault)), 0);
        assertFalse(vault.getEpochValuationSnapshot(epochStart).comparable);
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
        _depositPosition(-120, 120, POSITION_LIQUIDITY);
        uint64 epochStart = vault.currentTwinEpochStart();
        CuratorVault.TwinPosition memory twinBefore = vault.getTwinPosition(epochStart);
        uint256 depositor0Before = MockERC20(Currency.unwrap(currency0)).balanceOf(address(this));
        uint256 depositor1Before = MockERC20(Currency.unwrap(currency1)).balanceOf(address(this));
        (uint256 amount0Max, uint256 amount1Max) = _amountsForPosition(TICK_LOWER, TICK_UPPER, POSITION_LIQUIDITY);

        vm.prank(curator);
        vault.rebalance(TICK_LOWER, TICK_UPPER, POSITION_LIQUIDITY, amount0Max, amount1Max);

        CuratorVault.TwinPosition memory twinAfter = vault.getTwinPosition(epochStart);
        assertEq(twinAfter.tickLower, twinBefore.tickLower);
        assertEq(twinAfter.tickUpper, twinBefore.tickUpper);
        assertEq(twinAfter.liquidity, twinBefore.liquidity);
        assertEq(twinAfter.feeGrowthInside0StartX128, twinBefore.feeGrowthInside0StartX128);
        assertEq(twinAfter.feeGrowthInside1StartX128, twinBefore.feeGrowthInside1StartX128);
        assertEq(vault.positionTickLower(), TICK_LOWER);
        assertEq(vault.positionTickUpper(), TICK_UPPER);
        assertEq(MockERC20(Currency.unwrap(currency0)).balanceOf(address(this)), depositor0Before);
        assertEq(MockERC20(Currency.unwrap(currency1)).balanceOf(address(this)), depositor1Before);
        assertGt(MockERC20(Currency.unwrap(currency0)).balanceOf(address(vault)), 0);

        (uint128 oldLiquidity,,) = poolManager.getPositionInfo(poolId, address(vault), -120, 120, vault.positionSalt());
        (uint128 newLiquidity,,) =
            poolManager.getPositionInfo(poolId, address(vault), TICK_LOWER, TICK_UPPER, vault.positionSalt());
        assertEq(oldLiquidity, 0);
        assertEq(newLiquidity, POSITION_LIQUIDITY);
        _assertAnchorLiquidity(-120, 120);
    }

    function testTwinFeeGrowthMatchesStateLibraryAcrossBoundaryCrossing() public {
        (uint256 amount0Max, uint256 amount1Max) = _amountsForPosition(-600, 600, 50e18);
        vm.prank(curator);
        vault.depositAndAddLiquidity(poolKey, -600, 600, 50e18, amount0Max, amount1Max);
        CuratorVault supportVault = _addWideSupportVault();

        CuratorVault.TwinPosition memory twin = vault.getTwinPosition(vault.currentTwinEpochStart());
        _assertTwinFeeGrowthMatchesStateLibrary(twin);
        _swap(0.002e18, true);
        _swap(0.002e18, false);
        _swap(0.002e18, true);
        _swap(0.002e18, false);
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
        _swap(0.002e18, true);
        _swap(0.002e18, false);
        _swap(0.002e18, true);
        _swap(0.002e18, false);

        uint64 previousEpoch = vault.currentTwinEpochStart();
        CuratorVault.TwinPosition memory previousTwin = vault.getTwinPosition(previousEpoch);
        (uint256 previousGrowth0, uint256 previousGrowth1) =
            poolManager.getFeeGrowthInside(poolId, previousTwin.tickLower, previousTwin.tickUpper);
        vm.warp(uint256(previousEpoch) + hook.epochLength());
        _syncOracleToPoolPrice();
        vault.settleEpoch();

        (uint256 newAmount0Max, uint256 newAmount1Max) = _amountsForPositionAtCurrentPrice(-300, 300, 50e18);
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
        _swap(0.002e18, true);
        _swap(0.002e18, false);
        _swap(0.002e18, true);
        _swap(0.002e18, false);

        uint64 previousEpoch = vault.currentTwinEpochStart();
        CuratorVault.TwinPosition memory previousTwin = vault.getTwinPosition(previousEpoch);
        (uint256 previousGrowth0, uint256 previousGrowth1) =
            poolManager.getFeeGrowthInside(poolId, previousTwin.tickLower, previousTwin.tickUpper);
        vm.warp(uint256(previousEpoch) + hook.epochLength());

        vault.withdrawAll();

        uint64 hookEpoch = _hookEpochStart();
        CuratorVault.TwinPosition memory closedTwin = vault.getTwinPosition(previousEpoch);
        assertEq(hookEpoch, previousEpoch);
        assertEq(vault.currentTwinEpochStart(), previousEpoch);
        assertTrue(vault.vaultClosed());
        assertEq(closedTwin.feeGrowthInside0EndX128, previousGrowth0);
        assertEq(closedTwin.feeGrowthInside1EndX128, previousGrowth1);
        vm.expectRevert(CuratorVault.TwinPositionNotInitialized.selector);
        vault.getCurrentTwinFeeGrowthDelta();

        _assertAnchorLiquidity(TICK_LOWER, TICK_UPPER);
        _assertAnchorLiquidity(-600, 600);

        _syncOracleToPoolPrice();
        (uint256 amount0Max, uint256 amount1Max) = _amountsForPositionAtCurrentPrice(-120, 120, POSITION_LIQUIDITY);
        vm.expectRevert(CuratorVault.VaultClosed.selector);
        vm.prank(curator);
        vault.depositAndAddLiquidity(poolKey, -120, 120, POSITION_LIQUIDITY, amount0Max, amount1Max);

        vm.warp(uint256(previousEpoch) + 2 * hook.epochLength());
        _syncOracleToPoolPrice();
        vm.expectRevert(CuratorVault.VaultClosed.selector);
        vm.prank(curator);
        vault.depositAndAddLiquidity(poolKey, -120, 120, POSITION_LIQUIDITY, amount0Max, amount1Max);

        vm.expectRevert(CuratorVault.VaultClosed.selector);
        vm.prank(curator);
        vault.rebalance(-120, 120, POSITION_LIQUIDITY, amount0Max, amount1Max);

        vm.expectRevert(CuratorVault.VaultClosed.selector);
        vault.settleEpoch();

        vm.expectRevert(CuratorVault.EpochSettlementNotFound.selector);
        vault.getEpochSettlement(previousEpoch);

        _assertAnchorLiquidity(-600, 600);
        _assertAnchorLiquidity(TICK_LOWER, TICK_UPPER);
    }

    function testNormalSettledReEntrySucceedsWithFreshBaseline() public {
        _depositAndAddLiquidity();
        _addWideSupportVault();
        _swap(0.002e18, true);
        _swap(0.002e18, false);
        _swap(0.002e18, true);
        _swap(0.002e18, false);

        uint64 previousEpoch = vault.currentTwinEpochStart();
        CuratorVault.TwinPosition memory previousTwin = vault.getTwinPosition(previousEpoch);
        (uint256 previousGrowth0, uint256 previousGrowth1) =
            poolManager.getFeeGrowthInside(poolId, previousTwin.tickLower, previousTwin.tickUpper);

        vm.warp(uint256(previousEpoch) + hook.epochLength());
        _syncOracleToPoolPrice();
        vault.settleEpoch();

        assertTrue(vault.getEpochSettlement(previousEpoch).settled);

        vault.withdrawAll();

        assertFalse(vault.vaultClosed());
        assertEq(vault.positionLiquidity(), 0);
        assertEq(vault.totalShares(), 0);
        CuratorVault.TwinPosition memory closedTwin = vault.getTwinPosition(previousEpoch);
        assertEq(closedTwin.feeGrowthInside0EndX128, previousGrowth0);
        assertEq(closedTwin.feeGrowthInside1EndX128, previousGrowth1);

        (uint256 amount0Max, uint256 amount1Max) = _amountsForPositionAtCurrentPrice(-120, 120, POSITION_LIQUIDITY);
        vm.prank(curator);
        vault.depositAndAddLiquidity(poolKey, -120, 120, POSITION_LIQUIDITY, amount0Max, amount1Max);

        uint64 depositEpoch = vault.currentTwinEpochStart();
        assertGt(depositEpoch, previousEpoch);
        assertEq(depositEpoch, _hookEpochStart());

        CuratorVault.TwinPosition memory currentTwin = vault.getTwinPosition(depositEpoch);
        assertEq(currentTwin.tickLower, -120);
        assertEq(currentTwin.tickUpper, 120);
        assertEq(currentTwin.liquidity, POSITION_LIQUIDITY);

        CuratorVault.ValuationSnapshot memory baseline = vault.getEpochValuationSnapshot(depositEpoch);
        assertTrue(baseline.comparable);
        assertEq(baseline.epochStart, depositEpoch);

        (uint256 delta0, uint256 delta1) = vault.getCurrentTwinFeeGrowthDelta();
        assertEq(delta0, 0);
        assertEq(delta1, 0);

        _swap(1e18, true);
        (delta0, delta1) = vault.getCurrentTwinFeeGrowthDelta();
        assertTrue(delta0 > 0 || delta1 > 0, "new epoch swap should accrue twin fee growth");

        _assertAnchorLiquidity(-600, 600);
        _assertAnchorLiquidity(TICK_LOWER, TICK_UPPER);
        _assertAnchorLiquidity(-120, 120);
        assertEq(vault.anchorPositionCount(), 3);
    }

    function testEarlyUnsettledWithdrawalClosesVaultPermanently() public {
        _depositAndAddLiquidity();
        uint64 epochStart = vault.currentTwinEpochStart();
        assertFalse(vault.vaultClosed());

        vm.warp(uint256(epochStart) + 1 hours);
        vault.withdrawAll();

        assertTrue(vault.vaultClosed());
        assertEq(vault.positionLiquidity(), 0);
        assertEq(vault.totalShares(), 0);

        (uint256 amount0Max, uint256 amount1Max) =
            _amountsForPositionAtCurrentPrice(TICK_LOWER, TICK_UPPER, POSITION_LIQUIDITY);
        vm.expectRevert(CuratorVault.VaultClosed.selector);
        vm.prank(curator);
        vault.depositAndAddLiquidity(poolKey, TICK_LOWER, TICK_UPPER, POSITION_LIQUIDITY, amount0Max, amount1Max);

        vm.expectRevert(CuratorVault.VaultClosed.selector);
        vm.prank(curator);
        vault.rebalance(TICK_LOWER, TICK_UPPER, POSITION_LIQUIDITY, amount0Max, amount1Max);

        vm.warp(uint256(epochStart) + hook.epochLength());
        _syncOracleToPoolPrice();
        vm.expectRevert(CuratorVault.VaultClosed.selector);
        vault.settleEpoch();

        vm.expectRevert(CuratorVault.EpochSettlementNotFound.selector);
        vault.getEpochSettlement(epochStart);

        vm.expectRevert(CuratorVault.InvalidPosition.selector);
        vault.withdrawAll();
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

    function testSettleEpochRecordsHookHwmAndAccruesPerformanceFee() public {
        _depositPosition(-600, 600, POSITION_LIQUIDITY);
        uint64 epochStart = vault.currentTwinEpochStart();

        // Concentrate liquidity into [-120, 120] with same capital/higher density in range
        (uint256 amount0Max, uint256 amount1Max) = _amountsForPosition(-120, 120, POSITION_LIQUIDITY * 2);
        vm.prank(curator);
        vault.rebalance(-120, 120, POSITION_LIQUIDITY * 2, amount0Max, amount1Max);

        // Generate swap fees inside [-120, 120] so curator outperforms the passive [-600, 600] twin
        _swap(0.002e18, true);
        _swap(0.002e18, false);
        _swap(0.002e18, true);
        _swap(0.002e18, false);

        vm.warp(uint256(epochStart) + hook.epochLength());
        _syncOracleToPoolPrice();
        int256 alphaUsdWad = vault.settleEpoch();
        assertGt(alphaUsdWad, 0);

        CuratorVault.EpochSettlement memory settlement = vault.getEpochSettlement(epochStart);
        assertGt(settlement.feeUsdWad, 0);
        assertTrue(settlement.feeAmount0 > 0 || settlement.feeAmount1 > 0);
        assertEq(vault.accruedFeeLiability0(), settlement.feeAmount0);
        assertEq(vault.accruedFeeLiability1(), settlement.feeAmount1);

        (,, int256 cumAlpha, int256 hwm,,,) = hook.curators(curator);
        assertEq(cumAlpha, alphaUsdWad);
        assertEq(hwm, alphaUsdWad);
    }

    function testWithdrawAllFundsCuratorFeesWithoutSweepingThemAndCuratorCanClaim() public {
        _depositPosition(-600, 600, POSITION_LIQUIDITY);
        uint64 epochStart = vault.currentTwinEpochStart();

        (uint256 amount0Max, uint256 amount1Max) = _amountsForPosition(-120, 120, POSITION_LIQUIDITY * 2);
        vm.prank(curator);
        vault.rebalance(-120, 120, POSITION_LIQUIDITY * 2, amount0Max, amount1Max);

        _swap(0.002e18, true);
        _swap(0.002e18, false);
        _swap(0.002e18, true);
        _swap(0.002e18, false);

        vm.warp(uint256(epochStart) + hook.epochLength());
        _syncOracleToPoolPrice();
        vault.settleEpoch();
        CuratorVault.EpochSettlement memory settlement = vault.getEpochSettlement(epochStart);
        assertGt(settlement.feeUsdWad, 0);

        MockERC20 token0 = MockERC20(Currency.unwrap(currency0));
        MockERC20 token1 = MockERC20(Currency.unwrap(currency1));
        uint256 curatorBal0Before = token0.balanceOf(curator);
        uint256 curatorBal1Before = token1.balanceOf(curator);

        // Depositor withdraws all: LP gets LP assets, curator fees remain reserved in vault
        vault.withdrawAll();
        assertEq(vault.claimableFees0(), settlement.feeAmount0);
        assertEq(vault.claimableFees1(), settlement.feeAmount1);
        assertEq(token0.balanceOf(address(vault)), settlement.feeAmount0);
        assertEq(token1.balanceOf(address(vault)), settlement.feeAmount1);

        // Non-curator cannot claim fees
        vm.expectRevert(CuratorVault.UnauthorizedCurator.selector);
        vault.claimFees();

        // Curator claims fees
        vm.prank(curator);
        (uint256 claimed0, uint256 claimed1) = vault.claimFees();
        assertEq(claimed0, settlement.feeAmount0);
        assertEq(claimed1, settlement.feeAmount1);
        assertEq(token0.balanceOf(curator), curatorBal0Before + claimed0);
        assertEq(token1.balanceOf(curator), curatorBal1Before + claimed1);
        assertEq(vault.claimableFees0(), 0);
        assertEq(vault.claimableFees1(), 0);
        assertEq(vault.accruedFeeLiability0(), 0);
        assertEq(vault.accruedFeeLiability1(), 0);

        // Duplicate claim reverts
        vm.prank(curator);
        vm.expectRevert(CuratorVault.NoClaimableFees.selector);
        vault.claimFees();
    }

    function testClaimableFeesAreExcludedFromNextEpochIdleValuationAndComparability() public {
        _depositPosition(-600, 600, POSITION_LIQUIDITY);
        uint64 epoch1 = vault.currentTwinEpochStart();

        // Rebalance to [-120, 120] with double liquidity, leaving some idle or generating fees
        (uint256 amount0Max, uint256 amount1Max) = _amountsForPosition(-120, 120, POSITION_LIQUIDITY * 2);
        vm.prank(curator);
        vault.rebalance(-120, 120, POSITION_LIQUIDITY * 2, amount0Max, amount1Max);
        _swap(0.002e18, true);
        _swap(0.002e18, false);
        _swap(0.002e18, true);
        _swap(0.002e18, false);

        vm.warp(uint256(epoch1) + hook.epochLength());
        _syncOracleToPoolPrice();
        vault.settleEpoch();
        CuratorVault.EpochSettlement memory s1 = vault.getEpochSettlement(epoch1);
        assertGt(s1.feeUsdWad, 0);

        // Start Epoch 2 via rebalance; excess idle from Epoch 1 funds claimableFees
        (uint256 r0, uint256 r1) = _amountsForPositionAtCurrentPrice(-120, 120, POSITION_LIQUIDITY * 2);
        vm.prank(curator);
        vault.rebalance(-120, 120, POSITION_LIQUIDITY * 2, r0, r1);
        uint64 epoch2 = vault.currentTwinEpochStart();
        assertGt(epoch2, epoch1);

        uint256 funded0 = vault.claimableFees0();
        uint256 funded1 = vault.claimableFees1();
        assertTrue(funded0 > 0 || funded1 > 0);

        // Valuation must exclude claimableFees from curatorIdle
        CuratorVault.ValuationSnapshot memory snap2 = vault.getCurrentValuation();
        MockERC20 token0 = MockERC20(Currency.unwrap(currency0));
        MockERC20 token1 = MockERC20(Currency.unwrap(currency1));
        assertEq(snap2.curatorIdle0, token0.balanceOf(address(vault)) - funded0);
        assertEq(snap2.curatorIdle1, token1.balanceOf(address(vault)) - funded1);

        // Curator claims fees mid-epoch: Epoch 2 must remain comparable and settleable!
        vm.prank(curator);
        vault.claimFees();

        vm.warp(uint256(epoch2) + hook.epochLength());
        _syncOracleToPoolPrice();
        vault.settleEpoch();
        assertTrue(vault.getEpochSettlement(epoch2).settled);
    }

    function testNegativeAlphaSettlementAccruesZeroFeeAndPreservesHwm() public {
        _depositPosition(-600, 600, POSITION_LIQUIDITY);
        uint64 epochStart = vault.currentTwinEpochStart();

        // Rebalance far out of range [1200, 1800] while swaps happen near tick 0 (twin earns fees, curator earns 0)
        (uint256 amount0Max, uint256 amount1Max) = _amountsForPosition(1200, 1800, POSITION_LIQUIDITY);
        vm.prank(curator);
        vault.rebalance(1200, 1800, POSITION_LIQUIDITY, amount0Max, amount1Max);
        _swap(0.002e18, true);
        _swap(0.002e18, false);
        _swap(0.002e18, true);
        _swap(0.002e18, false);

        vm.warp(uint256(epochStart) + hook.epochLength());
        _syncOracleToPoolPrice();
        int256 alphaUsdWad = vault.settleEpoch();
        assertLt(alphaUsdWad, 0);

        CuratorVault.EpochSettlement memory settlement = vault.getEpochSettlement(epochStart);
        assertEq(settlement.feeUsdWad, 0);
        assertEq(settlement.feeAmount0, 0);
        assertEq(settlement.feeAmount1, 0);
        assertEq(vault.accruedFeeLiability0(), 0);
        assertEq(vault.accruedFeeLiability1(), 0);

        (,, int256 cumAlpha, int256 hwm,,,) = hook.curators(curator);
        assertEq(cumAlpha, alphaUsdWad);
        assertEq(hwm, 0);
        assertGt(settlement.slashAmount, 0);
        assertGt(settlement.slashUsdWad, 0);
        assertEq(vault.claimableSlashedBond(), settlement.slashAmount);
        assertEq(bondToken.balanceOf(address(vault)), settlement.slashAmount);
    }

    function testDepositorCanClaimSlashedBondAndPreventsDoubleClaim() public {
        _depositPosition(-600, 600, POSITION_LIQUIDITY);
        uint64 epochStart = vault.currentTwinEpochStart();

        (uint256 amount0Max, uint256 amount1Max) = _amountsForPosition(1200, 1800, POSITION_LIQUIDITY);
        vm.prank(curator);
        vault.rebalance(1200, 1800, POSITION_LIQUIDITY, amount0Max, amount1Max);
        _swap(0.002e18, true);
        _swap(0.002e18, false);

        vm.warp(uint256(epochStart) + hook.epochLength());
        _syncOracleToPoolPrice();
        vault.settleEpoch();

        CuratorVault.EpochSettlement memory settlement = vault.getEpochSettlement(epochStart);
        uint256 slashed = settlement.slashAmount;
        assertGt(slashed, 0);

        // Non-depositor cannot claim slashed bond
        vm.prank(curator);
        vm.expectRevert(CuratorVault.UnauthorizedDepositor.selector);
        vault.claimSlashedBond();

        uint256 depBalBefore = bondToken.balanceOf(address(this));
        uint256 claimed = vault.claimSlashedBond();
        assertEq(claimed, slashed);
        assertEq(bondToken.balanceOf(address(this)), depBalBefore + slashed);
        assertEq(vault.claimableSlashedBond(), 0);

        // Double claim reverts
        vm.expectRevert(CuratorVault.NoClaimableSlashedBond.selector);
        vault.claimSlashedBond();
    }

    function testSettleEpochRevertsOnStaleBondFeed() public {
        _depositPosition(-600, 600, POSITION_LIQUIDITY);
        uint64 epochStart = vault.currentTwinEpochStart();

        vm.warp(uint256(epochStart) + hook.epochLength());
        (uint160 sqrtPriceX96,,,) = poolManager.getSlot0(poolId);
        uint256 price0Answer = oracle.poolPriceToken1PerToken0Wad(sqrtPriceX96) / 1e10;
        _roundId++;
        feed0.setRound(_roundId, int256(price0Answer), block.timestamp, block.timestamp, _roundId);
        feed1.setRound(_roundId, 1e8, block.timestamp, block.timestamp, _roundId);
        // Keep bondFeed stale (> 1 hours old)
        bondFeed.setRound(_roundId, 1e8, block.timestamp - 2 hours, block.timestamp - 2 hours, _roundId);

        vm.expectRevert(SettlementOracle.StalePrice.selector);
        vault.settleEpoch();
    }

    function testSlashedBondIsIsolatedWhenBondTokenEqualsToken0() public {
        address isoCurator = address(0xBEEF);
        MockERC20 token0 = MockERC20(Currency.unwrap(currency0));
        token0.mint(isoCurator, 10_000 ether);

        SettlementOracle isoOracle = new SettlementOracle(
            Currency.unwrap(currency0), Currency.unwrap(currency1), Currency.unwrap(currency0), feed0, feed1, feed0
        );
        address isoHookAddr = address(
            uint160(Hooks.BEFORE_ADD_LIQUIDITY_FLAG | Hooks.BEFORE_REMOVE_LIQUIDITY_FLAG) ^ (uint160(0x7777) << 144)
        );
        deployCodeTo(
            "CuratorBondHook.sol:CuratorBondHook",
            abi.encode(poolManager, token0, 100 ether, 0.1 ether, uint64(7 days)),
            isoHookAddr
        );
        CuratorBondHook isoHook = CuratorBondHook(isoHookAddr);
        PoolKey memory isoKey = PoolKey(currency0, currency1, 3000, 60, IHooks(address(isoHook)));
        PoolId isoPoolId = isoKey.toId();
        poolManager.initialize(isoKey, Constants.SQRT_PRICE_1_1);

        CuratorVault isoVault = new CuratorVault(poolManager, isoCurator, address(this), isoOracle);
        vm.prank(isoCurator);
        token0.approve(address(isoHook), type(uint256).max);
        vm.prank(isoCurator);
        isoHook.register(address(isoVault), isoPoolId, _mandate());

        token0.approve(address(isoVault), type(uint256).max);
        MockERC20(Currency.unwrap(currency1)).approve(address(isoVault), type(uint256).max);

        (uint256 d0, uint256 d1) = _amountsForPosition(-600, 600, POSITION_LIQUIDITY);
        vm.prank(isoCurator);
        isoVault.depositAndAddLiquidity(isoKey, -600, 600, POSITION_LIQUIDITY, d0, d1);
        uint64 epochStart = isoVault.currentTwinEpochStart();

        (uint256 r0, uint256 r1) = _amountsForPosition(1200, 1800, POSITION_LIQUIDITY);
        vm.prank(isoCurator);
        isoVault.rebalance(1200, 1800, POSITION_LIQUIDITY, r0, r1);

        swapRouter.swapExactTokensForTokens({
            amountIn: 0.002e18,
            amountOutMin: 0,
            zeroForOne: true,
            poolKey: isoKey,
            hookData: Constants.ZERO_BYTES,
            receiver: address(this),
            deadline: block.timestamp + 30
        });
        swapRouter.swapExactTokensForTokens({
            amountIn: 0.002e18,
            amountOutMin: 0,
            zeroForOne: false,
            poolKey: isoKey,
            hookData: Constants.ZERO_BYTES,
            receiver: address(this),
            deadline: block.timestamp + 30
        });

        vm.warp(uint256(epochStart) + isoHook.epochLength());
        (uint160 sqrtP,,,) = poolManager.getSlot0(isoPoolId);
        uint256 p0 = isoOracle.poolPriceToken1PerToken0Wad(sqrtP) / 1e10;
        _roundId++;
        feed0.setRound(_roundId, int256(p0), block.timestamp, block.timestamp, _roundId);
        feed1.setRound(_roundId, 1e8, block.timestamp, block.timestamp, _roundId);

        isoVault.settleEpoch();
        uint256 slashed = isoVault.claimableSlashedBond();
        assertGt(slashed, 0);

        // withdrawAll() sweeps LP token0/token1 but leaves claimableSlashedBond intact in vault
        isoVault.withdrawAll();
        assertEq(token0.balanceOf(address(isoVault)), slashed);
        assertEq(isoVault.claimableSlashedBond(), slashed);

        uint256 claimed = isoVault.claimSlashedBond();
        assertEq(claimed, slashed);
        assertEq(token0.balanceOf(address(isoVault)), 0);
    }

    function testSettleEpochRollsBackAtomicallyOnFailedBondTransfer() public {
        _depositPosition(-600, 600, POSITION_LIQUIDITY);
        uint64 epochStart = vault.currentTwinEpochStart();

        (uint256 amount0Max, uint256 amount1Max) = _amountsForPosition(1200, 1800, POSITION_LIQUIDITY);
        vm.prank(curator);
        vault.rebalance(1200, 1800, POSITION_LIQUIDITY, amount0Max, amount1Max);
        _swap(0.002e18, true);
        _swap(0.002e18, false);

        vm.warp(uint256(epochStart) + hook.epochLength());
        _syncOracleToPoolPrice();

        vm.mockCallRevert(
            address(bondToken),
            abi.encodeWithSelector(IERC20.transfer.selector, address(vault)),
            bytes("bond transfer fail")
        );
        vm.expectRevert();
        vault.settleEpoch();

        vm.expectRevert(CuratorVault.EpochSettlementNotFound.selector);
        vault.getEpochSettlement(epochStart);
        assertEq(vault.claimableSlashedBond(), 0);
    }

    function _depositAndAddLiquidity() private {
        _depositPosition(TICK_LOWER, TICK_UPPER, POSITION_LIQUIDITY);
    }

    function _depositPosition(int24 tickLower, int24 tickUpper, uint128 liquidity) private {
        (uint256 amount0Max, uint256 amount1Max) = _amountsForPosition(tickLower, tickUpper, liquidity);
        vm.prank(curator);
        vault.depositAndAddLiquidity(poolKey, tickLower, tickUpper, liquidity, amount0Max, amount1Max);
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
        supportVault = new CuratorVault(poolManager, supportCurator, address(this), oracle);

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

    function _assertTickAboveRange(PoolId targetPoolId, int24 tick) private view {
        (, int24 currentTick,,) = poolManager.getSlot0(targetPoolId);
        assertGt(currentTick, tick);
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

    function _syncOracleToPoolPrice() private {
        (uint160 sqrtPriceX96,,,) = poolManager.getSlot0(poolId);
        uint256 price0Answer = oracle.poolPriceToken1PerToken0Wad(sqrtPriceX96) / 1e10;
        _roundId++;
        feed0.setRound(_roundId, int256(price0Answer), block.timestamp, block.timestamp, _roundId);
        feed1.setRound(_roundId, 1e8, block.timestamp, block.timestamp, _roundId);
        bondFeed.setRound(_roundId, 1e8, block.timestamp, block.timestamp, _roundId);
    }

    function _hookEpochStart() private view returns (uint64 epochStart) {
        (,,,,, epochStart,) = hook.curators(curator);
    }

    function _mandate() private pure returns (Mandate memory) {
        return Mandate({maxRangeWidthTicks: 1200, maxRebalancesPerEpoch: 10, feeBps: 100, maxSlashBpsPerEpoch: 1000});
    }
}
