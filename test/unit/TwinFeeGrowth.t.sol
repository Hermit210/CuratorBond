// SPDX-License-Identifier: MIT
pragma solidity ^0.8.26;

import {IHooks} from "@uniswap/v4-core/src/interfaces/IHooks.sol";
import {IPoolManager} from "@uniswap/v4-core/src/interfaces/IPoolManager.sol";
import {PoolId, PoolIdLibrary} from "@uniswap/v4-core/src/types/PoolId.sol";
import {PoolKey} from "@uniswap/v4-core/src/types/PoolKey.sol";
import {Currency, CurrencyLibrary} from "@uniswap/v4-core/src/types/Currency.sol";
import {TickMath} from "@uniswap/v4-core/src/libraries/TickMath.sol";
import {StateLibrary} from "@uniswap/v4-core/src/libraries/StateLibrary.sol";
import {LiquidityAmounts} from "@uniswap/v4-core/test/utils/LiquidityAmounts.sol";
import {Constants} from "@uniswap/v4-core/test/utils/Constants.sol";
import {IPositionManager} from "@uniswap/v4-periphery/src/interfaces/IPositionManager.sol";

import {console2} from "forge-std/console2.sol";
import {EasyPosm} from "../utils/libraries/EasyPosm.sol";
import {BaseTest} from "../utils/BaseTest.sol";

contract TwinFeeGrowthTest is BaseTest {
    using EasyPosm for IPositionManager;
    using CurrencyLibrary for Currency;
    using PoolIdLibrary for PoolKey;
    using StateLibrary for IPoolManager;

    struct FeeGrowthValues {
        uint256 twin0;
        uint256 twin1;
        uint256 reference0;
        uint256 reference1;
    }

    struct FeeGrowthTestState {
        PoolKey twinKey;
        PoolKey referenceKey;
        PoolId twinPoolId;
        PoolId referencePoolId;
        FeeGrowthValues[4] phases;
    }

    Currency currency0;
    Currency currency1;
    PoolKey poolKey;
    PoolId poolId;

    function setUp() public {
        deployArtifactsAndLabel();
        (currency0, currency1) = deployCurrencyPair();

        poolKey = PoolKey(currency0, currency1, 3000, 60, IHooks(address(0)));
        poolId = poolKey.toId();
        poolManager.initialize(poolKey, Constants.SQRT_PRICE_1_1);
    }

    function testFeeGrowthInsideForRangeWithoutLiquidity() public view {
        int24 lower = -600;
        int24 upper = 600;

        (uint256 fee0, uint256 fee1) = poolManager.getFeeGrowthInside(poolId, lower, upper);

        assertEq(fee0, 0);
        assertEq(fee1, 0);
    }

    function testFeeGrowthInsideAfterAnchorPositionAndSwap() public {
        int24 lower = -600;
        int24 upper = 600;
        uint128 liquidityAmount = 100e18;

        (uint256 amount0Expected, uint256 amount1Expected) = LiquidityAmounts.getAmountsForLiquidity(
            Constants.SQRT_PRICE_1_1,
            TickMath.getSqrtPriceAtTick(lower),
            TickMath.getSqrtPriceAtTick(upper),
            liquidityAmount
        );

        positionManager.mint(
            poolKey,
            lower,
            upper,
            liquidityAmount,
            amount0Expected + 1,
            amount1Expected + 1,
            address(this),
            block.timestamp,
            Constants.ZERO_BYTES
        );

        (uint256 fee0Before, uint256 fee1Before) = poolManager.getFeeGrowthInside(poolId, lower, upper);

        swapRouter.swapExactTokensForTokens({
            amountIn: 1e18,
            amountOutMin: 0,
            zeroForOne: true,
            poolKey: poolKey,
            hookData: Constants.ZERO_BYTES,
            receiver: address(this),
            deadline: block.timestamp + 30
        });

        (uint256 fee0After, uint256 fee1After) = poolManager.getFeeGrowthInside(poolId, lower, upper);

        assertGe(fee0After, fee0Before);
        assertGe(fee1After, fee1Before);
        assertTrue(fee0After > 0 || fee1After > 0);
    }

    function testUninitializedRangeDivergesAfterBoundaryCrossing() public {
        FeeGrowthTestState memory state;
        state.twinKey = poolKey;
        state.referenceKey = PoolKey(currency0, currency1, 3000, 120, IHooks(address(0)));
        state.twinPoolId = state.twinKey.toId();
        state.referencePoolId = state.referenceKey.toId();
        poolManager.initialize(state.referenceKey, Constants.SQRT_PRICE_1_1);

        // Wide positions provide swap liquidity without initializing the twin range's ticks.
        _mintPosition(state.twinKey, -1200, 1200, 100e18);
        _mintPosition(state.referenceKey, -1200, 1200, 50e18);
        _mintPosition(state.referenceKey, -600, 600, 50e18);
        _assertTicksUninitialized(state.twinPoolId);
        _assertTicksInitialized(state.referencePoolId);

        _recordFeeGrowth(state, 0);
        _runInsideSwaps(state);
        _runOutsideSwap(state);
        _runReturnSwap(state);

        _logFeeGrowth(state);
        // This records the expected finding: uninitialized boundary ticks lose outside-growth checkpoints.
        _assertUninitializedRangeDiverges(state);
    }

    function testAnchoredTwinRangeMatchesReferenceAcrossSwaps() public {
        FeeGrowthTestState memory state = _newEquivalentPoolState();
        _mintPosition(state.twinKey, -1200, 1200, 100e18);
        _mintPosition(state.referenceKey, -1200, 1200, 100e18);
        uint256 anchorTokenId = _mintPosition(state.twinKey, -600, 600, 1);
        _mintPosition(state.referenceKey, -600, 600, 1);

        _assertTicksInitialized(state.twinPoolId);
        _assertTicksInitialized(state.referencePoolId);

        _recordFeeGrowth(state, 0);
        _runInsideSwaps(state);
        _runOutsideSwap(state);
        _runReturnSwap(state);

        _logFeeGrowth(state);
        _assertFeeGrowthDeltasMatch(state);
        assertGt(anchorTokenId, 0);
    }

    function testRemovingAnchorMidEpochReintroducesFeeGrowthDivergence() public {
        FeeGrowthTestState memory state = _newEquivalentPoolState();
        _mintPosition(state.twinKey, -1200, 1200, 100e18);
        _mintPosition(state.referenceKey, -1200, 1200, 100e18);
        uint256 anchorTokenId = _mintPosition(state.twinKey, -600, 600, 1);
        _mintPosition(state.referenceKey, -600, 600, 1);

        _recordFeeGrowth(state, 0);
        _runInsideSwaps(state);
        _assertFeeGrowthDeltasMatchThroughPhase(state, 1);

        positionManager.burn(anchorTokenId, 0, 0, address(this), block.timestamp + 30, Constants.ZERO_BYTES);
        _assertTicksUninitialized(state.twinPoolId);

        _runOutsideSwap(state);
        _runReturnSwap(state);

        assertTrue(
            state.phases[3].twin0 != state.phases[0].twin0 && state.phases[3].twin0 != state.phases[3].reference0,
            "removing the anchor should reintroduce divergence"
        );
        assertTrue(
            state.phases[3].twin1 != state.phases[0].twin1 && state.phases[3].twin1 != state.phases[3].reference1,
            "removing the anchor should reintroduce divergence"
        );
        _logFeeGrowth(state);
    }

    function _newEquivalentPoolState() private returns (FeeGrowthTestState memory state) {
        (Currency referenceCurrency0, Currency referenceCurrency1) = deployCurrencyPair();
        state.twinKey = poolKey;
        state.referenceKey =
            PoolKey(referenceCurrency0, referenceCurrency1, poolKey.fee, poolKey.tickSpacing, IHooks(address(0)));
        state.twinPoolId = state.twinKey.toId();
        state.referencePoolId = state.referenceKey.toId();
        poolManager.initialize(state.referenceKey, Constants.SQRT_PRICE_1_1);
    }

    function _assertTicksUninitialized(PoolId id) private view {
        (uint128 lowerLiquidity,) = poolManager.getTickLiquidity(id, -600);
        (uint128 upperLiquidity,) = poolManager.getTickLiquidity(id, 600);
        assertEq(lowerLiquidity, 0);
        assertEq(upperLiquidity, 0);
    }

    function _assertTicksInitialized(PoolId id) private view {
        (uint128 lowerLiquidity,) = poolManager.getTickLiquidity(id, -600);
        (uint128 upperLiquidity,) = poolManager.getTickLiquidity(id, 600);
        assertGt(lowerLiquidity, 0);
        assertGt(upperLiquidity, 0);
    }

    function _recordFeeGrowth(FeeGrowthTestState memory state, uint256 phase) private view {
        (state.phases[phase].twin0, state.phases[phase].twin1) =
            poolManager.getFeeGrowthInside(state.twinPoolId, -600, 600);
        (state.phases[phase].reference0, state.phases[phase].reference1) =
            poolManager.getFeeGrowthInside(state.referencePoolId, -600, 600);
    }

    function _runInsideSwaps(FeeGrowthTestState memory state) private {
        for (uint256 i = 0; i < 2; i++) {
            _swap(state.twinKey, 1e18, true);
            _swap(state.referenceKey, 1e18, true);
            _swap(state.twinKey, 1e18, false);
            _swap(state.referenceKey, 1e18, false);
        }

        _assertTickInside(state.twinPoolId);
        _assertTickInside(state.referencePoolId);
        _recordFeeGrowth(state, 1);
    }

    function _runOutsideSwap(FeeGrowthTestState memory state) private {
        _swap(state.twinKey, 4e18, true);
        _swap(state.referenceKey, 4e18, true);
        _assertTickBelowRange(state.twinPoolId);
        _assertTickBelowRange(state.referencePoolId);
        _recordFeeGrowth(state, 2);
    }

    function _runReturnSwap(FeeGrowthTestState memory state) private {
        _swap(state.twinKey, 5e18, false);
        _swap(state.referenceKey, 5e18, false);
        _assertTickInside(state.twinPoolId);
        _assertTickInside(state.referencePoolId);
        _recordFeeGrowth(state, 3);
    }

    function _assertTickInside(PoolId id) private view {
        (, int24 tick,,) = poolManager.getSlot0(id);
        assertGt(tick, -600);
        assertLt(tick, 600);
    }

    function _assertTickBelowRange(PoolId id) private view {
        (, int24 tick,,) = poolManager.getSlot0(id);
        assertLt(tick, -600);
    }

    function _logFeeGrowth(FeeGrowthTestState memory state) private view {
        console2.log("initial twin", state.phases[0].twin0, state.phases[0].twin1);
        console2.log("initial reference", state.phases[0].reference0, state.phases[0].reference1);
        console2.log("inside twin", state.phases[1].twin0, state.phases[1].twin1);
        console2.log("inside reference", state.phases[1].reference0, state.phases[1].reference1);
        console2.log("outside twin", state.phases[2].twin0, state.phases[2].twin1);
        console2.log("outside reference", state.phases[2].reference0, state.phases[2].reference1);
        console2.log("returned twin", state.phases[3].twin0, state.phases[3].twin1);
        console2.log("returned reference", state.phases[3].reference0, state.phases[3].reference1);
    }

    function _assertUninitializedRangeDiverges(FeeGrowthTestState memory state) private view {
        _assertPhaseMatches(state, 0);
        _assertPhaseMatches(state, 1);
        assertTrue(
            state.phases[2].twin0 != state.phases[2].reference0 || state.phases[2].twin1 != state.phases[2].reference1,
            "expected divergence below the range"
        );
        assertTrue(
            state.phases[3].twin0 != state.phases[3].reference0 || state.phases[3].twin1 != state.phases[3].reference1,
            "expected divergence after returning inside"
        );
    }

    function _assertFeeGrowthDeltasMatch(FeeGrowthTestState memory state) private view {
        for (uint256 phase = 0; phase < 4; phase++) {
            _assertFeeGrowthDeltasMatchThroughPhase(state, phase);
        }
    }

    function _assertFeeGrowthDeltasMatchThroughPhase(FeeGrowthTestState memory state, uint256 phase) private view {
        FeeGrowthValues memory start = state.phases[0];
        FeeGrowthValues memory current = state.phases[phase];
        assertEq(current.twin0 - start.twin0, current.reference0 - start.reference0, "fee0 delta mismatch");
        assertEq(current.twin1 - start.twin1, current.reference1 - start.reference1, "fee1 delta mismatch");
    }

    function _assertPhaseMatches(FeeGrowthTestState memory state, uint256 phase) private view {
        assertEq(state.phases[phase].twin0, state.phases[phase].reference0);
        assertEq(state.phases[phase].twin1, state.phases[phase].reference1);
    }

    function _mintPosition(PoolKey memory key, int24 lower, int24 upper, uint128 liquidityAmount)
        private
        returns (uint256 tokenId)
    {
        (uint256 amount0Expected, uint256 amount1Expected) = LiquidityAmounts.getAmountsForLiquidity(
            Constants.SQRT_PRICE_1_1,
            TickMath.getSqrtPriceAtTick(lower),
            TickMath.getSqrtPriceAtTick(upper),
            liquidityAmount
        );

        (tokenId,) = positionManager.mint(
            key,
            lower,
            upper,
            liquidityAmount,
            amount0Expected + 1,
            amount1Expected + 1,
            address(this),
            block.timestamp,
            Constants.ZERO_BYTES
        );
    }

    function _swap(PoolKey memory key, uint256 amountIn, bool zeroForOne) private {
        swapRouter.swapExactTokensForTokens({
            amountIn: amountIn,
            amountOutMin: 0,
            zeroForOne: zeroForOne,
            poolKey: key,
            hookData: Constants.ZERO_BYTES,
            receiver: address(this),
            deadline: block.timestamp + 30
        });
    }
}
