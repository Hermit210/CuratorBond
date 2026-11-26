// SPDX-License-Identifier: MIT
pragma solidity ^0.8.26;

import {Hooks} from "@uniswap/v4-core/src/libraries/Hooks.sol";
import {IPoolManager} from "@uniswap/v4-core/src/interfaces/IPoolManager.sol";
import {IHooks} from "@uniswap/v4-core/src/interfaces/IHooks.sol";
import {PoolKey} from "@uniswap/v4-core/src/types/PoolKey.sol";
import {PoolId, PoolIdLibrary} from "@uniswap/v4-core/src/types/PoolId.sol";
import {Currency} from "@uniswap/v4-core/src/types/Currency.sol";
import {TickMath} from "@uniswap/v4-core/src/libraries/TickMath.sol";
import {StateLibrary} from "@uniswap/v4-core/src/libraries/StateLibrary.sol";
import {LiquidityAmounts} from "@uniswap/v4-core/test/utils/LiquidityAmounts.sol";
import {Constants} from "@uniswap/v4-core/test/utils/Constants.sol";
import {MockERC20} from "solmate/src/test/utils/mocks/MockERC20.sol";
import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import {Script} from "forge-std/Script.sol";
import {console2} from "forge-std/console2.sol";

import {CuratorBondHook} from "../src/CuratorBondHook.sol";
import {CuratorVault} from "../src/CuratorVault.sol";
import {Mandate} from "../src/interfaces/ICuratorBond.sol";
import {SettlementOracle} from "../src/oracle/SettlementOracle.sol";
import {MockAggregatorV3} from "../test/mocks/MockAggregatorV3.sol";
import {Deployers} from "../test/utils/Deployers.sol";

contract DeployRealProtocolScript is Script, Deployers {
    using PoolIdLibrary for PoolKey;
    using StateLibrary for IPoolManager;

    function _etch(address target, bytes memory bytecode) internal override {
        vm.etch(target, bytecode);
    }

    function run() public {
        // Load environment
        uint256 deployerPrivateKey = vm.envUint("PRIVATE_KEY");
        
        vm.startBroadcast(deployerPrivateKey);

        // Deploy infrastructure (Permit2, PoolManager, etc.)
        deployArtifacts();
        (Currency currency0, Currency currency1) = deployCurrencyPair();

        // Deploy bond token
        MockERC20 bondToken = new MockERC20("Curator Bond", "CBOND", 18);
        bondToken.mint(tx.origin, 20_000 ether);  // tx.origin is the account from --private-key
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
            Currency.unwrap(currency0),
            Currency.unwrap(currency1),
            address(bondToken),
            feed0,
            feed1,
            bondFeed
        );
        console2.log("SettlementOracle:", address(oracle));

        // Deploy hook with minimal flags
        address flags =
            address(uint160(Hooks.BEFORE_ADD_LIQUIDITY_FLAG | Hooks.BEFORE_REMOVE_LIQUIDITY_FLAG) ^ (0x5555 << 144));
        
        CuratorBondHook hook = CuratorBondHook(flags);
        // Note: In production, use HookMiner to find correct address
        // For now, deploy with salt 0
        CuratorBondHook deployed = new CuratorBondHook(poolManager, IERC20(address(bondToken)), 100 ether, 1 ether, uint64(7 days));
        console2.log("CuratorBondHook deployed:", address(deployed));

        // Initialize pool
        PoolKey memory poolKey = PoolKey(
            currency0,
            currency1,
            3000,
            60,
            IHooks(address(deployed))
        );
        poolManager.initialize(poolKey, Constants.SQRT_PRICE_1_1);
        console2.log("PoolKey initialized");

        // Deploy vault - use msg.sender (the account from --private-key)
        CuratorVault vault = new CuratorVault(poolManager, msg.sender, msg.sender, oracle);
        console2.log("CuratorVault:", address(vault));

        // Approve tokens - approve for the caller
        MockERC20(Currency.unwrap(currency0)).approve(address(vault), type(uint256).max);
        MockERC20(Currency.unwrap(currency1)).approve(address(vault), type(uint256).max);

        vm.stopBroadcast();

        console2.log("=== DEPLOYMENT COMPLETE ===");
        console2.log("PoolManager:", address(poolManager));
        console2.log("Token0:", Currency.unwrap(currency0));
        console2.log("Token1:", Currency.unwrap(currency1));
        console2.log("BondToken:", address(bondToken));
        console2.log("SettlementOracle:", address(oracle));
        console2.log("CuratorBondHook:", address(deployed));
        console2.log("CuratorVault:", address(vault));
    }
}
