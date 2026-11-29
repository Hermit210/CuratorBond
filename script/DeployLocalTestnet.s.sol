// SPDX-License-Identifier: MIT
pragma solidity ^0.8.26;

import {Hooks} from "@uniswap/v4-core/src/libraries/Hooks.sol";
import {IPoolManager} from "@uniswap/v4-core/src/interfaces/IPoolManager.sol";
import {IHooks} from "@uniswap/v4-core/src/interfaces/IHooks.sol";
import {PoolKey} from "@uniswap/v4-core/src/types/PoolKey.sol";
import {PoolId, PoolIdLibrary} from "@uniswap/v4-core/src/types/PoolId.sol";
import {Currency} from "@uniswap/v4-core/src/types/Currency.sol";
import {Constants} from "@uniswap/v4-core/test/utils/Constants.sol";
import {MockERC20} from "solmate/src/test/utils/mocks/MockERC20.sol";
import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import {Script} from "forge-std/Script.sol";
import {console2} from "forge-std/console2.sol";

import {CuratorBondHook} from "../src/CuratorBondHook.sol";
import {CuratorVault} from "../src/CuratorVault.sol";
import {SettlementOracle} from "../src/oracle/SettlementOracle.sol";
import {MockAggregatorV3} from "../test/mocks/MockAggregatorV3.sol";
import {Deployers} from "../test/utils/Deployers.sol";

/// Simplified local deployment using test base classes
contract DeployLocalTestnetScript is Script, Deployers {
    using PoolIdLibrary for PoolKey;

    function _etch(address target, bytes memory bytecode) internal override {
        vm.etch(target, bytecode);
    }

    function run() public {
        uint256 deployerPrivateKey = vm.envUint("PRIVATE_KEY");
        address deployerAddress = vm.addr(deployerPrivateKey);
        
        vm.startBroadcast(deployerPrivateKey);

        // Deploy infrastructure (real Uniswap v4 PoolManager, Permit2, etc.)
        deployArtifacts();
        
        // Deploy tokens directly (avoid address(this) issue)
        MockERC20 token0 = new MockERC20("Token0", "TK0", 18);
        MockERC20 token1 = new MockERC20("Token1", "TK1", 18);
        
        // Sort tokens
        if (uint160(address(token0)) > uint160(address(token1))) {
            (token0, token1) = (token1, token0);
        }
        
        // Mint tokens to deployer
        token0.mint(deployerAddress, 10_000_000 ether);
        token1.mint(deployerAddress, 10_000_000 ether);
        
        console2.log("Token0:", address(token0));
        console2.log("Token1:", address(token1));

        // Deploy bond token
        MockERC20 bondToken = new MockERC20("Curator Bond", "CBOND", 18);
        bondToken.mint(deployerAddress, 20_000 ether);
        console2.log("BondToken:", address(bondToken));

        // Deploy price feeds
        MockAggregatorV3 feed0 = new MockAggregatorV3(8);
        MockAggregatorV3 feed1 = new MockAggregatorV3(8);
        MockAggregatorV3 bondFeed = new MockAggregatorV3(8);

        int256 initialFeedAnswer = 1e8;
        uint80 roundId = 1;
        feed0.setRound(roundId, initialFeedAnswer, block.timestamp, block.timestamp, roundId);
        feed1.setRound(roundId, initialFeedAnswer, block.timestamp, block.timestamp, roundId);
        bondFeed.setRound(roundId, initialFeedAnswer, block.timestamp, block.timestamp, roundId);
        
        console2.log("Feed0:", address(feed0));
        console2.log("Feed1:", address(feed1));
        console2.log("BondFeed:", address(bondFeed));

        // Deploy oracle
        SettlementOracle oracle = new SettlementOracle(
            address(token0),
            address(token1),
            address(bondToken),
            feed0,
            feed1,
            bondFeed
        );
        console2.log("SettlementOracle:", address(oracle));

        // Deploy hook
        CuratorBondHook hook = new CuratorBondHook(
            poolManager,
            IERC20(address(bondToken)),
            100 ether,    // baseBond
            1 ether,      // bondPerRiskUnit
            uint64(7 days)  // epochLength
        );
        console2.log("CuratorBondHook:", address(hook));

        // Initialize pool
        PoolKey memory poolKey = PoolKey(
            Currency.wrap(address(token0)),
            Currency.wrap(address(token1)),
            3000,  // fee (0.3%)
            60,    // tickSpacing
            IHooks(address(hook))
        );
        
        poolManager.initialize(poolKey, Constants.SQRT_PRICE_1_1);
        console2.log("Pool initialized");

        // Deploy vault
        CuratorVault vault = new CuratorVault(
            poolManager,
            deployerAddress,  // curator
            deployerAddress,  // depositor
            oracle
        );
        console2.log("CuratorVault:", address(vault));

        // Approve tokens for vault
        token0.approve(address(vault), type(uint256).max);
        token1.approve(address(vault), type(uint256).max);
        
        // Approve bond for hook
        bondToken.approve(address(hook), type(uint256).max);

        vm.stopBroadcast();

        // Print final config
        console2.log("");
        console2.log("=== DEPLOYMENT COMPLETE ===");
        console2.log("Chain ID:", block.chainid);
        console2.log("Deployer:", deployerAddress);
        console2.log("");
        console2.log("PoolManager:", address(poolManager));
        console2.log("Token0:", address(token0));
        console2.log("Token1:", address(token1));
        console2.log("BondToken:", address(bondToken));
        console2.log("Feed0:", address(feed0));
        console2.log("Feed1:", address(feed1));
        console2.log("BondFeed:", address(bondFeed));
        console2.log("SettlementOracle:", address(oracle));
        console2.log("CuratorBondHook:", address(hook));
        console2.log("CuratorVault:", address(vault));
        console2.log("");
        console2.log("PoolKey (sorted by token address):");
        console2.log("  Token0:", address(token0));
        console2.log("  Token1:", address(token1));
        console2.log("  Fee:", uint256(3000));
        console2.log("  TickSpacing:", uint256(60));
        console2.log("  Hook:", address(hook));
    }
}
