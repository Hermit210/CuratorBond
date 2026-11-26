// SPDX-License-Identifier: MIT
pragma solidity ^0.8.26;

import {Hooks} from "@uniswap/v4-core/src/libraries/Hooks.sol";
import {PoolId, PoolIdLibrary} from "@uniswap/v4-core/src/types/PoolId.sol";
import {PoolKey} from "@uniswap/v4-core/src/types/PoolKey.sol";
import {Currency, CurrencyLibrary} from "@uniswap/v4-core/src/types/Currency.sol";
import {IHooks} from "@uniswap/v4-core/src/interfaces/IHooks.sol";
import {ModifyLiquidityParams} from "@uniswap/v4-core/src/interfaces/IPoolManager.sol";
import {MockERC20} from "solmate/src/test/utils/mocks/MockERC20.sol";
import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import {ReentrancyGuard} from "@openzeppelin/contracts/utils/ReentrancyGuard.sol";

import {CuratorBondHook} from "../../src/CuratorBondHook.sol";
import {Mandate} from "../../src/interfaces/ICuratorBond.sol";
import {BaseTest} from "../utils/BaseTest.sol";

contract DummyCuratorVault {
    address public immutable curator;

    constructor(address curator_) {
        curator = curator_;
    }
}

contract FeeOnTransferBondToken is MockERC20 {
    uint16 public feeBps;

    constructor() MockERC20("Fee Bond", "FBOND", 18) {}

    function setFeeBps(uint16 feeBps_) external {
        require(feeBps_ <= 10_000);
        feeBps = feeBps_;
    }

    function transferFrom(address from, address to, uint256 amount) public override returns (bool) {
        uint256 allowed = allowance[from][msg.sender];
        if (allowed != type(uint256).max) allowance[from][msg.sender] = allowed - amount;

        balanceOf[from] -= amount;
        uint256 fee = amount * feeBps / 10_000;
        uint256 received = amount - fee;
        balanceOf[to] += received;
        totalSupply -= fee;

        emit Transfer(from, to, received);
        if (fee != 0) emit Transfer(from, address(0), fee);
        return true;
    }
}

contract ReentrantBondToken is MockERC20 {
    address private reentryTarget;
    bytes private reentryCall;
    bool private reentryEnabled;
    bool private propagateFailure;

    bool public nestedCallSucceeded;
    bytes4 public nestedRevertSelector;

    constructor() MockERC20("Reentrant Bond", "RBOND", 18) {}

    function configureReentry(address target, bytes calldata callData, bool enabled, bool propagate) external {
        reentryTarget = target;
        reentryCall = callData;
        reentryEnabled = enabled;
        propagateFailure = propagate;
    }

    function transferFrom(address from, address to, uint256 amount) public override returns (bool) {
        if (reentryEnabled) {
            (bool success, bytes memory result) = reentryTarget.call(reentryCall);
            nestedCallSucceeded = success;
            if (!success && result.length >= 4) {
                bytes4 selector;
                assembly ("memory-safe") {
                    selector := mload(add(result, 32))
                }
                nestedRevertSelector = selector;
            }
            if (propagateFailure && !success) {
                assembly ("memory-safe") {
                    revert(add(result, 32), mload(result))
                }
            }
        }

        return super.transferFrom(from, to, amount);
    }
}

contract CuratorBondHookTest is BaseTest {
    using PoolIdLibrary for PoolKey;
    using CurrencyLibrary for Currency;

    CuratorBondHook hook;
    MockERC20 bondToken;
    DummyCuratorVault vault;
    PoolId poolId;

    function setUp() public {
        deployArtifactsAndLabel();

        bondToken = new MockERC20("Bond", "BOND", 18);
        bondToken.mint(address(this), 10_000 ether);
        vault = new DummyCuratorVault(address(this));
        poolId = PoolId.wrap(bytes32(uint256(1)));

        address flags =
            address(uint160(Hooks.BEFORE_ADD_LIQUIDITY_FLAG | Hooks.BEFORE_REMOVE_LIQUIDITY_FLAG) ^ (0x4444 << 144));
        bytes memory constructorArgs = abi.encode(poolManager, bondToken, 100 ether, 1 ether, uint64(7 days));
        deployCodeTo("CuratorBondHook.sol:CuratorBondHook", constructorArgs, flags);
        hook = CuratorBondHook(flags);
    }

    function validMandate() internal pure returns (Mandate memory) {
        return Mandate({maxRangeWidthTicks: 600, maxRebalancesPerEpoch: 10, feeBps: 100, maxSlashBpsPerEpoch: 1000});
    }

    function testRegisterCuratorWithRequiredBond() public {
        Mandate memory mandate = validMandate();
        uint256 required = hook.requiredBond(mandate);

        bondToken.approve(address(hook), required);
        hook.register(address(vault), poolId, mandate);

        (Mandate memory storedMandate, uint256 bond,,,,,) = hook.curators(address(this));
        assertEq(storedMandate.maxRangeWidthTicks, mandate.maxRangeWidthTicks);
        assertEq(bond, required);
        assertTrue(hook.registeredVault(address(vault)));
        assertEq(hook.vaultToCurator(address(vault)), address(this));
        assertEq(hook.vaultCuratorByPool(address(vault), poolId), address(this));
    }

    function testRejectsInvalidMandate() public {
        Mandate memory mandate = validMandate();
        mandate.maxRangeWidthTicks = 0;

        vm.expectRevert(CuratorBondHook.InvalidMandate.selector);
        hook.requiredBond(mandate);
    }

    function testRejectsInsufficientBond() public {
        Mandate memory mandate = validMandate();
        uint256 required = hook.requiredBond(mandate);

        bondToken.approve(address(hook), required);

        MockERC20 lowBondToken = new MockERC20("Low", "LOW", 18);
        lowBondToken.mint(address(this), required - 1);

        address flags =
            address(uint160(Hooks.BEFORE_ADD_LIQUIDITY_FLAG | Hooks.BEFORE_REMOVE_LIQUIDITY_FLAG) ^ (0x5555 << 144));
        bytes memory constructorArgs = abi.encode(poolManager, lowBondToken, 100 ether, 1 ether, uint64(7 days));
        deployCodeTo("CuratorBondHook.sol:CuratorBondHook", constructorArgs, flags);
        CuratorBondHook lowHook = CuratorBondHook(flags);

        lowBondToken.approve(address(lowHook), required);
        vm.expectRevert(CuratorBondHook.InsufficientBond.selector);
        lowHook.register(address(vault), poolId, mandate);
    }

    function testTopUpBond() public {
        Mandate memory mandate = validMandate();
        uint256 required = hook.requiredBond(mandate);

        bondToken.approve(address(hook), required + 10 ether);
        hook.register(address(vault), poolId, mandate);
        hook.topUpBond(10 ether);

        (, uint256 bond,,,,,) = hook.curators(address(this));
        assertEq(bond, required + 10 ether);
    }

    function testRejectsEOAVault() public {
        Mandate memory mandate = validMandate();
        bondToken.approve(address(hook), hook.requiredBond(mandate));

        vm.expectRevert(CuratorBondHook.InvalidVault.selector);
        hook.register(address(0xBEEF), poolId, mandate);
    }

    function testRejectsUnregisteredLiquidityCaller() public {
        PoolKey memory key =
            PoolKey(Currency.wrap(address(0x11)), Currency.wrap(address(0x22)), 3000, 60, IHooks(address(hook)));
        ModifyLiquidityParams memory params =
            ModifyLiquidityParams({tickLower: -300, tickUpper: 300, liquidityDelta: 1, salt: 0});

        vm.prank(address(poolManager));
        vm.expectRevert(CuratorBondHook.VaultNotRegistered.selector);
        hook.beforeAddLiquidity(address(0xBEEF), key, params, "");
    }

    function testRejectsLiquidityFromWrongPool() public {
        Mandate memory mandate = validMandate();
        bondToken.approve(address(hook), hook.requiredBond(mandate));
        hook.register(address(vault), poolId, mandate);

        PoolKey memory key =
            PoolKey(Currency.wrap(address(0x11)), Currency.wrap(address(0x22)), 3000, 60, IHooks(address(hook)));
        ModifyLiquidityParams memory params =
            ModifyLiquidityParams({tickLower: -300, tickUpper: 300, liquidityDelta: 1, salt: 0});

        vm.prank(address(poolManager));
        vm.expectRevert(CuratorBondHook.VaultNotRegistered.selector);
        hook.beforeAddLiquidity(address(vault), key, params, "");
    }

    function testRejectsMandateRangeExceeded() public {
        Mandate memory mandate = validMandate();
        PoolKey memory key =
            PoolKey(Currency.wrap(address(0x11)), Currency.wrap(address(0x22)), 3000, 60, IHooks(address(hook)));
        PoolId callbackPoolId = key.toId();

        bondToken.approve(address(hook), hook.requiredBond(mandate));
        hook.register(address(vault), callbackPoolId, mandate);

        ModifyLiquidityParams memory params =
            ModifyLiquidityParams({tickLower: -1200, tickUpper: 1200, liquidityDelta: 1, salt: 0});
        vm.prank(address(poolManager));
        vm.expectRevert(CuratorBondHook.MandateRangeExceeded.selector);
        hook.beforeAddLiquidity(address(vault), key, params, "");
    }

    function testRejectsRebalanceLimitExceeded() public {
        Mandate memory mandate = validMandate();
        mandate.maxRebalancesPerEpoch = 2;
        bondToken.approve(address(hook), hook.requiredBond(mandate));

        PoolKey memory key =
            PoolKey(Currency.wrap(address(0x11)), Currency.wrap(address(0x22)), 3000, 60, IHooks(address(hook)));
        PoolId callbackPoolId = key.toId();
        hook.register(address(vault), callbackPoolId, mandate);

        ModifyLiquidityParams memory params =
            ModifyLiquidityParams({tickLower: -300, tickUpper: 300, liquidityDelta: 1, salt: 0});

        vm.startPrank(address(poolManager));
        hook.beforeAddLiquidity(address(vault), key, params, "");
        hook.beforeAddLiquidity(address(vault), key, params, "");
        vm.expectRevert(CuratorBondHook.RebalanceLimitExceeded.selector);
        hook.beforeAddLiquidity(address(vault), key, params, "");
        vm.stopPrank();

        (,,,, uint24 count,,) = hook.curators(address(this));
        assertEq(count, 2);
    }

    function testRemoveOnlyOperationsReachRebalanceLimit() public {
        Mandate memory mandate = validMandate();
        mandate.maxRebalancesPerEpoch = 2;
        bondToken.approve(address(hook), hook.requiredBond(mandate));

        PoolKey memory key =
            PoolKey(Currency.wrap(address(0x11)), Currency.wrap(address(0x22)), 3000, 60, IHooks(address(hook)));
        hook.register(address(vault), key.toId(), mandate);
        ModifyLiquidityParams memory params =
            ModifyLiquidityParams({tickLower: -300, tickUpper: 300, liquidityDelta: -1, salt: bytes32(uint256(1))});

        vm.startPrank(address(poolManager));
        hook.beforeRemoveLiquidity(address(vault), key, params, "");
        hook.beforeRemoveLiquidity(address(vault), key, params, "");
        vm.expectRevert(CuratorBondHook.RebalanceLimitExceeded.selector);
        hook.beforeRemoveLiquidity(address(vault), key, params, "");
        vm.stopPrank();

        (,,,, uint24 count,,) = hook.curators(address(this));
        assertEq(count, 2);
    }

    function testRemoveThenAddWithMatchingSaltCountsAsOneRebalance() public {
        Mandate memory mandate = validMandate();
        mandate.maxRebalancesPerEpoch = 1;
        bondToken.approve(address(hook), hook.requiredBond(mandate));

        PoolKey memory key =
            PoolKey(Currency.wrap(address(0x11)), Currency.wrap(address(0x22)), 3000, 60, IHooks(address(hook)));
        hook.register(address(vault), key.toId(), mandate);
        bytes32 salt = bytes32(uint256(1));
        ModifyLiquidityParams memory removeParams =
            ModifyLiquidityParams({tickLower: -300, tickUpper: 300, liquidityDelta: -1, salt: salt});
        ModifyLiquidityParams memory addParams =
            ModifyLiquidityParams({tickLower: -300, tickUpper: 300, liquidityDelta: 1, salt: salt});

        vm.startPrank(address(poolManager));
        hook.beforeRemoveLiquidity(address(vault), key, removeParams, "");
        hook.beforeAddLiquidity(address(vault), key, addParams, "");
        vm.stopPrank();

        (,,,, uint24 count,,) = hook.curators(address(this));
        assertEq(count, 1);
    }

    function testRemoveAndAddWithDifferentSaltsCountSeparately() public {
        Mandate memory mandate = validMandate();
        mandate.maxRebalancesPerEpoch = 1;
        bondToken.approve(address(hook), hook.requiredBond(mandate));

        PoolKey memory key =
            PoolKey(Currency.wrap(address(0x11)), Currency.wrap(address(0x22)), 3000, 60, IHooks(address(hook)));
        hook.register(address(vault), key.toId(), mandate);
        ModifyLiquidityParams memory removeParams =
            ModifyLiquidityParams({tickLower: -300, tickUpper: 300, liquidityDelta: -1, salt: bytes32(uint256(1))});
        ModifyLiquidityParams memory addParams =
            ModifyLiquidityParams({tickLower: -300, tickUpper: 300, liquidityDelta: 1, salt: bytes32(uint256(2))});

        vm.startPrank(address(poolManager));
        hook.beforeRemoveLiquidity(address(vault), key, removeParams, "");
        vm.expectRevert(CuratorBondHook.RebalanceLimitExceeded.selector);
        hook.beforeAddLiquidity(address(vault), key, addParams, "");
        vm.stopPrank();

        (,,,, uint24 count,,) = hook.curators(address(this));
        assertEq(count, 1);
    }

    function testLiquidityChangeAtEpochExpiryResetsRebalanceLimit() public {
        Mandate memory mandate = validMandate();
        mandate.maxRebalancesPerEpoch = 1;
        bondToken.approve(address(hook), hook.requiredBond(mandate));

        PoolKey memory key =
            PoolKey(Currency.wrap(address(0x11)), Currency.wrap(address(0x22)), 3000, 60, IHooks(address(hook)));
        hook.register(address(vault), key.toId(), mandate);
        ModifyLiquidityParams memory params =
            ModifyLiquidityParams({tickLower: -300, tickUpper: 300, liquidityDelta: 1, salt: bytes32(uint256(1))});

        (,,,,, uint64 start,) = hook.curators(address(this));
        vm.startPrank(address(poolManager));
        hook.beforeAddLiquidity(address(vault), key, params, "");
        vm.warp(uint256(start) + hook.epochLength());
        hook.beforeAddLiquidity(address(vault), key, params, "");
        vm.expectRevert(CuratorBondHook.RebalanceLimitExceeded.selector);
        hook.beforeAddLiquidity(address(vault), key, params, "");
        vm.stopPrank();

        (,,,, uint24 count, uint64 newStart,) = hook.curators(address(this));
        assertEq(count, 1);
        assertEq(newStart, uint64(block.timestamp));
    }

    function testExpiredRemovalDefersEpochStartUntilLiquidityIsAdded() public {
        Mandate memory mandate = validMandate();
        mandate.maxRebalancesPerEpoch = 1;
        bondToken.approve(address(hook), hook.requiredBond(mandate));

        PoolKey memory key =
            PoolKey(Currency.wrap(address(0x11)), Currency.wrap(address(0x22)), 3000, 60, IHooks(address(hook)));
        hook.register(address(vault), key.toId(), mandate);
        bytes32 salt = bytes32(uint256(1));
        ModifyLiquidityParams memory removeParams =
            ModifyLiquidityParams({tickLower: -300, tickUpper: 300, liquidityDelta: -1, salt: salt});
        ModifyLiquidityParams memory addParams =
            ModifyLiquidityParams({tickLower: -300, tickUpper: 300, liquidityDelta: 1, salt: salt});

        (,,,,, uint64 start,) = hook.curators(address(this));
        vm.warp(uint256(start) + hook.epochLength());
        vm.prank(address(poolManager));
        hook.beforeRemoveLiquidity(address(vault), key, removeParams, "");

        (,,,, uint24 countAfterRemoval, uint64 epochAfterRemoval,) = hook.curators(address(this));
        assertEq(epochAfterRemoval, start);
        assertEq(countAfterRemoval, 0);

        vm.prank(address(poolManager));
        hook.beforeAddLiquidity(address(vault), key, addParams, "");

        (,,,, uint24 countAfterAdd, uint64 epochAfterAdd,) = hook.curators(address(this));
        assertEq(epochAfterAdd, uint64(block.timestamp));
        assertEq(countAfterAdd, 1);
    }

    function testRejectsFeeOnTransferRegistrationAndRollsBack() public {
        FeeOnTransferBondToken feeToken = new FeeOnTransferBondToken();
        feeToken.setFeeBps(100);
        feeToken.mint(address(this), 10_000 ether);
        CuratorBondHook feeHook = _deployHook(IERC20(address(feeToken)), 0x7777, 100 ether, 1 ether);
        Mandate memory mandate = validMandate();
        uint256 required = feeHook.requiredBond(mandate);
        feeToken.approve(address(feeHook), required);

        uint256 userBalanceBefore = feeToken.balanceOf(address(this));
        uint256 hookBalanceBefore = feeToken.balanceOf(address(feeHook));
        vm.expectRevert(CuratorBondHook.InsufficientBondReceived.selector);
        feeHook.register(address(vault), poolId, mandate);

        assertEq(feeToken.balanceOf(address(this)), userBalanceBefore);
        assertEq(feeToken.balanceOf(address(feeHook)), hookBalanceBefore);
        assertEq(feeToken.allowance(address(this), address(feeHook)), required);
        assertFalse(feeHook.registeredCurator(address(this)));
        (, uint256 bond,,,,,) = feeHook.curators(address(this));
        assertEq(bond, 0);
    }

    function testRejectsFeeOnTransferTopUpAndRollsBack() public {
        FeeOnTransferBondToken feeToken = new FeeOnTransferBondToken();
        feeToken.mint(address(this), 10_000 ether);
        CuratorBondHook feeHook = _deployHook(IERC20(address(feeToken)), 0x8888, 100 ether, 1 ether);
        Mandate memory mandate = validMandate();
        uint256 required = feeHook.requiredBond(mandate);
        feeToken.approve(address(feeHook), required);
        feeHook.register(address(vault), poolId, mandate);

        feeToken.setFeeBps(100);
        uint256 topUp = 100 ether;
        feeToken.approve(address(feeHook), topUp);
        uint256 userBalanceBefore = feeToken.balanceOf(address(this));
        uint256 hookBalanceBefore = feeToken.balanceOf(address(feeHook));

        vm.expectRevert(CuratorBondHook.InsufficientBondReceived.selector);
        feeHook.topUpBond(topUp);

        assertEq(feeToken.balanceOf(address(this)), userBalanceBefore);
        assertEq(feeToken.balanceOf(address(feeHook)), hookBalanceBefore);
        assertEq(feeToken.allowance(address(this), address(feeHook)), topUp);
        (, uint256 bond,,,,,) = feeHook.curators(address(this));
        assertEq(bond, required);
    }

    function testRegisterReentrancyCaughtSucceeds() public {
        ReentrantBondToken token = new ReentrantBondToken();
        token.mint(address(this), 10_000 ether);
        CuratorBondHook reentrantHook = _deployHook(IERC20(address(token)), 0x9999, 100 ether, 1 ether);
        Mandate memory mandate = validMandate();
        uint256 required = reentrantHook.requiredBond(mandate);
        token.approve(address(reentrantHook), required);
        token.configureReentry(
            address(reentrantHook),
            abi.encodeWithSelector(CuratorBondHook.register.selector, address(vault), poolId, mandate),
            true,
            false
        );

        reentrantHook.register(address(vault), poolId, mandate);

        assertFalse(token.nestedCallSucceeded());
        assertEq(bytes32(token.nestedRevertSelector()), bytes32(ReentrancyGuard.ReentrancyGuardReentrantCall.selector));
        assertTrue(reentrantHook.registeredCurator(address(this)));
        assertEq(token.balanceOf(address(this)), 10_000 ether - required);
        assertEq(token.balanceOf(address(reentrantHook)), required);
        (, uint256 bond,,,,,) = reentrantHook.curators(address(this));
        assertEq(bond, required);
    }

    function testRegisterReentrancyPropagatedRevertsAndRollsBack() public {
        ReentrantBondToken token = new ReentrantBondToken();
        token.mint(address(this), 10_000 ether);
        CuratorBondHook reentrantHook = _deployHook(IERC20(address(token)), 0xAAAA, 100 ether, 1 ether);
        Mandate memory mandate = validMandate();
        uint256 required = reentrantHook.requiredBond(mandate);
        token.approve(address(reentrantHook), required);
        token.configureReentry(
            address(reentrantHook),
            abi.encodeWithSelector(CuratorBondHook.register.selector, address(vault), poolId, mandate),
            true,
            true
        );

        vm.expectRevert(ReentrancyGuard.ReentrancyGuardReentrantCall.selector);
        reentrantHook.register(address(vault), poolId, mandate);

        assertFalse(reentrantHook.registeredCurator(address(this)));
        assertFalse(reentrantHook.registeredVault(address(vault)));
        assertEq(token.balanceOf(address(this)), 10_000 ether);
        assertEq(token.balanceOf(address(reentrantHook)), 0);
        assertEq(token.allowance(address(this), address(reentrantHook)), required);
        (, uint256 bond,,,,,) = reentrantHook.curators(address(this));
        assertEq(bond, 0);
    }

    function testTopUpReentrancyCaughtSucceeds() public {
        ReentrantBondToken token = new ReentrantBondToken();
        token.mint(address(this), 10_000 ether);
        CuratorBondHook reentrantHook = _deployHook(IERC20(address(token)), 0xBBBB, 100 ether, 1 ether);
        Mandate memory mandate = validMandate();
        uint256 required = reentrantHook.requiredBond(mandate);
        uint256 topUp = 10 ether;
        token.approve(address(reentrantHook), required + topUp);
        reentrantHook.register(address(vault), poolId, mandate);
        token.configureReentry(
            address(reentrantHook), abi.encodeWithSelector(CuratorBondHook.topUpBond.selector, topUp), true, false
        );

        reentrantHook.topUpBond(topUp);

        assertFalse(token.nestedCallSucceeded());
        assertEq(bytes32(token.nestedRevertSelector()), bytes32(ReentrancyGuard.ReentrancyGuardReentrantCall.selector));
        assertEq(token.balanceOf(address(this)), 10_000 ether - required - topUp);
        assertEq(token.balanceOf(address(reentrantHook)), required + topUp);
        (, uint256 bond,,,,,) = reentrantHook.curators(address(this));
        assertEq(bond, required + topUp);
    }

    function testTopUpReentrancyPropagatedRevertsAndRollsBack() public {
        ReentrantBondToken token = new ReentrantBondToken();
        token.mint(address(this), 10_000 ether);
        CuratorBondHook reentrantHook = _deployHook(IERC20(address(token)), 0xCCCC, 100 ether, 1 ether);
        Mandate memory mandate = validMandate();
        uint256 required = reentrantHook.requiredBond(mandate);
        uint256 topUp = 10 ether;
        token.approve(address(reentrantHook), required + topUp);
        reentrantHook.register(address(vault), poolId, mandate);
        token.configureReentry(
            address(reentrantHook), abi.encodeWithSelector(CuratorBondHook.topUpBond.selector, topUp), true, true
        );

        vm.expectRevert(ReentrancyGuard.ReentrancyGuardReentrantCall.selector);
        reentrantHook.topUpBond(topUp);

        assertEq(token.balanceOf(address(this)), 10_000 ether - required);
        assertEq(token.balanceOf(address(reentrantHook)), required);
        assertEq(token.allowance(address(this), address(reentrantHook)), topUp);
        (, uint256 bond,,,,,) = reentrantHook.curators(address(this));
        assertEq(bond, required);
    }

    function testRejectsZeroBondConfiguration() public {
        address flags =
            address(uint160(Hooks.BEFORE_ADD_LIQUIDITY_FLAG | Hooks.BEFORE_REMOVE_LIQUIDITY_FLAG) ^ (0x6666 << 144));
        bytes memory constructorArgs = abi.encode(poolManager, bondToken, 0, 0, uint64(7 days));

        vm.expectRevert(CuratorBondHook.InvalidConfiguration.selector);
        deployCodeTo("CuratorBondHook.sol:CuratorBondHook", constructorArgs, flags);
    }

    function testAcceptsEitherNonzeroBondComponent() public {
        Mandate memory mandate = validMandate();
        address flags =
            address(uint160(Hooks.BEFORE_ADD_LIQUIDITY_FLAG | Hooks.BEFORE_REMOVE_LIQUIDITY_FLAG) ^ (0xDDDD << 144));

        bytes memory zeroBaseArgs = abi.encode(poolManager, bondToken, 0, 1 ether, uint64(7 days));
        deployCodeTo("CuratorBondHook.sol:CuratorBondHook", zeroBaseArgs, flags);
        CuratorBondHook zeroBaseHook = CuratorBondHook(flags);
        assertGt(zeroBaseHook.requiredBond(mandate), 0);

        flags = address(uint160(Hooks.BEFORE_ADD_LIQUIDITY_FLAG | Hooks.BEFORE_REMOVE_LIQUIDITY_FLAG) ^ (0xEEEE << 144));
        bytes memory zeroRateArgs = abi.encode(poolManager, bondToken, 100 ether, 0, uint64(7 days));
        deployCodeTo("CuratorBondHook.sol:CuratorBondHook", zeroRateArgs, flags);
        CuratorBondHook zeroRateHook = CuratorBondHook(flags);
        assertEq(zeroRateHook.requiredBond(mandate), 100 ether);
    }

    function testRejectsTopUpForUnregisteredCurator() public {
        vm.expectRevert(CuratorBondHook.InvalidVault.selector);
        hook.topUpBond(1 ether);
    }

    function testRejectsZeroEpochLength() public {
        address flags =
            address(uint160(Hooks.BEFORE_ADD_LIQUIDITY_FLAG | Hooks.BEFORE_REMOVE_LIQUIDITY_FLAG) ^ (0x6666 << 144));
        bytes memory constructorArgs = abi.encode(poolManager, bondToken, 100 ether, 1 ether, uint64(0));

        vm.expectRevert(CuratorBondHook.InvalidConfiguration.selector);
        deployCodeTo("CuratorBondHook.sol:CuratorBondHook", constructorArgs, flags);
    }

    function testRecordEpochAlphaUpdatesCumAlphaAndHwm() public {
        Mandate memory mandate = validMandate(); // feeBps = 100 (1%)
        bondToken.approve(address(hook), hook.requiredBond(mandate));
        hook.register(address(vault), poolId, mandate);

        (,,,,, uint64 epochStart,) = hook.curators(address(this));
        vm.warp(uint256(epochStart) + hook.epochLength());

        vm.prank(address(vault));
        (uint256 feeUsdWad, int256 newCumAlpha, int256 newHwm, uint256 slashAmount, uint256 slashUsdWad) =
            hook.recordEpochAlpha(poolId, epochStart, 1_000e18, 1e18, 18);

        assertEq(feeUsdWad, 10e18);
        assertEq(newCumAlpha, 1_000e18);
        assertEq(newHwm, 1_000e18);
        assertEq(slashAmount, 0);
        assertEq(slashUsdWad, 0);

        (,, int256 storedCumAlpha, int256 storedHwm,,,) = hook.curators(address(this));
        assertEq(storedCumAlpha, 1_000e18);
        assertEq(storedHwm, 1_000e18);
        assertTrue(hook.epochAlphaRecorded(address(vault), poolId, epochStart));
    }

    function testRecordEpochAlphaRejectsUnauthorizedCallers() public {
        Mandate memory mandate = validMandate();
        bondToken.approve(address(hook), hook.requiredBond(mandate));
        hook.register(address(vault), poolId, mandate);

        (,,,,, uint64 epochStart,) = hook.curators(address(this));
        vm.warp(uint256(epochStart) + hook.epochLength());

        // Curator itself cannot call recordEpochAlpha; only registered vault
        vm.expectRevert(CuratorBondHook.VaultNotRegistered.selector);
        hook.recordEpochAlpha(poolId, epochStart, 500e18, 1e18, 18);

        // Arbitrary external caller cannot trigger a slash and receive bond tokens
        vm.prank(address(0xBEEF));
        vm.expectRevert(CuratorBondHook.VaultNotRegistered.selector);
        hook.recordEpochAlpha(poolId, epochStart, -500e18, 1e18, 18);

        // Registered vault for wrong poolId reverts
        PoolId wrongPoolId = PoolId.wrap(bytes32(uint256(999)));
        vm.prank(address(vault));
        vm.expectRevert(CuratorBondHook.VaultNotRegistered.selector);
        hook.recordEpochAlpha(wrongPoolId, epochStart, 500e18, 1e18, 18);
    }

    function testRecordEpochAlphaRejectsBeforeExpiryAndWrongEpochStart() public {
        Mandate memory mandate = validMandate();
        bondToken.approve(address(hook), hook.requiredBond(mandate));
        hook.register(address(vault), poolId, mandate);

        (,,,,, uint64 epochStart,) = hook.curators(address(this));

        vm.prank(address(vault));
        vm.expectRevert(CuratorBondHook.EpochNotExpired.selector);
        hook.recordEpochAlpha(poolId, epochStart, 500e18, 1e18, 18);

        vm.warp(uint256(epochStart) + hook.epochLength());
        vm.prank(address(vault));
        vm.expectRevert(CuratorBondHook.EpochStateMismatch.selector);
        hook.recordEpochAlpha(poolId, epochStart + 1, 500e18, 1e18, 18);
    }

    function testRecordEpochAlphaRejectsRepeatedSettlement() public {
        Mandate memory mandate = validMandate();
        bondToken.approve(address(hook), hook.requiredBond(mandate));
        hook.register(address(vault), poolId, mandate);

        (,,,,, uint64 epochStart,) = hook.curators(address(this));
        vm.warp(uint256(epochStart) + hook.epochLength());

        vm.prank(address(vault));
        hook.recordEpochAlpha(poolId, epochStart, 500e18, 1e18, 18);

        vm.prank(address(vault));
        vm.expectRevert(CuratorBondHook.EpochAlreadySettled.selector);
        hook.recordEpochAlpha(poolId, epochStart, 500e18, 1e18, 18);
    }

    function testRecordEpochAlphaTracksLossesRecoveryAndHwmAcrossEpochs() public {
        Mandate memory mandate = validMandate(); // feeBps = 100 (1%)
        bondToken.approve(address(hook), hook.requiredBond(mandate));

        PoolKey memory key =
            PoolKey(Currency.wrap(address(0x11)), Currency.wrap(address(0x22)), 3000, 60, IHooks(address(hook)));
        PoolId keyPoolId = key.toId();
        hook.register(address(vault), keyPoolId, mandate);

        ModifyLiquidityParams memory addParams =
            ModifyLiquidityParams({tickLower: -300, tickUpper: 300, liquidityDelta: 1, salt: 0});

        uint64 prevEpoch;
        // Epoch 1: +1000 alpha -> fee = 10, cumAlpha = 1000, hwm = 1000
        {
            (,,,,, uint64 epoch1,) = hook.curators(address(this));
            prevEpoch = epoch1;
            vm.warp(uint256(epoch1) + hook.epochLength());
            vm.prank(address(vault));
            (uint256 fee1, int256 cum1, int256 hwm1,,) = hook.recordEpochAlpha(keyPoolId, epoch1, 1_000e18, 1e18, 18);
            assertEq(fee1, 10e18);
            assertEq(cum1, 1_000e18);
            assertEq(hwm1, 1_000e18);
        }

        // Advance to Epoch 2 via addLiquidity
        {
            vm.prank(address(poolManager));
            hook.beforeAddLiquidity(address(vault), key, addParams, "");
            (,,,,, uint64 epoch2,) = hook.curators(address(this));
            assertGt(epoch2, prevEpoch);

            // Epoch 2: -600 alpha -> fee = 0, cumAlpha = 400, hwm stays 1000
            vm.warp(uint256(epoch2) + hook.epochLength());
            vm.prank(address(vault));
            (uint256 fee2, int256 cum2, int256 hwm2, uint256 slash2, uint256 slashUsd2) =
                hook.recordEpochAlpha(keyPoolId, epoch2, -600e18, 1e18, 18);
            assertEq(fee2, 0);
            assertEq(cum2, 400e18);
            assertEq(hwm2, 1_000e18);
            assertEq(slash2, 600e18);
            assertEq(slashUsd2, 600e18);

            // Top up slashed bond so curator is unfrozen for Epoch 3 liquidity operations
            bondToken.approve(address(hook), slash2);
            hook.topUpBond(slash2);
        }

        // Advance to Epoch 3
        {
            vm.prank(address(poolManager));
            hook.beforeAddLiquidity(address(vault), key, addParams, "");
            (,,,,, uint64 epoch3,) = hook.curators(address(this));

            // Epoch 3: +400 alpha -> partial recovery to 800 (below HWM 1000) -> fee = 0
            vm.warp(uint256(epoch3) + hook.epochLength());
            vm.prank(address(vault));
            (uint256 fee3, int256 cum3, int256 hwm3,,) = hook.recordEpochAlpha(keyPoolId, epoch3, 400e18, 1e18, 18);
            assertEq(fee3, 0);
            assertEq(cum3, 800e18);
            assertEq(hwm3, 1_000e18);
        }

        // Advance to Epoch 4
        {
            vm.prank(address(poolManager));
            hook.beforeAddLiquidity(address(vault), key, addParams, "");
            (,,,,, uint64 epoch4,) = hook.curators(address(this));

            // Epoch 4: +500 alpha -> cumAlpha = 1300 (300 above prior HWM 1000) -> fee = 1% of 300 = 3
            vm.warp(uint256(epoch4) + hook.epochLength());
            vm.prank(address(vault));
            (uint256 fee4, int256 cum4, int256 hwm4,,) = hook.recordEpochAlpha(keyPoolId, epoch4, 500e18, 1e18, 18);
            assertEq(fee4, 3e18);
            assertEq(cum4, 1_300e18);
            assertEq(hwm4, 1_300e18);
        }
    }

    function testRecordEpochAlphaZeroFeeBpsAndZeroAlpha() public {
        Mandate memory mandate = validMandate();
        mandate.feeBps = 0;
        bondToken.approve(address(hook), hook.requiredBond(mandate));
        hook.register(address(vault), poolId, mandate);

        (,,,,, uint64 epochStart,) = hook.curators(address(this));
        vm.warp(uint256(epochStart) + hook.epochLength());

        vm.prank(address(vault));
        (uint256 feeUsdWad, int256 newCumAlpha, int256 newHwm, uint256 slashAmount, uint256 slashUsdWad) =
            hook.recordEpochAlpha(poolId, epochStart, 0, 1e18, 18);
        assertEq(feeUsdWad, 0);
        assertEq(newCumAlpha, 0);
        assertEq(newHwm, 0);
        assertEq(slashAmount, 0);
        assertEq(slashUsdWad, 0);
    }

    function testRecordEpochAlphaSlashesCapsFreezesAndUnfreezesOnTopUp() public {
        Mandate memory mandate = validMandate(); // required = 6100 ether, maxSlashBpsPerEpoch = 1000 (10%)
        uint256 required = hook.requiredBond(mandate);
        bondToken.approve(address(hook), required);

        PoolKey memory key =
            PoolKey(Currency.wrap(address(0x11)), Currency.wrap(address(0x22)), 3000, 60, IHooks(address(hook)));
        PoolId keyPoolId = key.toId();
        hook.register(address(vault), keyPoolId, mandate);

        (,,,,, uint64 epochStart,) = hook.curators(address(this));
        vm.warp(uint256(epochStart) + hook.epochLength());

        uint256 hookBalBefore = bondToken.balanceOf(address(hook));
        uint256 vaultBalBefore = bondToken.balanceOf(address(vault));

        // Shortfall = 10,000 USD @ $2/BOND = 5,000 BOND; capped at 10% of 6,100 = 610 BOND ($1,220)
        vm.prank(address(vault));
        (,,, uint256 slashAmount, uint256 slashUsdWad) =
            hook.recordEpochAlpha(keyPoolId, epochStart, -10_000e18, 2e18, 18);

        uint256 expectedSlash = 610 ether;
        assertEq(slashAmount, expectedSlash);
        assertEq(slashUsdWad, 1_220e18);
        assertEq(hookBalBefore - bondToken.balanceOf(address(hook)), expectedSlash);
        assertEq(bondToken.balanceOf(address(vault)) - vaultBalBefore, expectedSlash);

        (, uint256 remainingBond,,,,, bool frozen) = hook.curators(address(this));
        assertEq(remainingBond, required - expectedSlash);
        assertTrue(frozen);

        // Frozen curator cannot modify liquidity
        ModifyLiquidityParams memory addParams =
            ModifyLiquidityParams({tickLower: -300, tickUpper: 300, liquidityDelta: 1, salt: 0});
        vm.prank(address(poolManager));
        vm.expectRevert(CuratorBondHook.CuratorFrozen.selector);
        hook.beforeAddLiquidity(address(vault), key, addParams, "");

        // Partial top-up leaves curator frozen
        bondToken.approve(address(hook), expectedSlash);
        hook.topUpBond(expectedSlash - 1);
        (,,,,,, bool stillFrozen) = hook.curators(address(this));
        assertTrue(stillFrozen);

        // Restoring full required bond unfreezes curator
        hook.topUpBond(1);
        (, uint256 restoredBond,,,,, bool unfrozen) = hook.curators(address(this));
        assertEq(restoredBond, required);
        assertFalse(unfrozen);
    }

    function _deployHook(IERC20 token, uint16 namespace, uint256 baseBond, uint256 bondPerRiskUnit)
        internal
        returns (CuratorBondHook deployedHook)
    {
        address flags = address(
            uint160(Hooks.BEFORE_ADD_LIQUIDITY_FLAG | Hooks.BEFORE_REMOVE_LIQUIDITY_FLAG) ^ (uint160(namespace) << 144)
        );
        bytes memory constructorArgs = abi.encode(poolManager, token, baseBond, bondPerRiskUnit, uint64(7 days));
        deployCodeTo("CuratorBondHook.sol:CuratorBondHook", constructorArgs, flags);
        deployedHook = CuratorBondHook(flags);
    }
}
