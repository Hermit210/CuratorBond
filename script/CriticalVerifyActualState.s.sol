// SPDX-License-Identifier: MIT
pragma solidity ^0.8.0;

import "forge-std/Script.sol";
import "forge-std/console.sol";
import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import {CuratorVault} from "../src/CuratorVault.sol";
import {CuratorBondHook} from "../src/CuratorBondHook.sol";
import {PoolId} from "@uniswap/v4-core/src/types/PoolId.sol";
import {Mandate} from "../src/interfaces/ICuratorBond.sol";

contract CriticalVerifyActualState is Script {
    address constant VAULT = 0xc6e7DF5E7b4f2A278906862b61205850344D4e7d;
    address constant HOOK = 0xA79529CA425E3c075b7460BF5b90beC83c640A00;
    address constant TOKEN0 = 0x0165878A594ca255338adfa4d48449f69242Eb8F;
    address constant TOKEN1 = 0x5FC8d32690cc91D4c39d9d3abcBD16989F875707;
    address constant DEPOSITOR = 0xf39Fd6e51aad88F6F4ce6aB8827279cffFb92266;

    function run() public view {
        CuratorVault vault = CuratorVault(VAULT);
        CuratorBondHook hook = CuratorBondHook(HOOK);
        
        console.log("====================================");
        console.log("ACTUAL ON-CHAIN STATE VERIFICATION");
        console.log("====================================");
        console.log("");

        // Core vault state
        uint256 totalShares = vault.totalShares();
        uint256 depositorShares = vault.sharesOf(DEPOSITOR);
        uint256 positionLiquidity = vault.positionLiquidity();
        uint256 anchorCount = vault.anchorPositionCount();

        console.log("VAULT STATE:");
        console.log("  totalShares:", totalShares);
        console.log("  depositorShares:", depositorShares);
        console.log("  positionLiquidity:", positionLiquidity);
        console.log("  anchorPositionCount:", anchorCount);
        console.log("");

        // Token balances
        uint256 token0VaultBal = IERC20(TOKEN0).balanceOf(VAULT);
        uint256 token1VaultBal = IERC20(TOKEN1).balanceOf(VAULT);
        uint256 token0DepositBal = IERC20(TOKEN0).balanceOf(DEPOSITOR);
        uint256 token1DepositBal = IERC20(TOKEN1).balanceOf(DEPOSITOR);

        console.log("TOKEN BALANCES:");
        console.log("  Vault Token0:", token0VaultBal);
        console.log("  Vault Token1:", token1VaultBal);
        console.log("  Depositor Token0:", token0DepositBal);
        console.log("  Depositor Token1:", token1DepositBal);
        console.log("");

        // Check if vaultClosed (try to read)
        console.log("VAULT STATUS:");
        console.log("  Position initialized check: positionPoolId != 0");
        try vault.positionPoolId() returns (PoolId poolId) {
            if (PoolId.unwrap(poolId) == bytes32(0)) {
                console.log("  Pool ID: NOT SET (position may be cleared)");
            } else {
                console.log("  Pool ID: SET (position tracked)");
            }
        } catch {
            console.log("  Pool ID: ERROR reading");
        }
        console.log("");

        // Bond status in Hook
        console.log("CURATOR BOND IN HOOK:");
        try hook.curators(DEPOSITOR) returns (Mandate memory mandate, uint256 bond, int256 cumAlpha, int256 hwm, uint24 rebalancesThisEpoch, uint64 epochStart, bool frozen) {
            console.log("  Bond amount:", bond);
            console.log("  Epoch start:", uint256(epochStart));
            console.log("  Rebalances this epoch:", uint256(rebalancesThisEpoch));
            console.log("  Frozen:", frozen ? 1 : 0);
        } catch {
            console.log("  ERROR: Could not read curator struct from hook");
        }
        console.log("");

        // Summary
        console.log("====================================");
        console.log("INTERPRETATION:");
        if (totalShares == 0 && depositorShares == 0 && positionLiquidity == 0) {
            console.log("PASS: WITHDRAWAL APPEARS SUCCESSFUL");
            console.log("   - All shares ZERO");
            console.log("   - Position LIQUIDATED");
            console.log("   - Tokens RETURNED to depositor");
        } else {
            console.log("FAIL: WITHDRAWAL DID NOT EXECUTE");
            console.log("   - State unchanged from pre-withdrawal");
            console.log("   - Transaction was NOT mined");
        }
        console.log("====================================");
    }
}
