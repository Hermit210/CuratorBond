// SPDX-License-Identifier: MIT
pragma solidity ^0.8.26;

import {Script} from "forge-std/Script.sol";
import {console2} from "forge-std/console2.sol";
import {MockERC20} from "solmate/src/test/utils/mocks/MockERC20.sol";

import {SettlementOracle} from "../src/oracle/SettlementOracle.sol";
import {MockAggregatorV3} from "../test/mocks/MockAggregatorV3.sol";
import {Deployers} from "../test/utils/Deployers.sol";

/// @notice Deploy infrastructure contracts only (no hook, no pool, no vault).
/// These will be committed to Anvil even if later steps fail.
contract DeployInfrastructureScript is Script, Deployers {
    function _etch(address target, bytes memory bytecode) internal override {
        vm.etch(target, bytecode);
    }

    function run() public {
        // Safety guard: reject Mainnet and other unsupported chains
        require(block.chainid == 31337 || block.chainid == 11155111, "Unsupported chain: use Anvil (31337) or Sepolia (11155111)");
        require(block.chainid != 1, "MAINNET PROTECTION: This script cannot run on Ethereum Mainnet");
        
        uint256 deployerPrivateKey = vm.envUint("PRIVATE_KEY");
        address deployerAddress = vm.addr(deployerPrivateKey);
        
        vm.startBroadcast(deployerPrivateKey);

        // Deploy infrastructure (Uniswap v4 PoolManager, Permit2, PositionManager, SwapRouter)
        deployArtifacts();
        
        // Deploy tokens
        MockERC20 token0 = new MockERC20("Token0", "TK0", 18);
        MockERC20 token1 = new MockERC20("Token1", "TK1", 18);
        
        // Sort tokens (must be ordered for Uniswap pools)
        if (uint160(address(token0)) > uint160(address(token1))) {
            (token0, token1) = (token1, token0);
        }
        
        // Mint tokens to deployer
        token0.mint(deployerAddress, 10_000_000 ether);
        token1.mint(deployerAddress, 10_000_000 ether);

        // Deploy bond token
        MockERC20 bondToken = new MockERC20("Curator Bond", "CBOND", 18);
        bondToken.mint(deployerAddress, 20_000 ether);

        // Deploy price feeds
        MockAggregatorV3 feed0 = new MockAggregatorV3(8);
        MockAggregatorV3 feed1 = new MockAggregatorV3(8);
        MockAggregatorV3 bondFeed = new MockAggregatorV3(8);

        int256 initialFeedAnswer = 1e8;
        uint80 roundId = 1;
        feed0.setRound(roundId, initialFeedAnswer, block.timestamp, block.timestamp, roundId);
        feed1.setRound(roundId, initialFeedAnswer, block.timestamp, block.timestamp, roundId);
        bondFeed.setRound(roundId, initialFeedAnswer, block.timestamp, block.timestamp, roundId);

        // Deploy oracle
        SettlementOracle oracle = new SettlementOracle(
            address(token0),
            address(token1),
            address(bondToken),
            feed0,
            feed1,
            bondFeed
        );

        vm.stopBroadcast();

        // Print final config
        console2.log("");
        console2.log("=== INFRASTRUCTURE DEPLOYMENT COMPLETE ===");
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
    }
}
