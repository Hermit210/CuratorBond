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
import {Curator, Mandate} from "./interfaces/ICuratorBond.sol";
import {PortfolioValuation} from "./libraries/PortfolioValuation.sol";
import {SettlementOracle} from "./oracle/SettlementOracle.sol";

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
    error OraclePoolMismatch();
    error PositionStateMismatch();
    error ValuationSnapshotNotFound();
    error InvalidAnchorIndex();
    error DepositDuringActiveEpoch();
    error RebalanceAmountExceeded();
    error EpochNotExpired();
    error EpochAlreadySettled();
    error EpochNotComparable();
    error SettlementRequired();
    error EpochStateMismatch();
    error EpochSettlementNotFound();
    error VaultClosed();
    error NoClaimableFees();
    error NoClaimableSlashedBond();

    event LiquidityAdded(PoolId indexed poolId, int24 tickLower, int24 tickUpper, uint128 liquidity);
    event PositionRebalanced(PoolId indexed poolId, int24 tickLower, int24 tickUpper, uint128 liquidity);
    event PositionWithdrawn(PoolId indexed poolId, uint128 liquidity);
    event TwinAnchorInitialized(PoolId indexed poolId, int24 tickLower, int24 tickUpper, bytes32 salt);
    event TwinPositionRecorded(
        uint64 indexed epochStart, PoolId indexed poolId, int24 tickLower, int24 tickUpper, uint128 liquidity
    );
    event TwinEpochCheckpointed(uint64 indexed epochStart, uint256 feeGrowthInside0X128, uint256 feeGrowthInside1X128);
    event EpochSettlementRecorded(
        uint64 indexed epochStart,
        uint64 observedAt,
        int256 alphaUsdWad,
        uint256 curatorEndValueUsdWad,
        uint256 twinEndValueUsdWad,
        uint80 roundId0,
        uint80 roundId1
    );
    event CuratorFeeAccrued(uint64 indexed epochStart, uint256 feeUsdWad, uint256 feeAmount0, uint256 feeAmount1);
    event CuratorFeesClaimed(address indexed curator, uint256 amount0, uint256 amount1);
    event SlashedBondAccrued(uint64 indexed epochStart, uint256 slashAmount, uint256 slashUsdWad);
    event SlashedBondClaimed(address indexed depositor, uint256 amount);

    IPoolManager public immutable poolManager;
    SettlementOracle public immutable settlementOracle;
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
        uint256 idleToken0Start;
        uint256 idleToken1Start;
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

    struct AnchorPosition {
        PoolId poolId;
        int24 tickLower;
        int24 tickUpper;
        bytes32 salt;
    }

    struct ValuationSnapshot {
        uint64 epochStart;
        uint64 observedAt;
        uint160 sqrtPriceX96;
        uint256 price0UsdWad;
        uint256 price1UsdWad;
        uint80 roundId0;
        uint80 roundId1;
        uint256 updatedAt0;
        uint256 updatedAt1;
        uint256 poolPriceDeviationBps;
        uint256 curatorPrincipal0;
        uint256 curatorPrincipal1;
        uint256 curatorPendingFees0;
        uint256 curatorPendingFees1;
        uint256 curatorIdle0;
        uint256 curatorIdle1;
        uint256 curatorStrategyValueUsdWad;
        uint256 twinPrincipal0;
        uint256 twinPrincipal1;
        uint256 twinEstimatedFees0;
        uint256 twinEstimatedFees1;
        uint256 twinIdle0;
        uint256 twinIdle1;
        uint256 twinStrategyValueUsdWad;
        uint256 anchorReserve0;
        uint256 anchorReserve1;
        uint256 anchorReserveValueUsdWad;
        uint256 curatorGrossValueUsdWad;
        uint256 twinGrossValueUsdWad;
        bool comparable;
    }

    struct EpochSettlement {
        uint64 observedAt;
        uint80 roundId0;
        uint80 roundId1;
        uint256 updatedAt0;
        uint256 updatedAt1;
        uint256 price0UsdWad;
        uint256 price1UsdWad;
        uint256 poolPriceDeviationBps;
        uint256 curatorEndValueUsdWad;
        uint256 twinEndValueUsdWad;
        int256 alphaUsdWad;
        uint256 feeUsdWad;
        uint256 feeAmount0;
        uint256 feeAmount1;
        uint256 slashAmount;
        uint256 slashUsdWad;
        bool settled;
    }

    AnchorPosition[] private _anchorPositions;
    mapping(uint64 epochStart => ValuationSnapshot) private _epochValuationSnapshots;
    mapping(uint64 epochStart => bool) private _epochValuationInitialized;
    mapping(uint64 epochStart => bool) private _epochNonComparable;
    mapping(uint64 epochStart => EpochSettlement) private _epochSettlements;
    uint256 private _accountedIdle0;
    uint256 private _accountedIdle1;
    uint256 public accruedFeeLiability0;
    uint256 public accruedFeeLiability1;
    uint256 public claimableFees0;
    uint256 public claimableFees1;
    uint256 public claimableSlashedBond;
    bool private _idleAccountingInitialized;
    bool public vaultClosed;
    uint64 public currentTwinEpochStart;
    bool private _twinEpochInitialized;
    uint256 public lastTwinFeeGrowth0X128;
    uint256 public lastTwinFeeGrowth1X128;

    struct UnlockData {
        PoolKey key;
        ModifyLiquidityParams params;
    }

    constructor(IPoolManager poolManager_, address curator_, address depositor_, SettlementOracle settlementOracle_) {
        if (
            address(poolManager_) == address(0) || curator_ == address(0) || depositor_ == address(0)
                || address(settlementOracle_) == address(0)
        ) {
            revert InvalidConfiguration();
        }
        poolManager = poolManager_;
        settlementOracle = settlementOracle_;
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

    /// @notice Initial funding is bounded by the maxima; further deposits are allowed only after epoch expiry.
    function depositAndAddLiquidity(
        PoolKey calldata key,
        int24 tickLower,
        int24 tickUpper,
        uint128 liquidity,
        uint256 amount0Max,
        uint256 amount1Max
    ) external onlyCurator nonReentrant {
        if (vaultClosed) revert VaultClosed();
        if (key.currency0.isAddressZero() || key.currency1.isAddressZero()) {
            revert UnsupportedCurrency();
        }
        if (liquidity == 0 || tickLower >= tickUpper || (amount0Max == 0 && amount1Max == 0)) {
            revert InvalidPosition();
        }

        PoolId poolId = key.toId();
        _validateOraclePool(key);
        if (_positionInitialized) {
            if (PoolId.unwrap(positionPoolId) != PoolId.unwrap(poolId)) revert InvalidPosition();
            if (!_hookEpochExpired(key)) revert DepositDuringActiveEpoch();
            _requireSettlementIfExpired(key);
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
        _markUnexpectedIdleBalances();
        uint256 balance0Before = token0.balanceOf(address(this));
        uint256 balance1Before = token1.balanceOf(address(this));
        _transferInExact(token0, amount0Max);
        _transferInExact(token1, amount1Max);

        ModifyLiquidityParams memory params = ModifyLiquidityParams({
            tickLower: tickLower, tickUpper: tickUpper, liquidityDelta: int256(uint256(liquidity)), salt: positionSalt
        });
        _unlock(key, params);

        uint64 previousEpochStart = currentTwinEpochStart;
        positionLiquidity += liquidity;
        totalShares += liquidity;
        sharesOf[depositor] += liquidity;
        (bool newTwinEpoch,,) = _syncTwinEpoch(key);

        _requireBalanceFloor(token0, balance0Before);
        _requireBalanceFloor(token1, balance1Before);
        _refund(token0, balance0Before);
        _refund(token1, balance1Before);

        if (newTwinEpoch) {
            if (
                previousEpochStart != currentTwinEpochStart && _epochValuationInitialized[previousEpochStart]
                    && !_epochSettlements[previousEpochStart].settled
            ) {
                _epochNonComparable[previousEpochStart] = true;
            }
            _fundAccruedFees();
            _captureTwinStartingIdleBalances();
            _recordEpochValuationBaseline();
        }

        emit LiquidityAdded(poolId, tickLower, tickUpper, liquidity);
    }

    /// @notice Rebalances with vault-held tokens only; maxima cap the new position and any newly initialized anchors.
    function rebalance(int24 tickLower, int24 tickUpper, uint128 liquidity, uint256 amount0Max, uint256 amount1Max)
        external
        onlyCurator
        nonReentrant
    {
        if (vaultClosed) revert VaultClosed();
        if (
            !_positionInitialized || positionLiquidity == 0 || liquidity == 0 || tickLower >= tickUpper
                || (amount0Max == 0 && amount1Max == 0)
        ) revert InvalidPosition();

        _requireSettlementIfExpired(_poolKey);
        _markUnexpectedIdleBalances();

        uint64 previousEpochStart = currentTwinEpochStart;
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
        BalanceDelta addDelta = _unlock(_poolKey, addParams);

        positionTickLower = tickLower;
        positionTickUpper = tickUpper;
        positionLiquidity = liquidity;
        (bool newTwinEpoch, uint256 anchorSpend0, uint256 anchorSpend1) = _syncTwinEpoch(_poolKey);
        if (
            _amountSpent(addDelta.amount0()) + anchorSpend0 > amount0Max
                || _amountSpent(addDelta.amount1()) + anchorSpend1 > amount1Max
        ) revert RebalanceAmountExceeded();

        if (
            newTwinEpoch && _epochValuationInitialized[previousEpochStart]
                && !_epochSettlements[previousEpochStart].settled
        ) {
            _epochNonComparable[previousEpochStart] = true;
        }
        if (newTwinEpoch) {
            _fundAccruedFees();
            _captureTwinStartingIdleBalances();
            _recordEpochValuationBaseline();
        } else {
            _setAccountedIdleBalances();
        }

        emit PositionRebalanced(positionPoolId, tickLower, tickUpper, liquidity);
    }

    function withdrawAll() external onlyDepositor nonReentrant {
        uint128 liquidity = positionLiquidity;
        if (!_positionInitialized || liquidity == 0 || totalShares == 0) revert InvalidPosition();

        IERC20 token0 = IERC20(Currency.unwrap(_poolKey.currency0));
        IERC20 token1 = IERC20(Currency.unwrap(_poolKey.currency1));
        _markUnexpectedIdleBalances();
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
        uint64 previousEpochStart = currentTwinEpochStart;
        if (_twinEpochInitialized) {
            _checkpointTwinEpoch(previousEpochStart);
            _twinEpochInitialized = false;
        }
        if (!_epochSettlements[previousEpochStart].settled) {
            vaultClosed = true;
            _epochNonComparable[previousEpochStart] = true;
        }
        if (currentTwinEpochStart != previousEpochStart && !_epochSettlements[currentTwinEpochStart].settled) {
            vaultClosed = true;
            _epochNonComparable[currentTwinEpochStart] = true;
        }

        _fundAccruedFees();
        (uint256 lpIdle0, uint256 lpIdle1) = _lpIdleBalances();
        if (lpIdle0 != 0) token0.safeTransfer(depositor, lpIdle0);
        if (lpIdle1 != 0) token1.safeTransfer(depositor, lpIdle1);
        _setAccountedIdleBalances();
        emit PositionWithdrawn(positionPoolId, liquidity);
    }

    /// @notice Transfers funded accrued performance fees to the curator without touching LP-owned assets.
    function claimFees() external onlyCurator nonReentrant returns (uint256 amount0, uint256 amount1) {
        amount0 = claimableFees0;
        amount1 = claimableFees1;
        if (amount0 == 0 && amount1 == 0) revert NoClaimableFees();

        claimableFees0 = 0;
        claimableFees1 = 0;
        accruedFeeLiability0 -= amount0;
        accruedFeeLiability1 -= amount1;

        if (amount0 != 0) IERC20(Currency.unwrap(_poolKey.currency0)).safeTransfer(curator, amount0);
        if (amount1 != 0) IERC20(Currency.unwrap(_poolKey.currency1)).safeTransfer(curator, amount1);
        emit CuratorFeesClaimed(curator, amount0, amount1);
    }

    /// @notice Transfers accrued slashed curator bond tokens to the depositor.
    function claimSlashedBond() external onlyDepositor nonReentrant returns (uint256 amount) {
        amount = claimableSlashedBond;
        if (amount == 0) revert NoClaimableSlashedBond();

        claimableSlashedBond = 0;
        IERC20(address(CuratorBondHook(address(_poolKey.hooks)).bondToken())).safeTransfer(depositor, amount);
        emit SlashedBondClaimed(depositor, amount);
    }

    function getTwinPosition(uint64 epochStart) external view returns (TwinPosition memory) {
        return _twinPositions[epochStart];
    }

    /// @notice Values the curator portfolio and passive twin using one paired oracle snapshot.
    /// @dev Twin fees are estimated from virtual fee growth, which can include non-swap growth such as donations;
    /// they are not exact counterfactual earnings. Observable external idle-balance changes invalidate comparability.
    function getCurrentValuation() external view returns (ValuationSnapshot memory valuation) {
        if (!_positionInitialized) revert InvalidPosition();
        valuation = _calculateValuation();
        valuation.comparable = _currentEpochComparable();
    }

    /// @notice Returns the immutable first valuation observed for an epoch after the vault detects its rollover.
    /// @dev observedAt is the actual snapshot time; lazy hook rollover does not guarantee a wall-clock boundary read.
    function getEpochValuationSnapshot(uint64 epochStart) external view returns (ValuationSnapshot memory snapshot) {
        if (!_epochValuationInitialized[epochStart]) revert ValuationSnapshotNotFound();
        snapshot = _epochValuationSnapshots[epochStart];
        snapshot.comparable = snapshot.comparable && !_epochNonComparable[epochStart];
        if (snapshot.comparable && epochStart == currentTwinEpochStart && !_epochSettlements[epochStart].settled) {
            snapshot.comparable = _idleBalancesMatchAccounted();
        }
    }

    /// @notice Records observed end values and relative alpha after the current hook epoch expires.
    /// @dev The valuation time is this call's timestamp, not necessarily the epoch boundary.
    function settleEpoch() external nonReentrant returns (int256 alphaUsdWad) {
        if (vaultClosed) revert VaultClosed();
        uint64 epochStart = currentTwinEpochStart;
        if (!_epochValuationInitialized[epochStart] || !_twinEpochInitialized) revert ValuationSnapshotNotFound();
        if (_epochSettlements[epochStart].settled) revert EpochAlreadySettled();

        CuratorBondHook hook = CuratorBondHook(address(_poolKey.hooks));
        (Mandate memory mandate, uint256 bond, int256 cumAlpha, int256 hwm, uint24 rebalancesThisEpoch, uint64 hookEpochStart, bool frozen) = hook.curators(curator);
        if (hookEpochStart != epochStart) revert EpochStateMismatch();
        if (block.timestamp < uint256(epochStart) + hook.epochLength()) revert EpochNotExpired();
        if (!_currentEpochComparable()) revert EpochNotComparable();

        ValuationSnapshot memory end = _calculateValuation();
        ValuationSnapshot storage start = _epochValuationSnapshots[epochStart];
        alphaUsdWad = PortfolioValuation.relativeAlphaUsdWad(
            start.curatorGrossValueUsdWad,
            end.curatorGrossValueUsdWad,
            start.twinGrossValueUsdWad,
            end.twinGrossValueUsdWad
        );

        address bondTokenAddr = address(hook.bondToken());
        if (bondTokenAddr != settlementOracle.bondToken()) revert OraclePoolMismatch();
        (uint256 bondPriceUsdWad,) = settlementOracle.priceUsdWad(bondTokenAddr);
        (, uint8 bondDecimals,) = settlementOracle.getFeedConfig(bondTokenAddr);
        uint256 bondBalanceBefore = IERC20(bondTokenAddr).balanceOf(address(this));

        (uint256 feeUsdWad,,, uint256 slashAmount, uint256 slashUsdWad) =
            hook.recordEpochAlpha(positionPoolId, epochStart, alphaUsdWad, bondPriceUsdWad, bondDecimals);
        uint256 bondReceived = IERC20(bondTokenAddr).balanceOf(address(this)) - bondBalanceBefore;
        if (bondReceived != slashAmount) revert InexactTokenTransfer();

        (uint256 feeAmount0, uint256 feeAmount1) = PortfolioValuation.feeAmountsInKind(
            feeUsdWad,
            end.price0UsdWad,
            end.price1UsdWad,
            _tokenDecimals(_poolKey.currency0),
            _tokenDecimals(_poolKey.currency1)
        );

        EpochSettlement storage settlement = _epochSettlements[epochStart];
        settlement.observedAt = end.observedAt;
        settlement.roundId0 = end.roundId0;
        settlement.roundId1 = end.roundId1;
        settlement.updatedAt0 = end.updatedAt0;
        settlement.updatedAt1 = end.updatedAt1;
        settlement.price0UsdWad = end.price0UsdWad;
        settlement.price1UsdWad = end.price1UsdWad;
        settlement.poolPriceDeviationBps = end.poolPriceDeviationBps;
        settlement.curatorEndValueUsdWad = end.curatorGrossValueUsdWad;
        settlement.twinEndValueUsdWad = end.twinGrossValueUsdWad;
        settlement.alphaUsdWad = alphaUsdWad;
        settlement.feeUsdWad = feeUsdWad;
        settlement.feeAmount0 = feeAmount0;
        settlement.feeAmount1 = feeAmount1;
        settlement.slashAmount = bondReceived;
        settlement.slashUsdWad = slashUsdWad;
        settlement.settled = true;

        if (bondReceived != 0) {
            claimableSlashedBond += bondReceived;
            emit SlashedBondAccrued(epochStart, bondReceived, slashUsdWad);
        }

        if (feeAmount0 != 0 || feeAmount1 != 0) {
            accruedFeeLiability0 += feeAmount0;
            accruedFeeLiability1 += feeAmount1;
            _fundAccruedFees();
            _setAccountedIdleBalances();
        }

        emit EpochSettlementRecorded(
            epochStart,
            end.observedAt,
            alphaUsdWad,
            end.curatorGrossValueUsdWad,
            end.twinGrossValueUsdWad,
            end.roundId0,
            end.roundId1
        );
        emit CuratorFeeAccrued(epochStart, feeUsdWad, feeAmount0, feeAmount1);
    }

    function getEpochSettlement(uint64 epochStart) external view returns (EpochSettlement memory settlement) {
        settlement = _epochSettlements[epochStart];
        if (!settlement.settled) revert EpochSettlementNotFound();
    }

    function anchorPositionCount() external view returns (uint256) {
        return _anchorPositions.length;
    }

    function getAnchorPosition(uint256 index) external view returns (AnchorPosition memory) {
        if (index >= _anchorPositions.length) revert InvalidAnchorIndex();
        return _anchorPositions[index];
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

    function _unlock(PoolKey memory key, ModifyLiquidityParams memory params) private returns (BalanceDelta delta) {
        _unlockActive = true;
        bytes memory result = poolManager.unlock(abi.encode(UnlockData({key: key, params: params})));
        _unlockActive = false;
        delta = abi.decode(result, (BalanceDelta));
    }

    function _syncTwinEpoch(PoolKey memory key)
        private
        returns (bool newTwinEpoch, uint256 anchorSpend0, uint256 anchorSpend1)
    {
        (Mandate memory mandate, uint256 bond, int256 cumAlpha, int256 hwm, uint24 rebalancesThisEpoch, uint64 epochStart, bool frozen) = CuratorBondHook(address(key.hooks)).curators(curator);
        if (_twinEpochInitialized) {
            if (currentTwinEpochStart == epochStart) return (false, 0, 0);
            _checkpointTwinEpoch(currentTwinEpochStart);
            _twinEpochInitialized = false;
        }

        if (currentTwinEpochStart == epochStart && _epochValuationInitialized[epochStart]) return (false, 0, 0);
        currentTwinEpochStart = epochStart;
        if (positionLiquidity == 0) return (false, 0, 0);
        PoolId poolId = key.toId();
        (anchorSpend0, anchorSpend1) = _ensureTwinAnchor(key, TWIN_ANCHOR_TICK_LOWER, TWIN_ANCHOR_TICK_UPPER);
        (uint256 rangeAnchorSpend0, uint256 rangeAnchorSpend1) =
            _ensureTwinAnchor(key, positionTickLower, positionTickUpper);
        anchorSpend0 += rangeAnchorSpend0;
        anchorSpend1 += rangeAnchorSpend1;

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
        return (true, anchorSpend0, anchorSpend1);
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

    function _ensureTwinAnchor(PoolKey memory key, int24 tickLower, int24 tickUpper)
        private
        returns (uint256 spend0, uint256 spend1)
    {
        PoolId poolId = key.toId();
        bytes32 anchorKey = _anchorKey(poolId, tickLower, tickUpper);
        if (_twinAnchors[anchorKey]) return (0, 0);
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
        BalanceDelta delta = _unlock(key, params);
        spend0 = _amountSpent(delta.amount0());
        spend1 = _amountSpent(delta.amount1());
        _twinAnchors[anchorKey] = true;
        _anchorPositions.push(
            AnchorPosition({poolId: poolId, tickLower: tickLower, tickUpper: tickUpper, salt: params.salt})
        );

        emit TwinAnchorInitialized(poolId, tickLower, tickUpper, params.salt);
    }

    function _validateOraclePool(PoolKey memory key) private view {
        if (
            Currency.unwrap(key.currency0) != settlementOracle.token0()
                || Currency.unwrap(key.currency1) != settlementOracle.token1()
        ) revert OraclePoolMismatch();
    }

    function _recordEpochValuationBaseline() private {
        uint64 epochStart = currentTwinEpochStart;
        if (_epochValuationInitialized[epochStart]) return;

        _setAccountedIdleBalances();
        ValuationSnapshot memory snapshot = _calculateValuation();
        _epochValuationSnapshots[epochStart] = snapshot;
        _epochValuationInitialized[epochStart] = true;
    }

    function _captureTwinStartingIdleBalances() private {
        TwinPosition storage twin = _twinPositions[currentTwinEpochStart];
        (twin.idleToken0Start, twin.idleToken1Start) = _lpIdleBalances();
    }

    function _hookEpochExpired(PoolKey memory key) private view returns (bool) {
        CuratorBondHook hook = CuratorBondHook(address(key.hooks));
        (Mandate memory mandate, uint256 bond, int256 cumAlpha, int256 hwm, uint24 rebalancesThisEpoch, uint64 epochStart, bool frozen) = hook.curators(curator);
        return block.timestamp >= uint256(epochStart) + hook.epochLength();
    }

    function _requireSettlementIfExpired(PoolKey memory key) private view {
        if (vaultClosed) revert VaultClosed();
        uint64 epochStart = currentTwinEpochStart;
        if (!_epochValuationInitialized[epochStart]) revert EpochStateMismatch();
        CuratorBondHook hook = CuratorBondHook(address(key.hooks));
        (Mandate memory mandate, uint256 bond, int256 cumAlpha, int256 hwm, uint24 rebalancesThisEpoch, uint64 hookEpochStart, bool frozen) = hook.curators(curator);
        if (hookEpochStart != epochStart) revert EpochStateMismatch();
        if (block.timestamp >= uint256(hookEpochStart) + hook.epochLength() && !_epochSettlements[epochStart].settled) {
            revert SettlementRequired();
        }
    }

    function _currentEpochComparable() private view returns (bool) {
        if (vaultClosed) return false;
        ValuationSnapshot storage baseline = _epochValuationSnapshots[currentTwinEpochStart];
        return _epochValuationInitialized[currentTwinEpochStart] && baseline.comparable
            && !_epochNonComparable[currentTwinEpochStart] && _idleBalancesMatchAccounted();
    }

    function _setAccountedIdleBalances() private {
        (_accountedIdle0, _accountedIdle1) = _lpIdleBalances();
        _idleAccountingInitialized = true;
    }

    function _idleBalancesMatchAccounted() private view returns (bool) {
        if (!_idleAccountingInitialized) return false;
        (uint256 lpIdle0, uint256 lpIdle1) = _lpIdleBalances();
        return lpIdle0 == _accountedIdle0 && lpIdle1 == _accountedIdle1;
    }

    function _lpIdleBalances() private view returns (uint256 lpIdle0, uint256 lpIdle1) {
        address token0Addr = Currency.unwrap(_poolKey.currency0);
        address token1Addr = Currency.unwrap(_poolKey.currency1);
        address bondTokenAddr = address(CuratorBondHook(address(_poolKey.hooks)).bondToken());

        uint256 reserved0 = claimableFees0 + (bondTokenAddr == token0Addr ? claimableSlashedBond : 0);
        uint256 reserved1 = claimableFees1 + (bondTokenAddr == token1Addr ? claimableSlashedBond : 0);

        uint256 balance0 = IERC20(token0Addr).balanceOf(address(this));
        uint256 balance1 = IERC20(token1Addr).balanceOf(address(this));
        lpIdle0 = balance0 > reserved0 ? balance0 - reserved0 : 0;
        lpIdle1 = balance1 > reserved1 ? balance1 - reserved1 : 0;
    }

    function _fundAccruedFees() private {
        (uint256 lpIdle0, uint256 lpIdle1) = _lpIdleBalances();
        uint256 unfunded0 = accruedFeeLiability0 - claimableFees0;
        if (unfunded0 != 0 && lpIdle0 != 0) {
            uint256 fund0 = lpIdle0 < unfunded0 ? lpIdle0 : unfunded0;
            claimableFees0 += fund0;
        }
        uint256 unfunded1 = accruedFeeLiability1 - claimableFees1;
        if (unfunded1 != 0 && lpIdle1 != 0) {
            uint256 fund1 = lpIdle1 < unfunded1 ? lpIdle1 : unfunded1;
            claimableFees1 += fund1;
        }
    }

    function _markUnexpectedIdleBalances() private {
        if (
            _idleAccountingInitialized && !_idleBalancesMatchAccounted()
                && !_epochSettlements[currentTwinEpochStart].settled
        ) {
            _epochNonComparable[currentTwinEpochStart] = true;
        }
    }

    function _amountSpent(int128 delta) private pure returns (uint256) {
        return delta < 0 ? uint256(-int256(delta)) : 0;
    }

    function _calculateValuation() private view returns (ValuationSnapshot memory valuation) {
        PoolId poolId = positionPoolId;
        (uint160 sqrtPriceX96,,,) = poolManager.getSlot0(poolId);
        SettlementOracle.PriceSnapshot memory prices = settlementOracle.getPriceSnapshot(sqrtPriceX96);
        valuation.epochStart = currentTwinEpochStart;
        valuation.observedAt = uint64(block.timestamp);
        valuation.sqrtPriceX96 = sqrtPriceX96;
        valuation.price0UsdWad = prices.price0UsdWad;
        valuation.price1UsdWad = prices.price1UsdWad;
        valuation.roundId0 = prices.roundId0;
        valuation.roundId1 = prices.roundId1;
        valuation.updatedAt0 = prices.updatedAt0;
        valuation.updatedAt1 = prices.updatedAt1;
        valuation.poolPriceDeviationBps = prices.poolPriceDeviationBps;

        uint8 decimals0 = _tokenDecimals(_poolKey.currency0);
        uint8 decimals1 = _tokenDecimals(_poolKey.currency1);
        _populateCuratorValuation(valuation, sqrtPriceX96, prices, decimals0, decimals1);
        _populateTwinValuation(valuation, poolId, sqrtPriceX96, prices, decimals0, decimals1);
        _populateAnchorValuation(valuation, poolId, sqrtPriceX96, prices, decimals0, decimals1);

        valuation.curatorGrossValueUsdWad = valuation.curatorStrategyValueUsdWad + valuation.anchorReserveValueUsdWad;
        valuation.twinGrossValueUsdWad = valuation.twinStrategyValueUsdWad + valuation.anchorReserveValueUsdWad;
        if (_twinEpochInitialized) {
            TwinPosition storage twin = _twinPositions[currentTwinEpochStart];
            valuation.comparable =
                valuation.curatorIdle0 == twin.idleToken0Start && valuation.curatorIdle1 == twin.idleToken1Start;
        }
    }

    function _tokenDecimals(Currency currency) private view returns (uint8 decimals) {
        (, decimals,) = settlementOracle.getFeedConfig(Currency.unwrap(currency));
    }

    function _populateCuratorValuation(
        ValuationSnapshot memory valuation,
        uint160 sqrtPriceX96,
        SettlementOracle.PriceSnapshot memory prices,
        uint8 decimals0,
        uint8 decimals1
    ) private view {
        PoolId poolId = positionPoolId;
        (uint128 liveLiquidity, uint256 curatorGrowth0, uint256 curatorGrowth1) =
            poolManager.getPositionInfo(poolId, address(this), positionTickLower, positionTickUpper, positionSalt);
        if (liveLiquidity != positionLiquidity) revert PositionStateMismatch();

        if (liveLiquidity != 0) {
            (valuation.curatorPrincipal0, valuation.curatorPrincipal1) = PortfolioValuation.principalAmountsAtPrice(
                sqrtPriceX96, positionTickLower, positionTickUpper, liveLiquidity
            );
            (uint256 currentGrowth0, uint256 currentGrowth1) =
                poolManager.getFeeGrowthInside(poolId, positionTickLower, positionTickUpper);
            (valuation.curatorPendingFees0, valuation.curatorPendingFees1) = PortfolioValuation.feeAmountsFromGrowth(
                liveLiquidity, curatorGrowth0, curatorGrowth1, currentGrowth0, currentGrowth1
            );
        }

        (valuation.curatorIdle0, valuation.curatorIdle1) = _lpIdleBalances();
        valuation.curatorStrategyValueUsdWad = PortfolioValuation.portfolioValueUsdWad(
            valuation.curatorPrincipal0 + valuation.curatorPendingFees0 + valuation.curatorIdle0,
            valuation.curatorPrincipal1 + valuation.curatorPendingFees1 + valuation.curatorIdle1,
            decimals0,
            decimals1,
            prices.price0UsdWad,
            prices.price1UsdWad
        );
    }

    function _populateTwinValuation(
        ValuationSnapshot memory valuation,
        PoolId poolId,
        uint160 sqrtPriceX96,
        SettlementOracle.PriceSnapshot memory prices,
        uint8 decimals0,
        uint8 decimals1
    ) private view {
        if (_twinEpochInitialized) {
            TwinPosition storage twin = _twinPositions[currentTwinEpochStart];
            (valuation.twinPrincipal0, valuation.twinPrincipal1) = PortfolioValuation.principalAmountsAtPrice(
                sqrtPriceX96, twin.tickLower, twin.tickUpper, twin.liquidity
            );
            (uint256 twinGrowth0, uint256 twinGrowth1) =
                poolManager.getFeeGrowthInside(poolId, twin.tickLower, twin.tickUpper);
            (valuation.twinEstimatedFees0, valuation.twinEstimatedFees1) = PortfolioValuation.feeAmountsFromGrowth(
                twin.liquidity, twin.feeGrowthInside0StartX128, twin.feeGrowthInside1StartX128, twinGrowth0, twinGrowth1
            );
            valuation.twinIdle0 = twin.idleToken0Start;
            valuation.twinIdle1 = twin.idleToken1Start;
            valuation.twinStrategyValueUsdWad = PortfolioValuation.portfolioValueUsdWad(
                valuation.twinPrincipal0 + valuation.twinEstimatedFees0 + valuation.twinIdle0,
                valuation.twinPrincipal1 + valuation.twinEstimatedFees1 + valuation.twinIdle1,
                decimals0,
                decimals1,
                prices.price0UsdWad,
                prices.price1UsdWad
            );
        }
    }

    function _populateAnchorValuation(
        ValuationSnapshot memory valuation,
        PoolId poolId,
        uint160 sqrtPriceX96,
        SettlementOracle.PriceSnapshot memory prices,
        uint8 decimals0,
        uint8 decimals1
    ) private view {
        (valuation.anchorReserve0, valuation.anchorReserve1) = _anchorReserveAmounts(poolId, sqrtPriceX96);
        valuation.anchorReserveValueUsdWad = PortfolioValuation.portfolioValueUsdWad(
            valuation.anchorReserve0,
            valuation.anchorReserve1,
            decimals0,
            decimals1,
            prices.price0UsdWad,
            prices.price1UsdWad
        );
    }

    function _anchorReserveAmounts(PoolId poolId, uint160 sqrtPriceX96)
        private
        view
        returns (uint256 amount0, uint256 amount1)
    {
        for (uint256 i; i < _anchorPositions.length; i++) {
            AnchorPosition storage anchor = _anchorPositions[i];
            (uint128 liquidity, uint256 growth0, uint256 growth1) =
                poolManager.getPositionInfo(poolId, address(this), anchor.tickLower, anchor.tickUpper, anchor.salt);
            if (liquidity == 0) continue;

            (uint256 principal0, uint256 principal1) =
                _amountsForLiquidity(sqrtPriceX96, anchor.tickLower, anchor.tickUpper, liquidity);
            (uint256 currentGrowth0, uint256 currentGrowth1) =
                poolManager.getFeeGrowthInside(poolId, anchor.tickLower, anchor.tickUpper);
            (uint256 fees0, uint256 fees1) =
                PortfolioValuation.feeAmountsFromGrowth(liquidity, growth0, growth1, currentGrowth0, currentGrowth1);
            amount0 += principal0 + fees0;
            amount1 += principal1 + fees1;
        }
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
