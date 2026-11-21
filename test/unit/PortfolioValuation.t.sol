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
}
