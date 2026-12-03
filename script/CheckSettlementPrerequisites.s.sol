// SPDX-License-Identifier: MIT
pragma solidity ^0.8.26;

import {Script} from "forge-std/Script.sol";
import {console2} from "forge-std/console2.sol";

import {CuratorVault} from "src/CuratorVault.sol";
import {CuratorBondHook} from "src/CuratorBondHook.sol";
import {Curator, Mandate} from "src/interfaces/ICuratorBond.sol";
import {SettlementOracle} from "src/oracle/SettlementOracle.sol";
import {PoolKey} from "@uniswap/v4-core/src/types/PoolKey.sol";
import {PoolId, PoolIdLibrary} from "@uniswap/v4-core/src/types/PoolId.sol";

contract CheckSettlementPrerequisites is Script {
    using PoolIdLibrary for PoolKey;

    function run() external view {
        CuratorVault vault = CuratorVault(0xc6e7DF5E7b4f2A278906862b61205850344D4e7d);
        CuratorBondHook hook = CuratorBondHook(0xA79529CA425E3c075b7460BF5b90beC83c640A00);
        SettlementOracle oracle = SettlementOracle(0x9A9f2CCfdE556A7E9Ff0848998Aa4a0CFD8863AE);
        address curator = 0xf39Fd6e51aad88F6F4ce6aB8827279cffFb92266;

        console2.log("=== SETTLEMENT PREREQUISITES CHECK ===");
        console2.log("Current timestamp:", block.timestamp);
        console2.log("Hook epoch length (seconds):", hook.epochLength());

        uint64 currentEpochStart = vault.currentTwinEpochStart();
        console2.log("\n--- EPOCH TIMING ---");
        console2.log("Current Epoch Start:", uint256(currentEpochStart));
        console2.log("Epoch Expiry (epochStart + epochLength):", uint256(currentEpochStart) + hook.epochLength());
        console2.log("Current timestamp:", block.timestamp);
        console2.log("Time until expiry:", uint256(currentEpochStart) + hook.epochLength() > block.timestamp ? 
            (uint256(currentEpochStart) + hook.epochLength() - block.timestamp) : uint256(0));
        console2.log("Epoch expired?", block.timestamp >= uint256(currentEpochStart) + hook.epochLength() ? "YES" : "NO");

        console2.log("\n--- VAULT STATE ---");
        console2.log("Position liquidity:", vault.positionLiquidity());
        console2.log("Total shares:", vault.totalShares());
        console2.log("Vault closed?", vault.vaultClosed() ? "YES" : "NO");

        console2.log("\n--- HOOK CURATOR STATE ---");
        (Mandate memory mandate, uint256 bond, int256 cumAlpha, int256 hwm, uint24 rebalancesThisEpoch, uint64 hookEpochStart, bool frozen) = hook.curators(curator);
        console2.log("Hook epoch start:", uint256(hookEpochStart));
        console2.log("Rebalances this epoch:", uint256(rebalancesThisEpoch));
        console2.log("Curator frozen:", frozen ? "YES" : "NO");
        console2.log("Curator bond:", bond);
        console2.log("Hook epoch matches vault epoch?", hookEpochStart == currentEpochStart ? "YES" : "NO");

        console2.log("\n--- ORACLE FRESHNESS ---");
        address token0 = 0x0165878A594ca255338adfa4d48449f69242Eb8F;
        address token1 = 0x5FC8d32690cc91D4c39d9d3abcBD16989F875707;
        address bondToken = address(hook.bondToken());

        console2.log("Token0:", token0);
        (uint256 price0,) = oracle.priceUsdWad(token0);
        console2.log("  Price (USD WAD):", price0);

        console2.log("\nToken1:", token1);
        (uint256 price1,) = oracle.priceUsdWad(token1);
        console2.log("  Price (USD WAD):", price1);

        console2.log("\nBond Token:", bondToken);
        (uint256 bondPrice,) = oracle.priceUsdWad(bondToken);
        console2.log("  Price (USD WAD):", bondPrice);

        console2.log("\n--- SETTLEMENT READINESS ---");
        try vault.getCurrentValuation() returns (CuratorVault.ValuationSnapshot memory val) {
            console2.log("Can read current valuation: YES");
            console2.log("  Epoch in valuation:", uint256(val.epochStart));
            console2.log("  Observed at:", val.observedAt);
            console2.log("  Curator gross value (USD WAD):", val.curatorGrossValueUsdWad);
        } catch {
            console2.log("Can read current valuation: NO (reverted)");
        }

        console2.log("\n--- SETTLEMENT CALL READINESS ---");
        console2.log("Position initialized?", vault.positionLiquidity() > 0 ? "YES" : "NO");
        console2.log("Epoch expiry met?", block.timestamp >= uint256(currentEpochStart) + hook.epochLength() ? "YES" : "NO");
        console2.log("All prerequisites met?", (vault.positionLiquidity() > 0 && 
            block.timestamp >= uint256(currentEpochStart) + hook.epochLength()) ? "YES" : "NO");
    }
}
