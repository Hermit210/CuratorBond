// SPDX-License-Identifier: MIT
pragma solidity ^0.8.26;

import {Hooks} from "@uniswap/v4-core/src/libraries/Hooks.sol";
import {HookMiner} from "@uniswap/v4-periphery/src/utils/HookMiner.sol";
import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import {console2} from "forge-std/console2.sol";

import {BaseScript} from "./base/BaseScript.sol";

import {CuratorBondHook} from "../src/CuratorBondHook.sol";

/// @notice Mines the permissioned address and deploys the CuratorBondHook.
contract DeployHookScript is BaseScript {
    function run() public {
        address bondTokenAddress = vm.envAddress("CURATOR_BOND_TOKEN");
        uint256 baseBond = vm.envUint("CURATOR_BASE_BOND");
        uint256 bondPerRiskUnit = vm.envUint("CURATOR_BOND_PER_RISK_UNIT");
        uint256 epochLengthValue = vm.envUint("CURATOR_EPOCH_LENGTH");

        require(bondTokenAddress.code.length != 0, "bond token must have code");
        require(baseBond != 0 || bondPerRiskUnit != 0, "bond configuration must be nonzero");
        require(epochLengthValue != 0 && epochLengthValue <= type(uint64).max, "invalid epoch length");
        uint64 epochLength = uint64(epochLengthValue);

        uint160 flags = uint160(Hooks.BEFORE_ADD_LIQUIDITY_FLAG | Hooks.BEFORE_REMOVE_LIQUIDITY_FLAG);
        IERC20 bondToken = IERC20(bondTokenAddress);
        bytes memory constructorArgs = abi.encode(poolManager, bondToken, baseBond, bondPerRiskUnit, epochLength);
        (address hookAddress, bytes32 salt) =
            HookMiner.find(CREATE2_FACTORY, flags, type(CuratorBondHook).creationCode, constructorArgs);
        require((uint160(hookAddress) & Hooks.ALL_HOOK_MASK) == flags, "mined hook flags mismatch");

        vm.startBroadcast();
        CuratorBondHook hook =
            new CuratorBondHook{salt: salt}(poolManager, bondToken, baseBond, bondPerRiskUnit, epochLength);
        vm.stopBroadcast();

        require(address(hook) == hookAddress, "DeployHookScript: Hook Address Mismatch");
        console2.log("CuratorBondHook", address(hook));
    }
}
