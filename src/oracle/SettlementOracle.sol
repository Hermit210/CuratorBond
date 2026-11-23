// SPDX-License-Identifier: MIT
pragma solidity ^0.8.26;

import {IERC20Metadata} from "@openzeppelin/contracts/token/ERC20/extensions/IERC20Metadata.sol";
import {FullMath} from "@uniswap/v4-core/src/libraries/FullMath.sol";
import {TickMath} from "@uniswap/v4-core/src/libraries/TickMath.sol";

import {IAggregatorV3} from "../interfaces/IAggregatorV3.sol";

contract SettlementOracle {
    error InvalidConfiguration();
    error InvalidDecimals();
    error InvalidFeed();
    error InvalidToken();
    error InvalidPrice();
    error IncompleteRound();
    error StalePrice();
    error FutureTimestamp();
    error UnsupportedToken();
    error InvalidSqrtPrice();
    error PoolPriceDeviationExceeded(uint256 difference, uint256 maximumDifference);

    uint256 public constant WAD = 1e18;
    uint256 public constant BPS_DENOMINATOR = 10_000;
    uint256 public constant MAX_PRICE_DEVIATION_BPS = 100;
    uint256 public constant MAX_STALENESS = 1 hours;
    uint8 public constant MAX_TOKEN_DECIMALS = 36;
    uint8 public constant MAX_FEED_DECIMALS = 18;

    struct FeedConfig {
        IAggregatorV3 feed;
        uint8 tokenDecimals;
        uint8 feedDecimals;
    }

    struct PriceSnapshot {
        uint256 price0UsdWad;
        uint256 price1UsdWad;
        uint80 roundId0;
        uint80 roundId1;
        uint256 updatedAt0;
        uint256 updatedAt1;
        uint256 poolPriceDeviationBps;
    }

    address public immutable token0;
    address public immutable token1;
    address public immutable bondToken;

    mapping(address token => FeedConfig config) private _feedConfigs;

    constructor(
        address token0_,
        address token1_,
        address bondToken_,
        IAggregatorV3 feed0_,
        IAggregatorV3 feed1_,
        IAggregatorV3 bondFeed_
    ) {
        if (
            token0_ == address(0) || token1_ == address(0) || bondToken_ == address(0)
                || uint160(token0_) >= uint160(token1_)
        ) revert InvalidConfiguration();

        token0 = token0_;
        token1 = token1_;
        bondToken = bondToken_;

        _configureFeed(token0_, feed0_);
        _configureFeed(token1_, feed1_);

        if (bondToken_ != token0_ && bondToken_ != token1_) {
            _configureFeed(bondToken_, bondFeed_);
        }
    }

    function getFeedConfig(address token)
        external
        view
        returns (IAggregatorV3 feed, uint8 tokenDecimals, uint8 feedDecimals)
    {
        FeedConfig memory config = _feedConfigs[token];
        if (address(config.feed) == address(0)) revert UnsupportedToken();
        return (config.feed, config.tokenDecimals, config.feedDecimals);
    }

    function priceUsdWad(address token) public view returns (uint256 price, uint256 updatedAt) {
        FeedConfig memory config = _feedConfigs[token];
        if (address(config.feed) == address(0)) revert UnsupportedToken();

        (price, updatedAt,) = _readPrice(config);
    }

    function getPriceSnapshot(uint160 sqrtPriceX96) external view returns (PriceSnapshot memory snapshot) {
        FeedConfig memory config0 = _feedConfigs[token0];
        FeedConfig memory config1 = _feedConfigs[token1];
        if (address(config0.feed) == address(0) || address(config1.feed) == address(0)) revert UnsupportedToken();

        (snapshot.price0UsdWad, snapshot.updatedAt0, snapshot.roundId0) = _readPrice(config0);
        (snapshot.price1UsdWad, snapshot.updatedAt1, snapshot.roundId1) = _readPrice(config1);
        snapshot.poolPriceDeviationBps = _validatePoolPrice(sqrtPriceX96, snapshot.price0UsdWad, snapshot.price1UsdWad);
    }

    function _readPrice(FeedConfig memory config)
        private
        view
        returns (uint256 price, uint256 updatedAt, uint80 roundId)
    {
        uint256 startedAt;
        uint256 timestamp;
        int256 answer;
        uint80 answeredInRound;
        (roundId, answer, startedAt, timestamp, answeredInRound) = config.feed.latestRoundData();
        if (roundId == 0 || startedAt == 0 || timestamp == 0 || startedAt > timestamp || answeredInRound < roundId) {
            revert IncompleteRound();
        }
        if (answer <= 0) revert InvalidPrice();
        if (timestamp > block.timestamp) revert FutureTimestamp();
        if (block.timestamp - timestamp > MAX_STALENESS) revert StalePrice();

        price = FullMath.mulDiv(uint256(answer), WAD, 10 ** uint256(config.feedDecimals));
        if (price == 0) revert InvalidPrice();
        updatedAt = timestamp;
    }

    function poolPriceToken1PerToken0Wad(uint160 sqrtPriceX96) public view returns (uint256) {
        if (sqrtPriceX96 < TickMath.MIN_SQRT_PRICE || sqrtPriceX96 > TickMath.MAX_SQRT_PRICE) {
            revert InvalidSqrtPrice();
        }

        FeedConfig memory config0 = _feedConfigs[token0];
        FeedConfig memory config1 = _feedConfigs[token1];
        // Keep Q128 precision until after converting from raw units to human token units.
        uint256 ratioX128 = FullMath.mulDiv(sqrtPriceX96, sqrtPriceX96, 1 << 64);

        uint256 numeratorScale = WAD * (10 ** uint256(config0.tokenDecimals));
        uint256 denominatorScale = (1 << 128) * (10 ** uint256(config1.tokenDecimals));
        return FullMath.mulDiv(ratioX128, numeratorScale, denominatorScale);
    }

    function validatePoolPrice(uint160 sqrtPriceX96) external view returns (uint256 deviationBps) {
        (uint256 price0UsdWad,) = priceUsdWad(token0);
        (uint256 price1UsdWad,) = priceUsdWad(token1);
        return _validatePoolPrice(sqrtPriceX96, price0UsdWad, price1UsdWad);
    }

    function _validatePoolPrice(uint160 sqrtPriceX96, uint256 price0UsdWad, uint256 price1UsdWad)
        private
        view
        returns (uint256 deviationBps)
    {
        uint256 poolRatioWad = poolPriceToken1PerToken0Wad(sqrtPriceX96);
        uint256 poolImpliedPrice0UsdWad = FullMath.mulDiv(poolRatioWad, price1UsdWad, WAD);

        uint256 difference = poolImpliedPrice0UsdWad > price0UsdWad
            ? poolImpliedPrice0UsdWad - price0UsdWad
            : price0UsdWad - poolImpliedPrice0UsdWad;
        uint256 maximumDifference = FullMath.mulDiv(price0UsdWad, MAX_PRICE_DEVIATION_BPS, BPS_DENOMINATOR);
        if (difference > maximumDifference) {
            revert PoolPriceDeviationExceeded(difference, maximumDifference);
        }

        deviationBps = FullMath.mulDiv(difference, BPS_DENOMINATOR, price0UsdWad);
    }

    function _configureFeed(address token, IAggregatorV3 feed) private {
        if (token.code.length == 0) revert InvalidToken();
        if (address(feed).code.length == 0) revert InvalidFeed();

        uint8 tokenDecimals = IERC20Metadata(token).decimals();
        uint8 feedDecimals = feed.decimals();
        if (tokenDecimals > MAX_TOKEN_DECIMALS || feedDecimals > MAX_FEED_DECIMALS) {
            revert InvalidDecimals();
        }

        _feedConfigs[token] = FeedConfig({feed: feed, tokenDecimals: tokenDecimals, feedDecimals: feedDecimals});
    }
}
