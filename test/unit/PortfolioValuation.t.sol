// SPDX-License-Identifier: MIT
pragma solidity ^0.8.26;

import {Test} from "forge-std/Test.sol";
import {TickMath} from "@uniswap/v4-core/src/libraries/TickMath.sol";

import {PortfolioValuation} from "../../src/libraries/PortfolioValuation.sol";

contract PortfolioValuationHarness {
    function principalAmountsAtPrice(uint160 sqrtPriceX96, int24 tickLower, int24 tickUpper, uint128 liquidity)
        external
        pure
        returns (uint256 amount0, uint256 amount1)
    {
        return PortfolioValuation.principalAmountsAtPrice(sqrtPriceX96, tickLower, tickUpper, liquidity);
    }

    function tokenValueUsdWad(uint256 amountRaw, uint8 tokenDecimals, uint256 priceUsdWad)
        external
        pure
        returns (uint256)
    {
        return PortfolioValuation.tokenValueUsdWad(amountRaw, tokenDecimals, priceUsdWad);
    }

    function calculateHwmAndFee(int256 cumAlpha, int256 hwm, int256 epochAlpha, uint16 feeBps)
        external
        pure
        returns (int256 newCumAlpha, int256 newHwm, uint256 feeUsdWad)
    {
        return PortfolioValuation.calculateHwmAndFee(cumAlpha, hwm, epochAlpha, feeBps);
    }

    function feeAmountsInKind(
        uint256 feeUsdWad,
        uint256 price0UsdWad,
        uint256 price1UsdWad,
        uint8 decimals0,
        uint8 decimals1
    ) external pure returns (uint256 feeAmount0, uint256 feeAmount1) {
        return PortfolioValuation.feeAmountsInKind(feeUsdWad, price0UsdWad, price1UsdWad, decimals0, decimals1);
    }

    function calculateSlash(
        int256 epochAlpha,
        uint256 bond,
        uint16 maxSlashBpsPerEpoch,
        uint256 bondPriceUsdWad,
        uint8 bondTokenDecimals
    ) external pure returns (uint256 slashAmount, uint256 slashUsdWad) {
        return PortfolioValuation.calculateSlash(
            epochAlpha, bond, maxSlashBpsPerEpoch, bondPriceUsdWad, bondTokenDecimals
        );
    }
}

contract PortfolioValuationTest is Test {
    uint256 private constant WAD = 1e18;
    uint256 private constant Q128 = 1 << 128;
    PortfolioValuationHarness private harness;

    function setUp() public {
        harness = new PortfolioValuationHarness();
    }

    function testValuesTokensAndPortfolioAcrossDecimals() public pure {
        uint256 value0 = PortfolioValuation.tokenValueUsdWad(1e18, 18, 2_000e18);
        uint256 value1 = PortfolioValuation.tokenValueUsdWad(1e6, 6, 1e18);
        uint256 portfolio = PortfolioValuation.portfolioValueUsdWad(1e18, 1e6, 18, 6, 2_000e18, 1e18);

        assertEq(value0, 2_000e18);
        assertEq(value1, WAD);
        assertEq(portfolio, 2_001e18);
    }

    function testComputesPrincipalInsideAndOutsideRange() public pure {
        (uint256 amount0Inside, uint256 amount1Inside) =
            PortfolioValuation.principalAmountsAtPrice(TickMath.getSqrtPriceAtTick(0), -60, 60, 1e18);
        (uint256 amount0Below, uint256 amount1Below) =
            PortfolioValuation.principalAmountsAtPrice(TickMath.getSqrtPriceAtTick(-120), -60, 60, 1e18);

        assertGt(amount0Inside, 0);
        assertGt(amount1Inside, 0);
        assertGt(amount0Below, 0);
        assertEq(amount1Below, 0);
    }

    function testFeeAmountsUseWrappingGrowthDelta() public pure {
        uint128 liquidity = 1e18;
        uint256 wrappedStart = type(uint256).max - Q128 / 2 + 1;
        uint256 wrappedEnd = Q128 / 2;

        (uint256 fee0, uint256 fee1) =
            PortfolioValuation.feeAmountsFromGrowth(liquidity, 7, wrappedStart, 7 + Q128, wrappedEnd);

        assertEq(fee0, liquidity);
        assertEq(fee1, liquidity);
    }

    function testAlphaSubtractsTwinReturnWithoutDoubleCountingStartingCapital() public pure {
        int256 alpha = PortfolioValuation.relativeAlphaUsdWad(100e18, 120e18, 100e18, 115e18);
        assertEq(alpha, int256(5e18));
    }

    function testAlphaCanBeNegative() public pure {
        int256 alpha = PortfolioValuation.relativeAlphaUsdWad(100e18, 110e18, 100e18, 115e18);
        assertEq(alpha, -int256(5e18));
    }

    function testRejectsInvalidRange() public {
        vm.expectRevert(PortfolioValuation.InvalidPositionRange.selector);
        harness.principalAmountsAtPrice(TickMath.getSqrtPriceAtTick(0), 60, 60, 1e18);
    }

    function testRejectsUnsupportedTokenDecimals() public {
        vm.expectRevert(PortfolioValuation.InvalidDecimals.selector);
        harness.tokenValueUsdWad(1, 37, WAD);
    }

    // ── calculateHwmAndFee ────────────────────────────────────────────────────

    function testHwmAndFeePositiveAlphaExceedsHwm() public pure {
        // cumAlpha=0, hwm=0, epochAlpha=+1000 WAD, feeBps=1000 (10%)
        (int256 newCumAlpha, int256 newHwm, uint256 feeUsdWad) =
            PortfolioValuation.calculateHwmAndFee(0, 0, 1000e18, 1000);
        assertEq(newCumAlpha, 1000e18);
        assertEq(newHwm, 1000e18);
        assertEq(feeUsdWad, 100e18); // 10% of 1000 WAD
    }

    function testHwmAndFeeNegativeAlphaYieldsZeroFee() public pure {
        // Loss: cumAlpha goes negative; HWM stays at 0, no fee
        (int256 newCumAlpha, int256 newHwm, uint256 feeUsdWad) =
            PortfolioValuation.calculateHwmAndFee(0, 0, -600e18, 1000);
        assertEq(newCumAlpha, -600e18);
        assertEq(newHwm, 0); // HWM never decreases
        assertEq(feeUsdWad, 0);
    }

    function testHwmAndFeeRecoveryBelowPriorPeakYieldsZeroFee() public pure {
        // E1: peak at 1000 WAD; E2: loss to 400 WAD; E3: partial recovery to 800 WAD (still below HWM)
        (int256 newCumAlpha, int256 newHwm, uint256 feeUsdWad) =
            PortfolioValuation.calculateHwmAndFee(400e18, 1000e18, 400e18, 1000);
        assertEq(newCumAlpha, 800e18);
        assertEq(newHwm, 1000e18); // HWM unchanged
        assertEq(feeUsdWad, 0);
    }

    function testHwmAndFeeRecoveryAbovePriorPeakChargesOnlyMargin() public pure {
        // cumAlpha=800, hwm=1000, epochAlpha=+500 → newCumAlpha=1300
        // feeBase = 1300-1000 = 300; fee = 10% * 300 = 30 WAD
        (int256 newCumAlpha, int256 newHwm, uint256 feeUsdWad) =
            PortfolioValuation.calculateHwmAndFee(800e18, 1000e18, 500e18, 1000);
        assertEq(newCumAlpha, 1300e18);
        assertEq(newHwm, 1300e18);
        assertEq(feeUsdWad, 30e18);
    }

    function testHwmAndFeeZeroFeeBps() public pure {
        // 0 bps → always zero fee regardless of alpha
        (int256 newCumAlpha, int256 newHwm, uint256 feeUsdWad) = PortfolioValuation.calculateHwmAndFee(0, 0, 1000e18, 0);
        assertEq(newCumAlpha, 1000e18);
        assertEq(newHwm, 1000e18);
        assertEq(feeUsdWad, 0);
    }

    function testHwmAndFeeMaxFeeBps() public pure {
        // 10_000 bps = 100% — full feeBase returned
        (int256 newCumAlpha, int256 newHwm, uint256 feeUsdWad) =
            PortfolioValuation.calculateHwmAndFee(0, 0, 500e18, 10_000);
        assertEq(newCumAlpha, 500e18);
        assertEq(newHwm, 500e18);
        assertEq(feeUsdWad, 500e18);
    }

    function testHwmAndFeeExactBoundaryAlpha() public pure {
        // newCumAlpha == hwm: NOT strictly greater, so zero fee and HWM unchanged
        (int256 newCumAlpha, int256 newHwm, uint256 feeUsdWad) =
            PortfolioValuation.calculateHwmAndFee(1000e18, 1000e18, 0, 1000);
        assertEq(newCumAlpha, 1000e18);
        assertEq(newHwm, 1000e18);
        assertEq(feeUsdWad, 0);
    }

    function testHwmAndFeeOverflowProtectionPositive() public {
        // Adding 2 WAD to near-max should revert
        int256 nearMax = type(int256).max - 1e18;
        vm.expectRevert(PortfolioValuation.ValueOutOfRange.selector);
        harness.calculateHwmAndFee(nearMax, nearMax, 2e18, 1000);
    }

    function testHwmAndFeeOverflowProtectionNegative() public {
        // Subtracting 2 WAD from near-min should revert
        int256 nearMin = type(int256).min + 1e18;
        vm.expectRevert(PortfolioValuation.ValueOutOfRange.selector);
        harness.calculateHwmAndFee(nearMin, 0, -2e18, 1000);
    }

    // ── feeAmountsInKind ─────────────────────────────────────────────────────

    function testFeeAmountsInKindEqualPriceAndDecimals() public pure {
        // 100 WAD fee, both tokens at 1 USD each with 18 decimals → 50e18 each
        (uint256 amt0, uint256 amt1) = PortfolioValuation.feeAmountsInKind(100e18, 1e18, 1e18, 18, 18);
        assertEq(amt0, 50e18);
        assertEq(amt1, 50e18);
    }

    function testFeeAmountsInKindUSDCAndETH() public pure {
        // 100 USD fee: token0=USDC (6 dec, $1), token1=ETH (18 dec, $2000)
        // half0 = 50 USD → 50e6 USDC; half1 = 50 USD → 25e15 ETH
        uint256 price0 = 1e18; // $1 per USDC
        uint256 price1 = 2000e18; // $2000 per ETH
        (uint256 amt0, uint256 amt1) = PortfolioValuation.feeAmountsInKind(100e18, price0, price1, 6, 18);
        assertEq(amt0, 50e6); // 50 USDC
        assertEq(amt1, 25e15); // 0.025 ETH
    }

    function testFeeAmountsInKindZeroFeeYieldsZero() public pure {
        (uint256 amt0, uint256 amt1) = PortfolioValuation.feeAmountsInKind(0, 1e18, 1e18, 18, 18);
        assertEq(amt0, 0);
        assertEq(amt1, 0);
    }

    function testFeeAmountsInKindRoundsDown() public pure {
        // 1 wei USD fee: half0 = 0 (rounds down), half1 = 1 → amt0 = 0, amt1 = 1 (mulDiv exact)
        // Demonstrates conservative split: token0 loses the rounding remainder
        (uint256 amt0, uint256 amt1) = PortfolioValuation.feeAmountsInKind(1, 1e18, 1e18, 18, 18);
        assertEq(amt0, 0); // half0=0 → 0 tokens
        assertEq(amt1, 1); // half1=1 wei USD → 1 wei token1 at $1/token price
    }

    function testFeeAmountsInKindRejectsZeroPrice0() public {
        vm.expectRevert(PortfolioValuation.ValueOutOfRange.selector);
        harness.feeAmountsInKind(100e18, 0, 1e18, 18, 18);
    }

    function testFeeAmountsInKindRejectsZeroPrice1() public {
        vm.expectRevert(PortfolioValuation.ValueOutOfRange.selector);
        harness.feeAmountsInKind(100e18, 1e18, 0, 18, 18);
    }

    function testFeeAmountsInKindRejectsInvalidDecimals0() public {
        vm.expectRevert(PortfolioValuation.InvalidDecimals.selector);
        harness.feeAmountsInKind(100e18, 1e18, 1e18, 37, 18);
    }

    function testFeeAmountsInKindRejectsInvalidDecimals1() public {
        vm.expectRevert(PortfolioValuation.InvalidDecimals.selector);
        harness.feeAmountsInKind(100e18, 1e18, 1e18, 18, 37);
    }

    // ── calculateSlash ───────────────────────────────────────────────────────

    function testCalculateSlashPositiveAndZeroAlphaReturnZero() public pure {
        (uint256 sPos, uint256 uPos) = PortfolioValuation.calculateSlash(100e18, 1_000e18, 1_000, 2e18, 18);
        (uint256 sZero, uint256 uZero) = PortfolioValuation.calculateSlash(0, 1_000e18, 1_000, 2e18, 18);
        assertEq(sPos, 0);
        assertEq(uPos, 0);
        assertEq(sZero, 0);
        assertEq(uZero, 0);
    }

    function testCalculateSlashShortfallAndEpochCapAndDecimals() public pure {
        // -100 USD shortfall, bond=1000 USDC (6 dec) @ $2/USDC, cap=10% (100 USDC)
        // shortfallTokens = 100e18 * 1e6 / 2e18 = 50e6 < cap 100e6 -> slash 50e6 ($100)
        (uint256 slash1, uint256 usd1) = PortfolioValuation.calculateSlash(-100e18, 1_000e6, 1_000, 2e18, 6);
        assertEq(slash1, 50e6);
        assertEq(usd1, 100e18);

        // -500 USD shortfall -> shortfallTokens=250e6 > cap=100e6 -> capped at 100e6 ($200)
        (uint256 slash2, uint256 usd2) = PortfolioValuation.calculateSlash(-500e18, 1_000e6, 1_000, 2e18, 6);
        assertEq(slash2, 100e6);
        assertEq(usd2, 200e18);
    }

    function testCalculateSlashRoundsDownAndHandlesInt256Min() public pure {
        // -1e18 USD @ $3/token (18 dec) -> 333333333333333333 raw tokens (rounds down)
        // slashUsdWad = 999999999999999999 (< 1e18)
        (uint256 slashAmt, uint256 slashUsd) = PortfolioValuation.calculateSlash(-1e18, 100e18, 10_000, 3e18, 18);
        assertEq(slashAmt, 333333333333333333);
        assertEq(slashUsd, 999999999999999999);

        // int256.min safe negation, capped by bond=50e18 at 100% cap
        (uint256 slashMin, uint256 usdMin) =
            PortfolioValuation.calculateSlash(type(int256).min, 50e18, 10_000, 2e18, 18);
        assertEq(slashMin, 50e18);
        assertEq(usdMin, 100e18);
    }

    function testCalculateSlashRejectsZeroPriceAndInvalidDecimals() public {
        vm.expectRevert(PortfolioValuation.ValueOutOfRange.selector);
        harness.calculateSlash(-10e18, 100e18, 1_000, 0, 18);

        vm.expectRevert(PortfolioValuation.InvalidDecimals.selector);
        harness.calculateSlash(-10e18, 100e18, 1_000, 1e18, 37);
    }
}
