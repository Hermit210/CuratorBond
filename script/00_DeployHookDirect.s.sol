// SPDX-License-Identifier: MIT
pragma solidity ^0.8.26;

import {Script} from "forge-std/Script.sol";
import {Hooks} from "@uniswap/v4-core/src/libraries/Hooks.sol";
import {HookMiner} from "@uniswap/v4-periphery/src/utils/HookMiner.sol";
import {IPoolManager} from "@uniswap/v4-core/src/interfaces/IPoolManager.sol";
import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import {console2} from "forge-std/console2.sol";

import {CuratorBondHook} from "../src/CuratorBondHook.sol";

/// @notice Mines and deploys CuratorBondHook via CREATE2.
contract DeployHookDirectScript is Script {
    function run() public {
        uint256 deployerPrivateKey = vm.envUint("PRIVATE_KEY");
        address deployer = vm.addr(deployerPrivateKey);

        // Read all configuration from env
        address poolManagerAddr = vm.envAddress("POOL_MANAGER");
        address bondTokenAddr = vm.envAddress("CURATOR_BOND_TOKEN");
        uint256 baseBond = vm.envUint("CURATOR_BASE_BOND");
        uint256 bondPerRiskUnit = vm.envUint("CURATOR_BOND_PER_RISK_UNIT");
        uint256 epochLengthValue = vm.envUint("CURATOR_EPOCH_LENGTH");

        console2.log("Configuration:");
        console2.log("  Deployer:", deployer);
        console2.log("  PoolManager:", poolManagerAddr);
        console2.log("  BondToken:", bondTokenAddr);
        console2.log("  BaseBond:", baseBond);
        console2.log("  BondPerRiskUnit:", bondPerRiskUnit);
        console2.log("  EpochLength (seconds):", epochLengthValue);

        // Validate that all addresses have bytecode (deployed)
        require(poolManagerAddr.code.length != 0, "pool manager must have code");
        require(bondTokenAddr.code.length != 0, "bond token must have code");
        require(baseBond != 0, "base bond must be nonzero");
        require(bondPerRiskUnit != 0, "bond per risk unit must be nonzero");
        require(epochLengthValue != 0 && epochLengthValue <= type(uint64).max, "invalid epoch length");

        uint64 epochLength = uint64(epochLengthValue);

        // Hook requires beforeAddLiquidity and beforeRemoveLiquidity permissions
        uint160 flags = uint160(Hooks.BEFORE_ADD_LIQUIDITY_FLAG | Hooks.BEFORE_REMOVE_LIQUIDITY_FLAG);

        console2.log("\nMining hook address...");
        console2.log("  Required flags (hex):", vm.toString(flags));

        // Mine the CREATE2 address using the script contract as deployer
        IPoolManager poolManager = IPoolManager(poolManagerAddr);
        IERC20 bondToken = IERC20(bondTokenAddr);
        bytes memory constructorArgs = abi.encode(poolManager, bondToken, baseBond, bondPerRiskUnit, epochLength);
        
        (address hookAddress, bytes32 salt) = HookMiner.find(
            deployer,  // The tx sender address is the deployer
            flags,
            type(CuratorBondHook).creationCode,
            constructorArgs
        );

        // Verify mined address has correct flags
        require((uint160(hookAddress) & Hooks.ALL_HOOK_MASK) == flags, "mined hook flags mismatch");

        console2.log("\nMined address:");
        console2.log("  Hook Address:", hookAddress);
        console2.log("  Salt (hex):", vm.toString(salt));

        // Deploy the hook
        console2.log("\nDeploying hook...");
        vm.startBroadcast(deployerPrivateKey);
        CuratorBondHook hook = new CuratorBondHook{salt: salt}(
            poolManager,
            bondToken,
            baseBond,
            bondPerRiskUnit,
            epochLength
        );
        vm.stopBroadcast();

        // Verify deployed address matches mined address
        require(address(hook) == hookAddress, "Hook Address Mismatch");

        console2.log("\nHook deployed successfully!");
        console2.log("  Deployed Address:", address(hook));
        console2.log("  Expected Address:", hookAddress);
        console2.log("  Match:", address(hook) == hookAddress);

        // Final verification: check bytecode is deployed
        require(address(hook).code.length > 0, "hook bytecode not deployed");
        console2.log("  Bytecode deployed:", address(hook).code.length, "bytes");
    }
}
