// SPDX-License-Identifier: MIT
pragma solidity ^0.8.26;

import {FullMath} from "@uniswap/v4-core/src/libraries/FullMath.sol";
import {SqrtPriceMath} from "@uniswap/v4-core/src/libraries/SqrtPriceMath.sol";
import {TickMath} from "@uniswap/v4-core/src/libraries/TickMath.sol";

library PortfolioValuation {
    error InvalidPositionRange();
    error InvalidDecimals();
    error ValueOutOfRange();

    uint256 internal constant WAD = 1e18;
    uint256 internal constant Q128 = 1 << 128;
    uint8 internal constant MAX_TOKEN_DECIMALS = 36;

    function tokenValueUsdWad(uint256 amountRaw, uint8 tokenDecimals, uint256 priceUsdWad)
        internal
        pure
        returns (uint256)
    {
        if (tokenDecimals > MAX_TOKEN_DECIMALS) revert InvalidDecimals();
        return FullMath.mulDiv(amountRaw, priceUsdWad, 10 ** uint256(tokenDecimals));
    }

    function portfolioValueUsdWad(
        uint256 amount0,
        uint256 amount1,
        uint8 decimals0,
        uint8 decimals1,
        uint256 price0UsdWad,
        uint256 price1UsdWad
    ) internal pure returns (uint256) {
        uint256 value0 = tokenValueUsdWad(amount0, decimals0, price0UsdWad);
        uint256 value1 = tokenValueUsdWad(amount1, decimals1, price1UsdWad);
        if (value0 > type(uint256).max - value1) revert ValueOutOfRange();
        return value0 + value1;
    }

    function principalAmountsAtPrice(uint160 sqrtPriceX96, int24 tickLower, int24 tickUpper, uint128 liquidity)
        internal
        pure
        returns (uint256 amount0, uint256 amount1)
    {
        if (tickLower >= tickUpper) revert InvalidPositionRange();
        uint160 sqrtPriceLowerX96 = TickMath.getSqrtPriceAtTick(tickLower);
        uint160 sqrtPriceUpperX96 = TickMath.getSqrtPriceAtTick(tickUpper);
        if (sqrtPriceX96 <= sqrtPriceLowerX96) {
            amount0 = SqrtPriceMath.getAmount0Delta(sqrtPriceLowerX96, sqrtPriceUpperX96, liquidity, false);
        } else if (sqrtPriceX96 < sqrtPriceUpperX96) {
            amount0 = SqrtPriceMath.getAmount0Delta(sqrtPriceX96, sqrtPriceUpperX96, liquidity, false);
            amount1 = SqrtPriceMath.getAmount1Delta(sqrtPriceLowerX96, sqrtPriceX96, liquidity, false);
        } else {
            amount1 = SqrtPriceMath.getAmount1Delta(sqrtPriceLowerX96, sqrtPriceUpperX96, liquidity, false);
        }
    }

    function feeAmountsFromGrowth(
        uint128 liquidity,
        uint256 growth0StartX128,
        uint256 growth1StartX128,
        uint256 growth0EndX128,
        uint256 growth1EndX128
    ) internal pure returns (uint256 amount0, uint256 amount1) {
        uint256 growth0DeltaX128;
        uint256 growth1DeltaX128;
        unchecked {
            growth0DeltaX128 = growth0EndX128 - growth0StartX128;
            growth1DeltaX128 = growth1EndX128 - growth1StartX128;
        }

        amount0 = FullMath.mulDiv(uint256(liquidity), growth0DeltaX128, Q128);
        amount1 = FullMath.mulDiv(uint256(liquidity), growth1DeltaX128, Q128);
    }

    function relativeAlphaUsdWad(
        uint256 curatorStartUsdWad,
        uint256 curatorEndUsdWad,
        uint256 twinStartUsdWad,
        uint256 twinEndUsdWad
    ) internal pure returns (int256) {
        int256 curatorDelta = _signedDifference(curatorEndUsdWad, curatorStartUsdWad);
        int256 twinDelta = _signedDifference(twinEndUsdWad, twinStartUsdWad);

        if (
            (twinDelta > 0 && curatorDelta < type(int256).min + twinDelta)
                || (twinDelta < 0 && curatorDelta > type(int256).max + twinDelta)
        ) revert ValueOutOfRange();
        return curatorDelta - twinDelta;
    }

    /// @notice Computes new cumulative alpha, new HWM, and performance fee for a settled epoch.
    /// @param cumAlpha Prior cumulative alpha (signed WAD). Tracks all historical outperformance.
    /// @param hwm Prior high-water mark (signed WAD). Never decreases; initialized to 0.
    /// @param epochAlpha This epoch's relative alpha (signed WAD). May be negative.
    /// @param feeBps Performance fee in basis points (0–10_000).
    /// @return newCumAlpha Updated cumulative alpha.
    /// @return newHwm Updated high-water mark (never decreases).
    /// @return feeUsdWad Performance fee in USD WAD (zero when below or at prior HWM).
    function calculateHwmAndFee(int256 cumAlpha, int256 hwm, int256 epochAlpha, uint16 feeBps)
        internal
        pure
        returns (int256 newCumAlpha, int256 newHwm, uint256 feeUsdWad)
    {
        // Overflow-safe cumAlpha + epochAlpha
        if (epochAlpha > 0 && cumAlpha > type(int256).max - epochAlpha) revert ValueOutOfRange();
        if (epochAlpha < 0 && cumAlpha < type(int256).min - epochAlpha) revert ValueOutOfRange();
        newCumAlpha = cumAlpha + epochAlpha;

        // feeBase = max(newCumAlpha - hwm, 0); fee only when new high-water mark is set
        if (newCumAlpha > hwm) {
            // safe: difference is strictly positive and fits uint256 since int256 range < uint256 range
            uint256 feeBase = uint256(newCumAlpha - hwm);
            feeUsdWad = FullMath.mulDiv(feeBase, uint256(feeBps), 10_000);
        }

        // HWM never decreases
        newHwm = newCumAlpha > hwm ? newCumAlpha : hwm;
    }

    /// @notice Splits a USD WAD performance fee into raw token0 and token1 amounts (50/50 by value).
    /// @dev Both conversions round down (conservative — curator never overpaid).
    /// @param feeUsdWad Total performance fee in USD WAD.
    /// @param price0UsdWad Oracle price of token0 in USD WAD. Must be non-zero.
    /// @param price1UsdWad Oracle price of token1 in USD WAD. Must be non-zero.
    /// @param decimals0 Token0 decimals. Must be <= MAX_TOKEN_DECIMALS.
    /// @param decimals1 Token1 decimals. Must be <= MAX_TOKEN_DECIMALS.
    /// @return feeAmount0 Raw token0 units to pay as fee.
    /// @return feeAmount1 Raw token1 units to pay as fee.
    function feeAmountsInKind(
        uint256 feeUsdWad,
        uint256 price0UsdWad,
        uint256 price1UsdWad,
        uint8 decimals0,
        uint8 decimals1
    ) internal pure returns (uint256 feeAmount0, uint256 feeAmount1) {
        if (decimals0 > MAX_TOKEN_DECIMALS || decimals1 > MAX_TOKEN_DECIMALS) revert InvalidDecimals();
        if (price0UsdWad == 0 || price1UsdWad == 0) revert ValueOutOfRange();
        uint256 half0Usd = feeUsdWad / 2; // round down
        uint256 half1Usd = feeUsdWad - half0Usd; // remainder goes to token1
        // amount = valueUsd * 10^decimals / priceUsdWad (FullMath.mulDiv rounds down)
        feeAmount0 = FullMath.mulDiv(half0Usd, 10 ** uint256(decimals0), price0UsdWad);
        feeAmount1 = FullMath.mulDiv(half1Usd, 10 ** uint256(decimals1), price1UsdWad);
    }

    /// @notice Computes raw bondToken slash amount and its actual USD value for a settled epoch.
    /// @dev Rounds down conservatively so slashing never exceeds shortfall, per-epoch cap, or remaining bond.
    /// @param epochAlpha Signed relative alpha (USD WAD). Only negative alpha triggers a slash.
    /// @param bond Remaining curator bond in raw bondToken units.
    /// @param maxSlashBpsPerEpoch Per-epoch slash cap in basis points (0–10_000).
    /// @param bondPriceUsdWad Oracle price of bondToken in USD WAD. Must be non-zero when epochAlpha < 0.
    /// @param bondTokenDecimals Bond token decimals. Must be <= MAX_TOKEN_DECIMALS.
    /// @return slashAmount Raw bondToken units to slash.
    /// @return slashUsdWad Actual USD WAD value of slashAmount.
    function calculateSlash(
        int256 epochAlpha,
        uint256 bond,
        uint16 maxSlashBpsPerEpoch,
        uint256 bondPriceUsdWad,
        uint8 bondTokenDecimals
    ) internal pure returns (uint256 slashAmount, uint256 slashUsdWad) {
        if (bondTokenDecimals > MAX_TOKEN_DECIMALS) revert InvalidDecimals();
        if (epochAlpha >= 0 || bond == 0 || maxSlashBpsPerEpoch == 0) return (0, 0);
        if (bondPriceUsdWad == 0) revert ValueOutOfRange();

        uint256 shortfallUsdWad = epochAlpha == type(int256).min ? uint256(type(int256).max) + 1 : uint256(-epochAlpha);
        uint256 scale = 10 ** uint256(bondTokenDecimals);
        uint256 shortfallTokens = FullMath.mulDiv(shortfallUsdWad, scale, bondPriceUsdWad);
        uint256 epochCapTokens = FullMath.mulDiv(bond, uint256(maxSlashBpsPerEpoch), 10_000);

        slashAmount = shortfallTokens < epochCapTokens ? shortfallTokens : epochCapTokens;
        if (slashAmount > bond) slashAmount = bond;
        slashUsdWad = FullMath.mulDiv(slashAmount, bondPriceUsdWad, scale);
    }

    function _signedDifference(uint256 endValue, uint256 startValue) private pure returns (int256) {
        if (endValue >= startValue) {
            uint256 increase = endValue - startValue;
            if (increase > uint256(type(int256).max)) revert ValueOutOfRange();
            return int256(increase);
        }

        uint256 decrease = startValue - endValue;
        if (decrease > uint256(type(int256).max)) revert ValueOutOfRange();
        return -int256(decrease);
    }
}
