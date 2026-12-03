// SPDX-License-Identifier: MIT
pragma solidity ^0.8.26;

import {Script} from "forge-std/Script.sol";
import {Hooks} from "@uniswap/v4-core/src/libraries/Hooks.sol";
import {HookMiner} from "@uniswap/v4-periphery/src/utils/HookMiner.sol";
import {IPoolManager} from "@uniswap/v4-core/src/interfaces/IPoolManager.sol";
import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import {console2} from "forge-std/console2.sol";

import {CuratorBondHook} from "../src/CuratorBondHook.sol";

/// @notice Deploy CuratorBondHook via CREATE2 mining - pure script, no inheritance.
contract DeployHookScript is Script {
    function run() public {
        // Safety guard: reject Mainnet and other unsupported chains
        require(block.chainid == 31337 || block.chainid == 11155111, "Unsupported chain: use Anvil (31337) or Sepolia (11155111)");
        require(block.chainid != 1, "MAINNET PROTECTION: This script cannot run on Ethereum Mainnet");
        
        uint256 deployerPrivateKey = vm.envUint("PRIVATE_KEY");
        address poolManagerAddr = vm.envAddress("POOL_MANAGER");
        address bondTokenAddr = vm.envAddress("CURATOR_BOND_TOKEN");
        uint256 baseBond = vm.envUint("CURATOR_BASE_BOND");
        uint256 bondPerRiskUnit = vm.envUint("CURATOR_BOND_PER_RISK_UNIT");
        uint256 epochLengthValue = vm.envUint("CURATOR_EPOCH_LENGTH");

        address deployer = vm.addr(deployerPrivateKey);
        uint64 epochLength = uint64(epochLengthValue);

        console2.log("Deployer:", deployer);
        console2.log("PoolManager:", poolManagerAddr);
        console2.log("BondToken:", bondTokenAddr);

        // Validate
        require(poolManagerAddr.code.length != 0, "pool manager must have code");
        require(bondTokenAddr.code.length != 0, "bond token must have code");

        // Hook flags
        uint160 flags = uint160(Hooks.BEFORE_ADD_LIQUIDITY_FLAG | Hooks.BEFORE_REMOVE_LIQUIDITY_FLAG);
        console2.log("Flags:", vm.toString(flags));

        // Mine address using CREATE2 Deployer Proxy factory (not user address)
        address CREATE2_FACTORY = address(0x4e59b44847b379578588920cA78FbF26c0B4956C);
        
        IPoolManager poolManager = IPoolManager(poolManagerAddr);
        IERC20 bondToken = IERC20(bondTokenAddr);
        bytes memory constructorArgs = abi.encode(poolManager, bondToken, baseBond, bondPerRiskUnit, epochLength);
        
        (address hookAddress, bytes32 salt) = HookMiner.find(
            CREATE2_FACTORY,
            flags,
            type(CuratorBondHook).creationCode,
            constructorArgs
        );

        console2.log("Mined Hook Address:", hookAddress);
        console2.log("Salt:", vm.toString(salt));

        // Deploy
        vm.startBroadcast(deployerPrivateKey);
        CuratorBondHook hook = new CuratorBondHook{salt: salt}(
            poolManager,
            bondToken,
            baseBond,
            bondPerRiskUnit,
            epochLength
        );
        vm.stopBroadcast();

        require(address(hook) == hookAddress, "Hook address mismatch");
        require(address(hook).code.length > 0, "hook bytecode not deployed");

        console2.log("Hook deployed to:", address(hook));
    }
}
