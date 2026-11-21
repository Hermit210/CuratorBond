// SPDX-License-Identifier: MIT
pragma solidity ^0.8.26;

import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import {SafeERC20} from "@openzeppelin/contracts/token/ERC20/utils/SafeERC20.sol";
import {ReentrancyGuard} from "@openzeppelin/contracts/utils/ReentrancyGuard.sol";
import {IPoolManager, ModifyLiquidityParams} from "@uniswap/v4-core/src/interfaces/IPoolManager.sol";
import {IUnlockCallback} from "@uniswap/v4-core/src/interfaces/callback/IUnlockCallback.sol";
import {SqrtPriceMath} from "@uniswap/v4-core/src/libraries/SqrtPriceMath.sol";
import {StateLibrary} from "@uniswap/v4-core/src/libraries/StateLibrary.sol";
import {TickMath} from "@uniswap/v4-core/src/libraries/TickMath.sol";
import {BalanceDelta, BalanceDeltaLibrary} from "@uniswap/v4-core/src/types/BalanceDelta.sol";
import {Currency, CurrencyLibrary} from "@uniswap/v4-core/src/types/Currency.sol";
import {PoolId, PoolIdLibrary} from "@uniswap/v4-core/src/types/PoolId.sol";
import {PoolKey} from "@uniswap/v4-core/src/types/PoolKey.sol";

import {CuratorBondHook} from "./CuratorBondHook.sol";
import {ICuratorVault} from "./interfaces/ICuratorVault.sol";

contract CuratorVault is ICuratorVault, IUnlockCallback, ReentrancyGuard {
    using BalanceDeltaLibrary for BalanceDelta;
    using CurrencyLibrary for Currency;
    using PoolIdLibrary for PoolKey;
    using SafeERC20 for IERC20;
    using StateLibrary for IPoolManager;

    int24 public constant TWIN_ANCHOR_TICK_LOWER = -600;
    int24 public constant TWIN_ANCHOR_TICK_UPPER = 600;
    uint128 public constant TWIN_ANCHOR_LIQUIDITY = 1;

    bytes32 private constant CURATOR_POSITION_TAG = keccak256("CuratorBond.CuratorPosition");
    bytes32 private constant TWIN_ANCHOR_POSITION_TAG = keccak256("CuratorBond.TwinAnchor");

    error InvalidConfiguration();
    error UnauthorizedCurator();
    error UnauthorizedDepositor();
    error OnlyPoolManager();
    error UnexpectedUnlockCallback();
    error InvalidPosition();
    error UnsupportedCurrency();
    error InexactTokenTransfer();
    error InvalidTwinAnchorRange();
    error TwinPositionNotInitialized();
    error InsufficientTokenFunding();

    event LiquidityAdded(PoolId indexed poolId, int24 tickLower, int24 tickUpper, uint128 liquidity);
    event PositionRebalanced(PoolId indexed poolId, int24 tickLower, int24 tickUpper, uint128 liquidity);
    event PositionWithdrawn(PoolId indexed poolId, uint128 liquidity);
    event TwinAnchorInitialized(PoolId indexed poolId, int24 tickLower, int24 tickUpper, bytes32 salt);
    event TwinPositionRecorded(
        uint64 indexed epochStart, PoolId indexed poolId, int24 tickLower, int24 tickUpper, uint128 liquidity
    );
    event TwinEpochCheckpointed(uint64 indexed epochStart, uint256 feeGrowthInside0X128, uint256 feeGrowthInside1X128);

    IPoolManager public immutable poolManager;
    address public immutable override curator;
    address public immutable depositor;

    uint256 public totalShares;
    mapping(address => uint256) public sharesOf;

    PoolKey private _poolKey;
    PoolId public positionPoolId;
    int24 public positionTickLower;
    int24 public positionTickUpper;
    bytes32 public positionSalt;
    uint128 public positionLiquidity;
    bool private _positionInitialized;
    bool private _unlockActive;

    struct TwinPosition {
        PoolId poolId;
        int24 tickLower;
        int24 tickUpper;
        uint128 liquidity;
        uint256 feeGrowthInside0StartX128;
        uint256 feeGrowthInside1StartX128;
        uint256 feeGrowthInside0EndX128;
        uint256 feeGrowthInside1EndX128;
        uint256 anchorFeeGrowthInside0StartX128;
        uint256 anchorFeeGrowthInside1StartX128;
        uint256 anchorFeeGrowthInside0EndX128;
        uint256 anchorFeeGrowthInside1EndX128;
    }

    mapping(uint64 epochStart => TwinPosition) private _twinPositions;
    mapping(bytes32 anchorKey => bool initialized) private _twinAnchors;
    uint64 public currentTwinEpochStart;
    bool private _twinEpochInitialized;
    uint256 public lastTwinFeeGrowth0X128;
    uint256 public lastTwinFeeGrowth1X128;

    struct UnlockData {
        PoolKey key;
        ModifyLiquidityParams params;
    }

    constructor(IPoolManager poolManager_, address curator_, address depositor_) {
        if (address(poolManager_) == address(0) || curator_ == address(0) || depositor_ == address(0)) {
            revert InvalidConfiguration();
        }
        poolManager = poolManager_;
        curator = curator_;
        depositor = depositor_;
    }

    modifier onlyCurator() {
        if (msg.sender != curator) revert UnauthorizedCurator();
        _;
    }

    modifier onlyDepositor() {
        if (msg.sender != depositor) revert UnauthorizedDepositor();
        _;
    }

    /// @notice Max amounts bound all new token funding, including anchors initialized by this call.
    function depositAndAddLiquidity(
        PoolKey calldata key,
        int24 tickLower,
        int24 tickUpper,
        uint128 liquidity,
        uint256 amount0Max,
        uint256 amount1Max
    ) external onlyCurator nonReentrant {
        if (key.currency0.isAddressZero() || key.currency1.isAddressZero()) {
            revert UnsupportedCurrency();
        }
        if (liquidity == 0 || tickLower >= tickUpper || (amount0Max == 0 && amount1Max == 0)) {
            revert InvalidPosition();
        }

        PoolId poolId = key.toId();
        if (_positionInitialized) {
            if (PoolId.unwrap(positionPoolId) != PoolId.unwrap(poolId)) revert InvalidPosition();
            if (positionLiquidity != 0 && (tickLower != positionTickLower || tickUpper != positionTickUpper)) {
                revert InvalidPosition();
            }
            positionTickLower = tickLower;
            positionTickUpper = tickUpper;
        } else {
            _poolKey = key;
            positionPoolId = poolId;
            positionTickLower = tickLower;
            positionTickUpper = tickUpper;
            positionSalt = _curatorPositionSalt(poolId);
            _positionInitialized = true;
        }

        IERC20 token0 = IERC20(Currency.unwrap(key.currency0));
        IERC20 token1 = IERC20(Currency.unwrap(key.currency1));
        uint256 balance0Before = token0.balanceOf(address(this));
        uint256 balance1Before = token1.balanceOf(address(this));
        _transferInExact(token0, amount0Max);
        _transferInExact(token1, amount1Max);

        ModifyLiquidityParams memory params = ModifyLiquidityParams({
            tickLower: tickLower, tickUpper: tickUpper, liquidityDelta: int256(uint256(liquidity)), salt: positionSalt
        });
        _unlock(key, params);

        positionLiquidity += liquidity;
        totalShares += liquidity;
        sharesOf[depositor] += liquidity;
        _syncTwinEpoch(key);

        _requireBalanceFloor(token0, balance0Before);
        _requireBalanceFloor(token1, balance1Before);
        _refund(token0, balance0Before);
        _refund(token1, balance1Before);

        emit LiquidityAdded(poolId, tickLower, tickUpper, liquidity);
    }

    function rebalance(int24 tickLower, int24 tickUpper, uint128 liquidity, uint256 amount0Max, uint256 amount1Max)
        external
        onlyCurator
        nonReentrant
    {
        if (
            !_positionInitialized || positionLiquidity == 0 || liquidity == 0 || tickLower >= tickUpper
                || (amount0Max == 0 && amount1Max == 0)
        ) revert InvalidPosition();

        IERC20 token0 = IERC20(Currency.unwrap(_poolKey.currency0));
        IERC20 token1 = IERC20(Currency.unwrap(_poolKey.currency1));
        uint256 balance0Before = token0.balanceOf(address(this));
        uint256 balance1Before = token1.balanceOf(address(this));
        _transferInExact(token0, amount0Max);
        _transferInExact(token1, amount1Max);

        uint128 previousLiquidity = positionLiquidity;
        ModifyLiquidityParams memory removeParams = ModifyLiquidityParams({
            tickLower: positionTickLower,
            tickUpper: positionTickUpper,
            liquidityDelta: -int256(uint256(previousLiquidity)),
            salt: positionSalt
        });
        _unlock(_poolKey, removeParams);

        ModifyLiquidityParams memory addParams = ModifyLiquidityParams({
            tickLower: tickLower, tickUpper: tickUpper, liquidityDelta: int256(uint256(liquidity)), salt: positionSalt
        });
        _unlock(_poolKey, addParams);

        positionTickLower = tickLower;
        positionTickUpper = tickUpper;
        positionLiquidity = liquidity;
        totalShares = liquidity;
        sharesOf[depositor] = liquidity;
        _syncTwinEpoch(_poolKey);

        _requireBalanceFloor(token0, balance0Before);
        _requireBalanceFloor(token1, balance1Before);
        _refund(token0, balance0Before);
        _refund(token1, balance1Before);
        emit PositionRebalanced(positionPoolId, tickLower, tickUpper, liquidity);
    }

    function withdrawAll() external onlyDepositor nonReentrant {
        uint128 liquidity = positionLiquidity;
        if (!_positionInitialized || liquidity == 0 || totalShares == 0) revert InvalidPosition();

        IERC20 token0 = IERC20(Currency.unwrap(_poolKey.currency0));
        IERC20 token1 = IERC20(Currency.unwrap(_poolKey.currency1));
        uint256 balance0Before = token0.balanceOf(address(this));
        uint256 balance1Before = token1.balanceOf(address(this));
        ModifyLiquidityParams memory params = ModifyLiquidityParams({
            tickLower: positionTickLower,
            tickUpper: positionTickUpper,
            liquidityDelta: -int256(uint256(liquidity)),
            salt: positionSalt
        });
        _unlock(_poolKey, params);

        positionLiquidity = 0;
        sharesOf[depositor] = 0;
        totalShares = 0;
        _syncTwinEpoch(_poolKey);

        _transferBalanceIncrease(token0, balance0Before, depositor);
        _transferBalanceIncrease(token1, balance1Before, depositor);
        emit PositionWithdrawn(positionPoolId, liquidity);
    }

    function getTwinPosition(uint64 epochStart) external view returns (TwinPosition memory) {
        return _twinPositions[epochStart];
    }

    function getCurrentTwinFeeGrowthDelta() external view returns (uint256 feeGrowth0X128, uint256 feeGrowth1X128) {
        if (!_twinEpochInitialized) revert TwinPositionNotInitialized();
        TwinPosition storage twin = _twinPositions[currentTwinEpochStart];
        (uint256 feeGrowth0, uint256 feeGrowth1) =
            poolManager.getFeeGrowthInside(twin.poolId, twin.tickLower, twin.tickUpper);
        unchecked {
            feeGrowth0X128 = feeGrowth0 - twin.feeGrowthInside0StartX128;
            feeGrowth1X128 = feeGrowth1 - twin.feeGrowthInside1StartX128;
        }
    }

    function isTwinAnchorInitialized(PoolId poolId, int24 tickLower, int24 tickUpper) external view returns (bool) {
        return _twinAnchors[_anchorKey(poolId, tickLower, tickUpper)];
    }

    function anchorPositionSalt(PoolId poolId, int24 tickLower, int24 tickUpper) public view returns (bytes32) {
        return
            keccak256(abi.encode(address(this), PoolId.unwrap(poolId), tickLower, tickUpper, TWIN_ANCHOR_POSITION_TAG));
    }

    function unlockCallback(bytes calldata data) external override returns (bytes memory) {
        if (msg.sender != address(poolManager)) revert OnlyPoolManager();
        if (!_unlockActive) revert UnexpectedUnlockCallback();

        UnlockData memory unlockData = abi.decode(data, (UnlockData));
        (BalanceDelta callerDelta,) = poolManager.modifyLiquidity(unlockData.key, unlockData.params, bytes(""));
        _settleDelta(unlockData.key.currency0, callerDelta.amount0());
        _settleDelta(unlockData.key.currency1, callerDelta.amount1());
        return abi.encode(callerDelta);
    }

    function _unlock(PoolKey memory key, ModifyLiquidityParams memory params) private {
        _unlockActive = true;
        poolManager.unlock(abi.encode(UnlockData({key: key, params: params})));
        _unlockActive = false;
    }

    function _syncTwinEpoch(PoolKey memory key) private {
        (,,,,, uint64 epochStart,) = CuratorBondHook(address(key.hooks)).curators(curator);
        if (_twinEpochInitialized) {
            if (currentTwinEpochStart == epochStart) return;
            _checkpointTwinEpoch(currentTwinEpochStart);
            _twinEpochInitialized = false;
        }

        currentTwinEpochStart = epochStart;
        if (positionLiquidity == 0) return;
        PoolId poolId = key.toId();
        _ensureTwinAnchor(key, TWIN_ANCHOR_TICK_LOWER, TWIN_ANCHOR_TICK_UPPER);
        _ensureTwinAnchor(key, positionTickLower, positionTickUpper);

        (uint256 feeGrowth0, uint256 feeGrowth1) =
            poolManager.getFeeGrowthInside(poolId, positionTickLower, positionTickUpper);
        (uint256 anchorFeeGrowth0, uint256 anchorFeeGrowth1) =
            poolManager.getFeeGrowthInside(poolId, TWIN_ANCHOR_TICK_LOWER, TWIN_ANCHOR_TICK_UPPER);

        TwinPosition storage twin = _twinPositions[epochStart];
        twin.poolId = poolId;
        twin.tickLower = positionTickLower;
        twin.tickUpper = positionTickUpper;
        twin.liquidity = positionLiquidity;
        twin.feeGrowthInside0StartX128 = feeGrowth0;
        twin.feeGrowthInside1StartX128 = feeGrowth1;
        twin.anchorFeeGrowthInside0StartX128 = anchorFeeGrowth0;
        twin.anchorFeeGrowthInside1StartX128 = anchorFeeGrowth1;
        _twinEpochInitialized = true;

        emit TwinPositionRecorded(epochStart, poolId, positionTickLower, positionTickUpper, positionLiquidity);
    }

    function _checkpointTwinEpoch(uint64 epochStart) private {
        TwinPosition storage twin = _twinPositions[epochStart];
        (twin.feeGrowthInside0EndX128, twin.feeGrowthInside1EndX128) =
            poolManager.getFeeGrowthInside(twin.poolId, twin.tickLower, twin.tickUpper);
        (twin.anchorFeeGrowthInside0EndX128, twin.anchorFeeGrowthInside1EndX128) =
            poolManager.getFeeGrowthInside(twin.poolId, TWIN_ANCHOR_TICK_LOWER, TWIN_ANCHOR_TICK_UPPER);
        unchecked {
            lastTwinFeeGrowth0X128 = twin.feeGrowthInside0EndX128 - twin.feeGrowthInside0StartX128;
            lastTwinFeeGrowth1X128 = twin.feeGrowthInside1EndX128 - twin.feeGrowthInside1StartX128;
        }
        emit TwinEpochCheckpointed(epochStart, twin.feeGrowthInside0EndX128, twin.feeGrowthInside1EndX128);
    }

    function _ensureTwinAnchor(PoolKey memory key, int24 tickLower, int24 tickUpper) private {
        PoolId poolId = key.toId();
        bytes32 anchorKey = _anchorKey(poolId, tickLower, tickUpper);
        if (_twinAnchors[anchorKey]) return;
        if (
            key.tickSpacing <= 0 || tickLower % key.tickSpacing != 0 || tickUpper % key.tickSpacing != 0
                || tickLower >= tickUpper
        ) revert InvalidTwinAnchorRange();

        (uint160 sqrtPriceX96,,,) = poolManager.getSlot0(poolId);
        (uint256 amount0, uint256 amount1) =
            _amountsForLiquidity(sqrtPriceX96, tickLower, tickUpper, TWIN_ANCHOR_LIQUIDITY);
        if (
            IERC20(Currency.unwrap(key.currency0)).balanceOf(address(this)) < amount0
                || IERC20(Currency.unwrap(key.currency1)).balanceOf(address(this)) < amount1
        ) revert InsufficientTokenFunding();

        ModifyLiquidityParams memory params = ModifyLiquidityParams({
            tickLower: tickLower,
            tickUpper: tickUpper,
            liquidityDelta: int256(uint256(TWIN_ANCHOR_LIQUIDITY)),
            salt: anchorPositionSalt(poolId, tickLower, tickUpper)
        });
        _unlock(key, params);
        _twinAnchors[anchorKey] = true;

        emit TwinAnchorInitialized(poolId, tickLower, tickUpper, params.salt);
    }

    function _amountsForLiquidity(uint160 sqrtPriceX96, int24 tickLower, int24 tickUpper, uint128 liquidity)
        private
        pure
        returns (uint256 amount0, uint256 amount1)
    {
        uint160 sqrtPriceLowerX96 = TickMath.getSqrtPriceAtTick(tickLower);
        uint160 sqrtPriceUpperX96 = TickMath.getSqrtPriceAtTick(tickUpper);
        if (sqrtPriceX96 <= sqrtPriceLowerX96) {
            amount0 = SqrtPriceMath.getAmount0Delta(sqrtPriceLowerX96, sqrtPriceUpperX96, liquidity, true);
        } else if (sqrtPriceX96 < sqrtPriceUpperX96) {
            amount0 = SqrtPriceMath.getAmount0Delta(sqrtPriceX96, sqrtPriceUpperX96, liquidity, true);
            amount1 = SqrtPriceMath.getAmount1Delta(sqrtPriceLowerX96, sqrtPriceX96, liquidity, true);
        } else {
            amount1 = SqrtPriceMath.getAmount1Delta(sqrtPriceLowerX96, sqrtPriceUpperX96, liquidity, true);
        }
    }

    function _curatorPositionSalt(PoolId poolId) private view returns (bytes32) {
        return keccak256(abi.encode(address(this), PoolId.unwrap(poolId), CURATOR_POSITION_TAG));
    }

    function _anchorKey(PoolId poolId, int24 tickLower, int24 tickUpper) private pure returns (bytes32) {
        return keccak256(abi.encode(PoolId.unwrap(poolId), tickLower, tickUpper));
    }

    function _settleDelta(Currency currency, int128 delta) private {
        if (delta < 0) {
            uint256 amount = uint256(-int256(delta));
            poolManager.sync(currency);
            IERC20(Currency.unwrap(currency)).safeTransfer(address(poolManager), amount);
            poolManager.settle();
        } else if (delta > 0) {
            poolManager.take(currency, address(this), uint256(uint128(delta)));
        }
    }

    function _transferInExact(IERC20 token, uint256 amount) private {
        uint256 beforeBalance = token.balanceOf(address(this));
        token.safeTransferFrom(depositor, address(this), amount);
        if (token.balanceOf(address(this)) - beforeBalance != amount) revert InexactTokenTransfer();
    }

    function _requireBalanceFloor(IERC20 token, uint256 balanceFloor) private view {
        if (token.balanceOf(address(this)) < balanceFloor) revert InsufficientTokenFunding();
    }

    function _refund(IERC20 token, uint256 balanceBefore) private {
        _transferBalanceIncrease(token, balanceBefore, depositor);
    }

    function _transferBalanceIncrease(IERC20 token, uint256 balanceBefore, address recipient) private {
        uint256 balanceAfter = token.balanceOf(address(this));
        if (balanceAfter > balanceBefore) token.safeTransfer(recipient, balanceAfter - balanceBefore);
    }
}
