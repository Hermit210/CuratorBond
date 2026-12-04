// SPDX-License-Identifier: MIT
pragma solidity ^0.8.26;

import {CuratorVault} from "../src/CuratorVault.sol";
import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";

contract FinalStateVerification {
    function verify() external view returns (
        uint256 totalShares,
        uint256 depositorShares,
        uint256 anchorCount,
        uint256 vaultToken0Balance,
        uint256 vaultToken1Balance,
        uint256 depositorToken0,
        uint256 depositorToken1
    ) {
        address vault = 0xc6e7DF5E7b4f2A278906862b61205850344D4e7d;
        address token0 = 0x0165878A594ca255338adfa4d48449f69242Eb8F;
        address token1 = 0x5FC8d32690cc91D4c39d9d3abcBD16989F875707;
        address depositor = 0xf39Fd6e51aad88F6F4ce6aB8827279cffFb92266;
        
        CuratorVault vaultInterface = CuratorVault(vault);
        IERC20 token0Interface = IERC20(token0);
        IERC20 token1Interface = IERC20(token1);
        
        totalShares = vaultInterface.totalShares();
        depositorShares = vaultInterface.sharesOf(depositor);
        anchorCount = vaultInterface.anchorPositionCount();
        vaultToken0Balance = token0Interface.balanceOf(vault);
        vaultToken1Balance = token1Interface.balanceOf(vault);
        depositorToken0 = token0Interface.balanceOf(depositor);
        depositorToken1 = token1Interface.balanceOf(depositor);
    }
}
