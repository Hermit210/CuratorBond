// SPDX-License-Identifier: MIT
pragma solidity ^0.8.26;

import {Script} from "forge-std/Script.sol";
import {IPoolManager} from "@uniswap/v4-core/src/interfaces/IPoolManager.sol";
import {IHooks} from "@uniswap/v4-core/src/interfaces/IHooks.sol";
import {PoolKey} from "@uniswap/v4-core/src/types/PoolKey.sol";
import {PoolId, PoolIdLibrary} from "@uniswap/v4-core/src/types/PoolId.sol";
import {Currency} from "@uniswap/v4-core/src/types/Currency.sol";
import {Constants} from "@uniswap/v4-core/test/utils/Constants.sol";
import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import {console2} from "forge-std/console2.sol";

import {CuratorVault} from "../src/CuratorVault.sol";
import {SettlementOracle} from "../src/oracle/SettlementOracle.sol";

/// @notice Initialize the pool with the hook and deploy vault.
contract InitPoolAndVaultScript is Script {
    using PoolIdLibrary for PoolKey;

    function run() public {
        // Safety guard: reject Mainnet and other unsupported chains
        require(block.chainid == 31337 || block.chainid == 11155111, "Unsupported chain: use Anvil (31337) or Sepolia (11155111)");
        require(block.chainid != 1, "MAINNET PROTECTION: This script cannot run on Ethereum Mainnet");
        
        uint256 deployerPrivateKey = vm.envUint("PRIVATE_KEY");
        address deployer = vm.addr(deployerPrivateKey);
        
        address poolManagerAddr = vm.envAddress("POOL_MANAGER");
        address token0Addr = vm.envAddress("TOKEN0");
        address token1Addr = vm.envAddress("TOKEN1");
        address hookAddr = vm.envAddress("CURATOR_BOND_HOOK");
        address oracleAddr = vm.envAddress("SETTLEMENT_ORACLE");

        console2.log("Deployer:", deployer);
        console2.log("PoolManager:", poolManagerAddr);
        console2.log("Token0:", token0Addr);
        console2.log("Token1:", token1Addr);
        console2.log("Hook:", hookAddr);
        console2.log("Oracle:", oracleAddr);

        IPoolManager poolManager = IPoolManager(poolManagerAddr);
        IERC20 token0 = IERC20(token0Addr);
        IERC20 token1 = IERC20(token1Addr);
        IHooks hook = IHooks(hookAddr);

        // Create pool key
        PoolKey memory poolKey = PoolKey(
            Currency.wrap(token0Addr),
            Currency.wrap(token1Addr),
            3000,  // fee (0.3%)
            60,    // tickSpacing
            hook
        );

        console2.log("\nInitializing pool...");
        console2.log("  Fee:", uint256(3000));
        console2.log("  TickSpacing:", uint256(60));

        vm.startBroadcast(deployerPrivateKey);

        // Initialize pool
        poolManager.initialize(poolKey, Constants.SQRT_PRICE_1_1);
        
        // Deploy vault
        CuratorVault vault = new CuratorVault(
            poolManager,
            deployer,  // curator
            deployer,  // depositor
            SettlementOracle(oracleAddr)
        );

        // Approve tokens for vault
        token0.approve(address(vault), type(uint256).max);
        token1.approve(address(vault), type(uint256).max);

        vm.stopBroadcast();

        // Compute PoolId
        PoolId poolId = poolKey.toId();

        console2.log("\nPool initialized and vault deployed!");
        console2.log("  PoolId:", vm.toString(PoolId.unwrap(poolId)));
        console2.log("  Vault:", address(vault));
    }
}
