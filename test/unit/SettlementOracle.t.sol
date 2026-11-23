// SPDX-License-Identifier: MIT
pragma solidity ^0.8.26;

import {Test} from "forge-std/Test.sol";
import {FullMath} from "@uniswap/v4-core/src/libraries/FullMath.sol";
import {TickMath} from "@uniswap/v4-core/src/libraries/TickMath.sol";

import {IAggregatorV3} from "../../src/interfaces/IAggregatorV3.sol";
import {SettlementOracle} from "../../src/oracle/SettlementOracle.sol";
import {MockAggregatorV3, MockTokenDecimals} from "../mocks/MockAggregatorV3.sol";

contract SettlementOracleTest is Test {
    MockTokenDecimals private token0;
    MockTokenDecimals private token1;
    MockTokenDecimals private bondToken;
    MockAggregatorV3 private feed0;
    MockAggregatorV3 private feed1;
    MockAggregatorV3 private bondFeed;
    SettlementOracle private oracle;

    function setUp() public {
        vm.warp(10 days);
        MockTokenDecimals tokenA = new MockTokenDecimals(18);
        MockTokenDecimals tokenB = new MockTokenDecimals(6);
        bondToken = new MockTokenDecimals(18);
        MockAggregatorV3 feedA = _feed(8, 2_000e8, block.timestamp);
        MockAggregatorV3 feedB = _feed(8, 1e8, block.timestamp);
        bondFeed = _feed(8, 1e8, block.timestamp);
        if (uint160(address(tokenA)) < uint160(address(tokenB))) {
            token0 = tokenA;
            token1 = tokenB;
        } else {
            token0 = tokenB;
            token1 = tokenA;
        }
        feed0 = feedA;
        feed1 = feedB;
        oracle = new SettlementOracle(address(token0), address(token1), address(bondToken), feed0, feed1, bondFeed);
    }

    function testNormalizesPricesAndUsesTokenDecimals() public view {
        (uint256 price0,) = oracle.priceUsdWad(address(token0));
        (uint256 price1,) = oracle.priceUsdWad(address(token1));
        (uint256 bondPrice,) = oracle.priceUsdWad(address(bondToken));

        assertEq(price0, 2_000e18);
        assertEq(price1, 1e18);
        assertEq(bondPrice, 1e18);
    }

    function testNormalizesFeedWithEighteenDecimals() public {
        MockAggregatorV3 highPrecisionFeed = _feed(18, 2_000e18, block.timestamp);
        SettlementOracle highPrecisionOracle = new SettlementOracle(
            address(token0), address(token1), address(bondToken), highPrecisionFeed, feed1, bondFeed
        );

        (uint256 price,) = highPrecisionOracle.priceUsdWad(address(token0));
        assertEq(price, 2_000e18);
    }

    function testAcceptsRoundAtExactStalenessLimit() public {
        feed0.setRound(2, 2_000e8, block.timestamp - 1 hours, block.timestamp - 1 hours, 2);
        (uint256 price,) = oracle.priceUsdWad(address(token0));
        assertEq(price, 2_000e18);
    }

    function testRejectsStaleRound() public {
        feed0.setRound(2, 2_000e8, block.timestamp - 1 hours - 1, block.timestamp - 1 hours - 1, 2);
        vm.expectRevert(SettlementOracle.StalePrice.selector);
        oracle.priceUsdWad(address(token0));
    }

    function testRejectsIncompleteRound() public {
        feed0.setRound(3, 2_000e8, block.timestamp, block.timestamp, 2);
        vm.expectRevert(SettlementOracle.IncompleteRound.selector);
        oracle.priceUsdWad(address(token0));
    }

    function testRejectsStartedAtAfterUpdatedAt() public {
        feed0.setRound(2, 2_000e8, block.timestamp + 1, block.timestamp, 2);
        vm.expectRevert(SettlementOracle.IncompleteRound.selector);
        oracle.priceUsdWad(address(token0));
    }

    function testRejectsZeroAnswer() public {
        feed0.setRound(2, 0, block.timestamp, block.timestamp, 2);
        vm.expectRevert(SettlementOracle.InvalidPrice.selector);
        oracle.priceUsdWad(address(token0));
    }

    function testRejectsFutureTimestamp() public {
        feed0.setRound(2, 2_000e8, block.timestamp + 1, block.timestamp + 1, 2);
        vm.expectRevert(SettlementOracle.FutureTimestamp.selector);
        oracle.priceUsdWad(address(token0));
    }

    function testRejectsPoolPriceMoreThanOnePercentFromFeeds() public {
        feed0.setRound(2, 2_021e8, block.timestamp, block.timestamp, 2);
        uint160 sqrtPriceX96 = _sqrtPriceForTwoThousand();
        uint256 poolImpliedPrice = oracle.poolPriceToken1PerToken0Wad(sqrtPriceX96);
        uint256 difference = poolImpliedPrice > 2_021e18 ? poolImpliedPrice - 2_021e18 : 2_021e18 - poolImpliedPrice;
        uint256 maximumDifference = FullMath.mulDiv(2_021e18, 100, 10_000);

        vm.expectRevert(
            abi.encodeWithSelector(SettlementOracle.PoolPriceDeviationExceeded.selector, difference, maximumDifference)
        );
        oracle.validatePoolPrice(sqrtPriceX96);
    }

    function testAcceptsPoolPriceWithinOnePercentFromFeeds() public view {
        uint160 sqrtPriceX96 = _sqrtPriceForTwoThousand();
        uint256 deviationBps = oracle.validatePoolPrice(sqrtPriceX96);
        assertLe(deviationBps, 100);
    }

    function testPairedSnapshotReturnsPricesRoundsTimestampsAndDeviation() public {
        uint256 updatedAt0 = block.timestamp - 3;
        uint256 updatedAt1 = block.timestamp - 7;
        feed0.setRound(4, 2_000e8, updatedAt0, updatedAt0, 4);
        feed1.setRound(5, 1e8, updatedAt1, updatedAt1, 5);

        vm.expectCall(address(feed0), abi.encodeWithSelector(IAggregatorV3.latestRoundData.selector), 1);
        vm.expectCall(address(feed1), abi.encodeWithSelector(IAggregatorV3.latestRoundData.selector), 1);
        SettlementOracle.PriceSnapshot memory snapshot = oracle.getPriceSnapshot(_sqrtPriceForTwoThousand());

        assertEq(snapshot.price0UsdWad, 2_000e18);
        assertEq(snapshot.price1UsdWad, 1e18);
        assertEq(snapshot.roundId0, 4);
        assertEq(snapshot.roundId1, 5);
        assertEq(snapshot.updatedAt0, updatedAt0);
        assertEq(snapshot.updatedAt1, updatedAt1);
        assertLe(snapshot.poolPriceDeviationBps, 100);
    }

    function testPairedSnapshotRejectsPoolPriceDeviation() public {
        feed0.setRound(2, 2_021e8, block.timestamp, block.timestamp, 2);
        uint160 sqrtPriceX96 = _sqrtPriceForTwoThousand();
        uint256 poolImpliedPrice = oracle.poolPriceToken1PerToken0Wad(sqrtPriceX96);
        uint256 difference = poolImpliedPrice > 2_021e18 ? poolImpliedPrice - 2_021e18 : 2_021e18 - poolImpliedPrice;
        uint256 maximumDifference = FullMath.mulDiv(2_021e18, 100, 10_000);

        vm.expectRevert(
            abi.encodeWithSelector(SettlementOracle.PoolPriceDeviationExceeded.selector, difference, maximumDifference)
        );
        oracle.getPriceSnapshot(sqrtPriceX96);
    }

    function testRejectsUnorderedPoolCurrencies() public {
        vm.expectRevert(SettlementOracle.InvalidConfiguration.selector);
        new SettlementOracle(address(token1), address(token0), address(bondToken), feed1, feed0, bondFeed);
    }

    function testRejectsTokenDecimalsAboveSupportedBound() public {
        MockTokenDecimals excessiveDecimals = new MockTokenDecimals(37);
        vm.expectRevert(SettlementOracle.InvalidDecimals.selector);
        new SettlementOracle(address(token0), address(token1), address(excessiveDecimals), feed0, feed1, bondFeed);
    }

    function testRejectsFeedDecimalsAboveSupportedBound() public {
        MockAggregatorV3 excessivePrecision = _feed(19, 2_000e19, block.timestamp);
        vm.expectRevert(SettlementOracle.InvalidDecimals.selector);
        new SettlementOracle(address(token0), address(token1), address(bondToken), excessivePrecision, feed1, bondFeed);
    }

    function testRejectsUnconfiguredToken() public {
        vm.expectRevert(SettlementOracle.UnsupportedToken.selector);
        oracle.priceUsdWad(address(0xBEEF));
    }

    function testRejectsTokenWithoutCode() public {
        vm.expectRevert(SettlementOracle.InvalidToken.selector);
        new SettlementOracle(address(1), address(token1), address(bondToken), feed0, feed1, bondFeed);
    }

    function _feed(uint8 decimals_, int256 answer_, uint256 timestamp) private returns (MockAggregatorV3 feed) {
        feed = new MockAggregatorV3(decimals_);
        feed.setRound(1, answer_, timestamp, timestamp, 1);
    }

    function _sqrtPriceForTwoThousand() private view returns (uint160) {
        int256 decimalAdjustment = int256(uint256(token1.decimals())) - int256(uint256(token0.decimals()));
        int24 tick = int24(76_012 + decimalAdjustment * 23_027);
        return TickMath.getSqrtPriceAtTick(tick);
    }
}
