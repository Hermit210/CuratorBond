// SPDX-License-Identifier: MIT
pragma solidity ^0.8.26;

import {BaseHook} from "@openzeppelin/uniswap-hooks/src/base/BaseHook.sol";
import {Hooks} from "@uniswap/v4-core/src/libraries/Hooks.sol";
import {IPoolManager, ModifyLiquidityParams} from "@uniswap/v4-core/src/interfaces/IPoolManager.sol";
import {PoolKey} from "@uniswap/v4-core/src/types/PoolKey.sol";
import {PoolId, PoolIdLibrary} from "@uniswap/v4-core/src/types/PoolId.sol";

import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import {SafeERC20} from "@openzeppelin/contracts/token/ERC20/utils/SafeERC20.sol";
import {ReentrancyGuard} from "@openzeppelin/contracts/utils/ReentrancyGuard.sol";

import {Curator, Mandate} from "./interfaces/ICuratorBond.sol";
import {ICuratorVault} from "./interfaces/ICuratorVault.sol";
import {PortfolioValuation} from "./libraries/PortfolioValuation.sol";

contract CuratorBondHook is BaseHook, ReentrancyGuard {
    using SafeERC20 for IERC20;
    using PoolIdLibrary for PoolKey;

    error InvalidMandate();
    error InsufficientBond();
    error VaultNotRegistered();
    error CuratorFrozen();
    error MandateRangeExceeded();
    error RebalanceLimitExceeded();
    error TopUpRequired();
    error InvalidVault();
    error InvalidConfiguration();
    error InsufficientBondReceived();
    error EpochNotExpired();
    error EpochAlreadySettled();
    error EpochStateMismatch();

    event CuratorRegistered(address indexed curator, address indexed vault, uint256 bond);
    event BondToppedUp(address indexed curator, uint256 amount);
    event RebalanceRecorded(address indexed vault, uint24 count);
    event EpochAlphaRecorded(
        address indexed curator,
        address indexed vault,
        PoolId indexed poolId,
        uint64 epochStart,
        int256 epochAlpha,
        int256 newCumAlpha,
        int256 newHwm,
        uint256 feeUsdWad
    );
    event BondSlashed(
        address indexed curator,
        address indexed vault,
        PoolId indexed poolId,
        uint64 epochStart,
        uint256 slashAmount,
        uint256 slashUsdWad,
        uint256 remainingBond,
        bool frozen
    );

    IERC20 public immutable bondToken;
    uint256 public immutable baseBond;
    uint256 public immutable bondPerRiskUnit;
    uint64 public immutable epochLength;

    mapping(address => Curator) public curators;
    mapping(address => address) public vaultToCurator;
    mapping(address => bool) public registeredVault;
    mapping(address => bool) public registeredCurator;
    mapping(address => mapping(PoolId => address)) public vaultCuratorByPool;
    mapping(address => mapping(PoolId => mapping(bytes32 => uint64))) private pendingRemovalEpoch;
    mapping(address => mapping(PoolId => mapping(bytes32 => uint24))) private pendingRemovalCount;
    mapping(address => mapping(PoolId => mapping(uint64 => bool))) public epochAlphaRecorded;

    constructor(
        IPoolManager poolManager_,
        IERC20 bondToken_,
        uint256 baseBond_,
        uint256 bondPerRiskUnit_,
        uint64 epochLength_
    ) BaseHook(poolManager_) {
        if (
            address(poolManager_) == address(0) || address(bondToken_) == address(0) || epochLength_ == 0
                || (baseBond_ == 0 && bondPerRiskUnit_ == 0)
        ) revert InvalidConfiguration();
        bondToken = bondToken_;
        baseBond = baseBond_;
        bondPerRiskUnit = bondPerRiskUnit_;
        epochLength = epochLength_;
    }

    function getHookPermissions() public pure override returns (Hooks.Permissions memory) {
        return Hooks.Permissions({
            beforeInitialize: false,
            afterInitialize: false,
            beforeAddLiquidity: true,
            afterAddLiquidity: false,
            beforeRemoveLiquidity: true,
            afterRemoveLiquidity: false,
            beforeSwap: false,
            afterSwap: false,
            beforeDonate: false,
            afterDonate: false,
            beforeSwapReturnDelta: false,
            afterSwapReturnDelta: false,
            afterAddLiquidityReturnDelta: false,
            afterRemoveLiquidityReturnDelta: false
        });
    }

    function requiredBond(Mandate calldata mandate) public view returns (uint256) {
        return _requiredBond(mandate);
    }

    function _requiredBond(Mandate memory mandate) private view returns (uint256) {
        if (
            mandate.maxRangeWidthTicks <= 0 || mandate.maxRebalancesPerEpoch == 0 || mandate.feeBps > 10_000
                || mandate.maxSlashBpsPerEpoch > 10_000
        ) revert InvalidMandate();

        uint256 riskUnits = uint256(uint24(mandate.maxRebalancesPerEpoch)) * uint256(int256(mandate.maxRangeWidthTicks));
        return baseBond + bondPerRiskUnit * riskUnits;
    }

    function register(address vault, PoolId poolId, Mandate calldata mandate) external nonReentrant {
        if (
            vault == address(0) || vault.code.length == 0 || registeredVault[vault] || registeredCurator[msg.sender]
                || vaultCuratorByPool[vault][poolId] != address(0)
        ) revert InvalidVault();
        if (ICuratorVault(vault).curator() != msg.sender) revert InvalidVault();

        uint256 required = requiredBond(mandate);
        if (bondToken.balanceOf(msg.sender) < required || bondToken.allowance(msg.sender, address(this)) < required) {
            revert InsufficientBond();
        }
        uint256 balanceBefore = bondToken.balanceOf(address(this));
        bondToken.safeTransferFrom(msg.sender, address(this), required);
        uint256 received = bondToken.balanceOf(address(this)) - balanceBefore;
        if (received != required) revert InsufficientBondReceived();

        curators[msg.sender] = Curator({
            mandate: mandate,
            bond: required,
            cumAlpha: 0,
            hwm: 0,
            rebalancesThisEpoch: 0,
            epochStart: uint64(block.timestamp),
            frozen: false
        });
        vaultToCurator[vault] = msg.sender;
        registeredVault[vault] = true;
        registeredCurator[msg.sender] = true;
        vaultCuratorByPool[vault][poolId] = msg.sender;

        emit CuratorRegistered(msg.sender, vault, required);
    }

    function topUpBond(uint256 amount) external nonReentrant {
        if (!registeredCurator[msg.sender]) revert InvalidVault();
        if (amount == 0) revert TopUpRequired();
        uint256 balanceBefore = bondToken.balanceOf(address(this));
        bondToken.safeTransferFrom(msg.sender, address(this), amount);
        uint256 received = bondToken.balanceOf(address(this)) - balanceBefore;
        if (received != amount) revert InsufficientBondReceived();

        Curator storage curatorState = curators[msg.sender];
        curatorState.bond += received;
        uint256 required = _requiredBond(curatorState.mandate);
        if (curatorState.bond >= required) curatorState.frozen = false;
        emit BondToppedUp(msg.sender, amount);
    }

    /// @notice Records settled epoch alpha from the registered vault, updates cumulative alpha and HWM,
    ///         and slashes the curator bond if epoch alpha is negative.
    /// @param poolId Pool identifier for the vault/curator pair.
    /// @param epochStart Start timestamp of the settled epoch.
    /// @param epochAlpha Signed relative alpha (USD WAD) for the settled epoch.
    /// @param bondPriceUsdWad Oracle price of bondToken in USD WAD.
    /// @param bondTokenDecimals Decimals of bondToken.
    /// @return feeUsdWad Eligible performance fee in USD WAD (zero when not above prior HWM).
    /// @return newCumAlpha Updated cumulative alpha (signed USD WAD).
    /// @return newHwm Updated high-water mark (signed USD WAD).
    /// @return slashAmount Actual raw bondToken amount transferred to the vault.
    /// @return slashUsdWad Actual USD WAD value of slashAmount.
    function recordEpochAlpha(
        PoolId poolId,
        uint64 epochStart,
        int256 epochAlpha,
        uint256 bondPriceUsdWad,
        uint8 bondTokenDecimals
    )
        external
        nonReentrant
        returns (uint256 feeUsdWad, int256 newCumAlpha, int256 newHwm, uint256 slashAmount, uint256 slashUsdWad)
    {
        if (!registeredVault[msg.sender]) revert VaultNotRegistered();
        address curator = vaultToCurator[msg.sender];
        if (curator == address(0) || vaultCuratorByPool[msg.sender][poolId] != curator) {
            revert VaultNotRegistered();
        }

        Curator storage curatorState = curators[curator];
        if (epochStart != curatorState.epochStart) revert EpochStateMismatch();
        if (block.timestamp < uint256(epochStart) + epochLength) revert EpochNotExpired();
        if (epochAlphaRecorded[msg.sender][poolId][epochStart]) revert EpochAlreadySettled();

        epochAlphaRecorded[msg.sender][poolId][epochStart] = true;

        (newCumAlpha, newHwm, feeUsdWad) = PortfolioValuation.calculateHwmAndFee(
            curatorState.cumAlpha, curatorState.hwm, epochAlpha, curatorState.mandate.feeBps
        );
        curatorState.cumAlpha = newCumAlpha;
        curatorState.hwm = newHwm;

        (slashAmount, slashUsdWad) = PortfolioValuation.calculateSlash(
            epochAlpha, curatorState.bond, curatorState.mandate.maxSlashBpsPerEpoch, bondPriceUsdWad, bondTokenDecimals
        );

        if (slashAmount != 0) {
            curatorState.bond -= slashAmount;
            if (curatorState.bond < _requiredBond(curatorState.mandate)) {
                curatorState.frozen = true;
            }
            uint256 balanceBefore = bondToken.balanceOf(address(this));
            bondToken.safeTransfer(msg.sender, slashAmount);
            uint256 balanceAfter = bondToken.balanceOf(address(this));
            if (balanceBefore - balanceAfter != slashAmount) revert InsufficientBondReceived();

            emit BondSlashed(
                curator,
                msg.sender,
                poolId,
                epochStart,
                slashAmount,
                slashUsdWad,
                curatorState.bond,
                curatorState.frozen
            );
        }

        emit EpochAlphaRecorded(curator, msg.sender, poolId, epochStart, epochAlpha, newCumAlpha, newHwm, feeUsdWad);
    }

    function _beforeAddLiquidity(
        address sender,
        PoolKey calldata key,
        ModifyLiquidityParams calldata params,
        bytes calldata
    ) internal override returns (bytes4) {
        address curator = _validateLiquidityChange(sender, key.toId(), true);
        Curator storage curatorState = curators[curator];

        int24 lower = params.tickLower;
        int24 upper = params.tickUpper;
        int24 rangeWidth = upper - lower;
        if (rangeWidth > curatorState.mandate.maxRangeWidthTicks) revert MandateRangeExceeded();

        _recordAddLiquidity(sender, key.toId(), params.salt, curatorState);
        return BaseHook.beforeAddLiquidity.selector;
    }

    function _beforeRemoveLiquidity(
        address sender,
        PoolKey calldata key,
        ModifyLiquidityParams calldata params,
        bytes calldata
    ) internal override returns (bytes4) {
        address curator = _validateLiquidityChange(sender, key.toId(), false);
        Curator storage curatorState = curators[curator];

        int24 lower = params.tickLower;
        int24 upper = params.tickUpper;
        int24 rangeWidth = upper - lower;
        if (rangeWidth > curatorState.mandate.maxRangeWidthTicks) revert MandateRangeExceeded();

        if (params.liquidityDelta < 0 && block.timestamp < uint256(curatorState.epochStart) + epochLength) {
            uint64 currentEpoch = curatorState.epochStart;
            if (pendingRemovalEpoch[sender][key.toId()][params.salt] != currentEpoch) {
                pendingRemovalEpoch[sender][key.toId()][params.salt] = currentEpoch;
                pendingRemovalCount[sender][key.toId()][params.salt] = 0;
            }
            pendingRemovalCount[sender][key.toId()][params.salt]++;
            _incrementRebalances(sender, curatorState);
        }

        return BaseHook.beforeRemoveLiquidity.selector;
    }

    function _recordAddLiquidity(address vault, PoolId poolId, bytes32 salt, Curator storage curatorState) private {
        if (
            pendingRemovalEpoch[vault][poolId][salt] == curatorState.epochStart
                && pendingRemovalCount[vault][poolId][salt] != 0
        ) {
            pendingRemovalCount[vault][poolId][salt]--;
            return;
        }

        _incrementRebalances(vault, curatorState);
    }

    function _incrementRebalances(address vault, Curator storage curatorState) private {
        curatorState.rebalancesThisEpoch++;
        if (curatorState.rebalancesThisEpoch > curatorState.mandate.maxRebalancesPerEpoch) {
            revert RebalanceLimitExceeded();
        }

        emit RebalanceRecorded(vault, curatorState.rebalancesThisEpoch);
    }

    function _validateLiquidityChange(address vault, PoolId poolId, bool advanceEpoch)
        private
        returns (address curator)
    {
        if (!registeredVault[vault]) revert VaultNotRegistered();
        curator = vaultToCurator[vault];
        if (vaultCuratorByPool[vault][poolId] != curator) revert VaultNotRegistered();
        if (advanceEpoch && curators[curator].frozen) revert CuratorFrozen();

        Curator storage curatorState = curators[curator];
        if (advanceEpoch && block.timestamp >= uint256(curatorState.epochStart) + epochLength) {
            curatorState.epochStart = uint64(block.timestamp);
            curatorState.rebalancesThisEpoch = 0;
        }
    }
}
