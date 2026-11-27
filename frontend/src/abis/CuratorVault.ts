// Auto-generated from out/CuratorVault.sol/CuratorVault.json via scripts/export-abis.mjs
export const curatorVaultAbi = [
  {
    "type": "constructor",
    "inputs": [
      {
        "name": "poolManager_",
        "type": "address",
        "internalType": "contract IPoolManager"
      },
      {
        "name": "curator_",
        "type": "address",
        "internalType": "address"
      },
      {
        "name": "depositor_",
        "type": "address",
        "internalType": "address"
      },
      {
        "name": "settlementOracle_",
        "type": "address",
        "internalType": "contract SettlementOracle"
      }
    ],
    "stateMutability": "nonpayable"
  },
  {
    "type": "function",
    "name": "TWIN_ANCHOR_LIQUIDITY",
    "inputs": [],
    "outputs": [
      {
        "name": "",
        "type": "uint128",
        "internalType": "uint128"
      }
    ],
    "stateMutability": "view"
  },
  {
    "type": "function",
    "name": "TWIN_ANCHOR_TICK_LOWER",
    "inputs": [],
    "outputs": [
      {
        "name": "",
        "type": "int24",
        "internalType": "int24"
      }
    ],
    "stateMutability": "view"
  },
  {
    "type": "function",
    "name": "TWIN_ANCHOR_TICK_UPPER",
    "inputs": [],
    "outputs": [
      {
        "name": "",
        "type": "int24",
        "internalType": "int24"
      }
    ],
    "stateMutability": "view"
  },
  {
    "type": "function",
    "name": "accruedFeeLiability0",
    "inputs": [],
    "outputs": [
      {
        "name": "",
        "type": "uint256",
        "internalType": "uint256"
      }
    ],
    "stateMutability": "view"
  },
  {
    "type": "function",
    "name": "accruedFeeLiability1",
    "inputs": [],
    "outputs": [
      {
        "name": "",
        "type": "uint256",
        "internalType": "uint256"
      }
    ],
    "stateMutability": "view"
  },
  {
    "type": "function",
    "name": "anchorPositionCount",
    "inputs": [],
    "outputs": [
      {
        "name": "",
        "type": "uint256",
        "internalType": "uint256"
      }
    ],
    "stateMutability": "view"
  },
  {
    "type": "function",
    "name": "anchorPositionSalt",
    "inputs": [
      {
        "name": "poolId",
        "type": "bytes32",
        "internalType": "PoolId"
      },
      {
        "name": "tickLower",
        "type": "int24",
        "internalType": "int24"
      },
      {
        "name": "tickUpper",
        "type": "int24",
        "internalType": "int24"
      }
    ],
    "outputs": [
      {
        "name": "",
        "type": "bytes32",
        "internalType": "bytes32"
      }
    ],
    "stateMutability": "view"
  },
  {
    "type": "function",
    "name": "claimFees",
    "inputs": [],
    "outputs": [
      {
        "name": "amount0",
        "type": "uint256",
        "internalType": "uint256"
      },
      {
        "name": "amount1",
        "type": "uint256",
        "internalType": "uint256"
      }
    ],
    "stateMutability": "nonpayable"
  },
  {
    "type": "function",
    "name": "claimSlashedBond",
    "inputs": [],
    "outputs": [
      {
        "name": "amount",
        "type": "uint256",
        "internalType": "uint256"
      }
    ],
    "stateMutability": "nonpayable"
  },
  {
    "type": "function",
    "name": "claimableFees0",
    "inputs": [],
    "outputs": [
      {
        "name": "",
        "type": "uint256",
        "internalType": "uint256"
      }
    ],
    "stateMutability": "view"
  },
  {
    "type": "function",
    "name": "claimableFees1",
    "inputs": [],
    "outputs": [
      {
        "name": "",
        "type": "uint256",
        "internalType": "uint256"
      }
    ],
    "stateMutability": "view"
  },
  {
    "type": "function",
    "name": "claimableSlashedBond",
    "inputs": [],
    "outputs": [
      {
        "name": "",
        "type": "uint256",
        "internalType": "uint256"
      }
    ],
    "stateMutability": "view"
  },
  {
    "type": "function",
    "name": "curator",
    "inputs": [],
    "outputs": [
      {
        "name": "",
        "type": "address",
        "internalType": "address"
      }
    ],
    "stateMutability": "view"
  },
  {
    "type": "function",
    "name": "currentTwinEpochStart",
    "inputs": [],
    "outputs": [
      {
        "name": "",
        "type": "uint64",
        "internalType": "uint64"
      }
    ],
    "stateMutability": "view"
  },
  {
    "type": "function",
    "name": "depositAndAddLiquidity",
    "inputs": [
      {
        "name": "key",
        "type": "tuple",
        "internalType": "struct PoolKey",
        "components": [
          {
            "name": "currency0",
            "type": "address",
            "internalType": "Currency"
          },
          {
            "name": "currency1",
            "type": "address",
            "internalType": "Currency"
          },
          {
            "name": "fee",
            "type": "uint24",
            "internalType": "uint24"
          },
          {
            "name": "tickSpacing",
            "type": "int24",
            "internalType": "int24"
          },
          {
            "name": "hooks",
            "type": "address",
            "internalType": "contract IHooks"
          }
        ]
      },
      {
        "name": "tickLower",
        "type": "int24",
        "internalType": "int24"
      },
      {
        "name": "tickUpper",
        "type": "int24",
        "internalType": "int24"
      },
      {
        "name": "liquidity",
        "type": "uint128",
        "internalType": "uint128"
      },
      {
        "name": "amount0Max",
        "type": "uint256",
        "internalType": "uint256"
      },
      {
        "name": "amount1Max",
        "type": "uint256",
        "internalType": "uint256"
      }
    ],
    "outputs": [],
    "stateMutability": "nonpayable"
  },
  {
    "type": "function",
    "name": "depositor",
    "inputs": [],
    "outputs": [
      {
        "name": "",
        "type": "address",
        "internalType": "address"
      }
    ],
    "stateMutability": "view"
  },
  {
    "type": "function",
    "name": "getAnchorPosition",
    "inputs": [
      {
        "name": "index",
        "type": "uint256",
        "internalType": "uint256"
      }
    ],
    "outputs": [
      {
        "name": "",
        "type": "tuple",
        "internalType": "struct CuratorVault.AnchorPosition",
        "components": [
          {
            "name": "poolId",
            "type": "bytes32",
            "internalType": "PoolId"
          },
          {
            "name": "tickLower",
            "type": "int24",
            "internalType": "int24"
          },
          {
            "name": "tickUpper",
            "type": "int24",
            "internalType": "int24"
          },
          {
            "name": "salt",
            "type": "bytes32",
            "internalType": "bytes32"
          }
        ]
      }
    ],
    "stateMutability": "view"
  },
  {
    "type": "function",
    "name": "getCurrentTwinFeeGrowthDelta",
    "inputs": [],
    "outputs": [
      {
        "name": "feeGrowth0X128",
        "type": "uint256",
        "internalType": "uint256"
      },
      {
        "name": "feeGrowth1X128",
        "type": "uint256",
        "internalType": "uint256"
      }
    ],
    "stateMutability": "view"
  },
  {
    "type": "function",
    "name": "getCurrentValuation",
    "inputs": [],
    "outputs": [
      {
        "name": "valuation",
        "type": "tuple",
        "internalType": "struct CuratorVault.ValuationSnapshot",
        "components": [
          {
            "name": "epochStart",
            "type": "uint64",
            "internalType": "uint64"
          },
          {
            "name": "observedAt",
            "type": "uint64",
            "internalType": "uint64"
          },
          {
            "name": "sqrtPriceX96",
            "type": "uint160",
            "internalType": "uint160"
          },
          {
            "name": "price0UsdWad",
            "type": "uint256",
            "internalType": "uint256"
          },
          {
            "name": "price1UsdWad",
            "type": "uint256",
            "internalType": "uint256"
          },
          {
            "name": "roundId0",
            "type": "uint80",
            "internalType": "uint80"
          },
          {
            "name": "roundId1",
            "type": "uint80",
            "internalType": "uint80"
          },
          {
            "name": "updatedAt0",
            "type": "uint256",
            "internalType": "uint256"
          },
          {
            "name": "updatedAt1",
            "type": "uint256",
            "internalType": "uint256"
          },
          {
            "name": "poolPriceDeviationBps",
            "type": "uint256",
            "internalType": "uint256"
          },
          {
            "name": "curatorPrincipal0",
            "type": "uint256",
            "internalType": "uint256"
          },
          {
            "name": "curatorPrincipal1",
            "type": "uint256",
            "internalType": "uint256"
          },
          {
            "name": "curatorPendingFees0",
            "type": "uint256",
            "internalType": "uint256"
          },
          {
            "name": "curatorPendingFees1",
            "type": "uint256",
            "internalType": "uint256"
          },
          {
            "name": "curatorIdle0",
            "type": "uint256",
            "internalType": "uint256"
          },
          {
            "name": "curatorIdle1",
            "type": "uint256",
            "internalType": "uint256"
          },
          {
            "name": "curatorStrategyValueUsdWad",
            "type": "uint256",
            "internalType": "uint256"
          },
          {
            "name": "twinPrincipal0",
            "type": "uint256",
            "internalType": "uint256"
          },
          {
            "name": "twinPrincipal1",
            "type": "uint256",
            "internalType": "uint256"
          },
          {
            "name": "twinEstimatedFees0",
            "type": "uint256",
            "internalType": "uint256"
          },
          {
            "name": "twinEstimatedFees1",
            "type": "uint256",
            "internalType": "uint256"
          },
          {
            "name": "twinIdle0",
            "type": "uint256",
            "internalType": "uint256"
          },
          {
            "name": "twinIdle1",
            "type": "uint256",
            "internalType": "uint256"
          },
          {
            "name": "twinStrategyValueUsdWad",
            "type": "uint256",
            "internalType": "uint256"
          },
          {
            "name": "anchorReserve0",
            "type": "uint256",
            "internalType": "uint256"
          },
          {
            "name": "anchorReserve1",
            "type": "uint256",
            "internalType": "uint256"
          },
          {
            "name": "anchorReserveValueUsdWad",
            "type": "uint256",
            "internalType": "uint256"
          },
          {
            "name": "curatorGrossValueUsdWad",
            "type": "uint256",
            "internalType": "uint256"
          },
          {
            "name": "twinGrossValueUsdWad",
            "type": "uint256",
            "internalType": "uint256"
          },
          {
            "name": "comparable",
            "type": "bool",
            "internalType": "bool"
          }
        ]
      }
    ],
    "stateMutability": "view"
  },
  {
    "type": "function",
    "name": "getEpochSettlement",
    "inputs": [
      {
        "name": "epochStart",
        "type": "uint64",
        "internalType": "uint64"
      }
    ],
    "outputs": [
      {
        "name": "settlement",
        "type": "tuple",
        "internalType": "struct CuratorVault.EpochSettlement",
        "components": [
          {
            "name": "observedAt",
            "type": "uint64",
            "internalType": "uint64"
          },
          {
            "name": "roundId0",
            "type": "uint80",
            "internalType": "uint80"
          },
          {
            "name": "roundId1",
            "type": "uint80",
            "internalType": "uint80"
          },
          {
            "name": "updatedAt0",
            "type": "uint256",
            "internalType": "uint256"
          },
          {
            "name": "updatedAt1",
            "type": "uint256",
            "internalType": "uint256"
          },
          {
            "name": "price0UsdWad",
            "type": "uint256",
            "internalType": "uint256"
          },
          {
            "name": "price1UsdWad",
            "type": "uint256",
            "internalType": "uint256"
          },
          {
            "name": "poolPriceDeviationBps",
            "type": "uint256",
            "internalType": "uint256"
          },
          {
            "name": "curatorEndValueUsdWad",
            "type": "uint256",
            "internalType": "uint256"
          },
          {
            "name": "twinEndValueUsdWad",
            "type": "uint256",
            "internalType": "uint256"
          },
          {
            "name": "alphaUsdWad",
            "type": "int256",
            "internalType": "int256"
          },
          {
            "name": "feeUsdWad",
            "type": "uint256",
            "internalType": "uint256"
          },
          {
            "name": "feeAmount0",
            "type": "uint256",
            "internalType": "uint256"
          },
          {
            "name": "feeAmount1",
            "type": "uint256",
            "internalType": "uint256"
          },
          {
            "name": "slashAmount",
            "type": "uint256",
            "internalType": "uint256"
          },
          {
            "name": "slashUsdWad",
            "type": "uint256",
            "internalType": "uint256"
          },
          {
            "name": "settled",
            "type": "bool",
            "internalType": "bool"
          }
        ]
      }
    ],
    "stateMutability": "view"
  },
  {
    "type": "function",
    "name": "getEpochValuationSnapshot",
    "inputs": [
      {
        "name": "epochStart",
        "type": "uint64",
        "internalType": "uint64"
      }
    ],
    "outputs": [
      {
        "name": "snapshot",
        "type": "tuple",
        "internalType": "struct CuratorVault.ValuationSnapshot",
        "components": [
          {
            "name": "epochStart",
            "type": "uint64",
            "internalType": "uint64"
          },
          {
            "name": "observedAt",
            "type": "uint64",
            "internalType": "uint64"
          },
          {
            "name": "sqrtPriceX96",
            "type": "uint160",
            "internalType": "uint160"
          },
          {
            "name": "price0UsdWad",
            "type": "uint256",
            "internalType": "uint256"
          },
          {
            "name": "price1UsdWad",
            "type": "uint256",
            "internalType": "uint256"
          },
          {
            "name": "roundId0",
            "type": "uint80",
            "internalType": "uint80"
          },
          {
            "name": "roundId1",
            "type": "uint80",
            "internalType": "uint80"
          },
          {
            "name": "updatedAt0",
            "type": "uint256",
            "internalType": "uint256"
          },
          {
            "name": "updatedAt1",
            "type": "uint256",
            "internalType": "uint256"
          },
          {
            "name": "poolPriceDeviationBps",
            "type": "uint256",
            "internalType": "uint256"
          },
          {
            "name": "curatorPrincipal0",
            "type": "uint256",
            "internalType": "uint256"
          },
          {
            "name": "curatorPrincipal1",
            "type": "uint256",
            "internalType": "uint256"
          },
          {
            "name": "curatorPendingFees0",
            "type": "uint256",
            "internalType": "uint256"
          },
          {
            "name": "curatorPendingFees1",
            "type": "uint256",
            "internalType": "uint256"
          },
          {
            "name": "curatorIdle0",
            "type": "uint256",
            "internalType": "uint256"
          },
          {
            "name": "curatorIdle1",
            "type": "uint256",
            "internalType": "uint256"
          },
          {
            "name": "curatorStrategyValueUsdWad",
            "type": "uint256",
            "internalType": "uint256"
          },
          {
            "name": "twinPrincipal0",
            "type": "uint256",
            "internalType": "uint256"
          },
          {
            "name": "twinPrincipal1",
            "type": "uint256",
            "internalType": "uint256"
          },
          {
            "name": "twinEstimatedFees0",
            "type": "uint256",
            "internalType": "uint256"
          },
          {
            "name": "twinEstimatedFees1",
            "type": "uint256",
            "internalType": "uint256"
          },
          {
            "name": "twinIdle0",
            "type": "uint256",
            "internalType": "uint256"
          },
          {
            "name": "twinIdle1",
            "type": "uint256",
            "internalType": "uint256"
          },
          {
            "name": "twinStrategyValueUsdWad",
            "type": "uint256",
            "internalType": "uint256"
          },
          {
            "name": "anchorReserve0",
            "type": "uint256",
            "internalType": "uint256"
          },
          {
            "name": "anchorReserve1",
            "type": "uint256",
            "internalType": "uint256"
          },
          {
            "name": "anchorReserveValueUsdWad",
            "type": "uint256",
            "internalType": "uint256"
          },
          {
            "name": "curatorGrossValueUsdWad",
            "type": "uint256",
            "internalType": "uint256"
          },
          {
            "name": "twinGrossValueUsdWad",
            "type": "uint256",
            "internalType": "uint256"
          },
          {
            "name": "comparable",
            "type": "bool",
            "internalType": "bool"
          }
        ]
      }
    ],
    "stateMutability": "view"
  },
  {
    "type": "function",
    "name": "getTwinPosition",
    "inputs": [
      {
        "name": "epochStart",
        "type": "uint64",
        "internalType": "uint64"
      }
    ],
    "outputs": [
      {
        "name": "",
        "type": "tuple",
        "internalType": "struct CuratorVault.TwinPosition",
        "components": [
          {
            "name": "poolId",
            "type": "bytes32",
            "internalType": "PoolId"
          },
          {
            "name": "tickLower",
            "type": "int24",
            "internalType": "int24"
          },
          {
            "name": "tickUpper",
            "type": "int24",
            "internalType": "int24"
          },
          {
            "name": "liquidity",
            "type": "uint128",
            "internalType": "uint128"
          },
          {
            "name": "idleToken0Start",
            "type": "uint256",
            "internalType": "uint256"
          },
          {
            "name": "idleToken1Start",
            "type": "uint256",
            "internalType": "uint256"
          },
          {
            "name": "feeGrowthInside0StartX128",
            "type": "uint256",
            "internalType": "uint256"
          },
          {
            "name": "feeGrowthInside1StartX128",
            "type": "uint256",
            "internalType": "uint256"
          },
          {
            "name": "feeGrowthInside0EndX128",
            "type": "uint256",
            "internalType": "uint256"
          },
          {
            "name": "feeGrowthInside1EndX128",
            "type": "uint256",
            "internalType": "uint256"
          },
          {
            "name": "anchorFeeGrowthInside0StartX128",
            "type": "uint256",
            "internalType": "uint256"
          },
          {
            "name": "anchorFeeGrowthInside1StartX128",
            "type": "uint256",
            "internalType": "uint256"
          },
          {
            "name": "anchorFeeGrowthInside0EndX128",
            "type": "uint256",
            "internalType": "uint256"
          },
          {
            "name": "anchorFeeGrowthInside1EndX128",
            "type": "uint256",
            "internalType": "uint256"
          }
        ]
      }
    ],
    "stateMutability": "view"
  },
  {
    "type": "function",
    "name": "isTwinAnchorInitialized",
    "inputs": [
      {
        "name": "poolId",
        "type": "bytes32",
        "internalType": "PoolId"
      },
      {
        "name": "tickLower",
        "type": "int24",
        "internalType": "int24"
      },
      {
        "name": "tickUpper",
        "type": "int24",
        "internalType": "int24"
      }
    ],
    "outputs": [
      {
        "name": "",
        "type": "bool",
        "internalType": "bool"
      }
    ],
    "stateMutability": "view"
  },
  {
    "type": "function",
    "name": "lastTwinFeeGrowth0X128",
    "inputs": [],
    "outputs": [
      {
        "name": "",
        "type": "uint256",
        "internalType": "uint256"
      }
    ],
    "stateMutability": "view"
  },
  {
    "type": "function",
    "name": "lastTwinFeeGrowth1X128",
    "inputs": [],
    "outputs": [
      {
        "name": "",
        "type": "uint256",
        "internalType": "uint256"
      }
    ],
    "stateMutability": "view"
  },
  {
    "type": "function",
    "name": "poolManager",
    "inputs": [],
    "outputs": [
      {
        "name": "",
        "type": "address",
        "internalType": "contract IPoolManager"
      }
    ],
    "stateMutability": "view"
  },
  {
    "type": "function",
    "name": "positionLiquidity",
    "inputs": [],
    "outputs": [
      {
        "name": "",
        "type": "uint128",
        "internalType": "uint128"
      }
    ],
    "stateMutability": "view"
  },
  {
    "type": "function",
    "name": "positionPoolId",
    "inputs": [],
    "outputs": [
      {
        "name": "",
        "type": "bytes32",
        "internalType": "PoolId"
      }
    ],
    "stateMutability": "view"
  },
  {
    "type": "function",
    "name": "positionSalt",
    "inputs": [],
    "outputs": [
      {
        "name": "",
        "type": "bytes32",
        "internalType": "bytes32"
      }
    ],
    "stateMutability": "view"
  },
  {
    "type": "function",
    "name": "positionTickLower",
    "inputs": [],
    "outputs": [
      {
        "name": "",
        "type": "int24",
        "internalType": "int24"
      }
    ],
    "stateMutability": "view"
  },
  {
    "type": "function",
    "name": "positionTickUpper",
    "inputs": [],
    "outputs": [
      {
        "name": "",
        "type": "int24",
        "internalType": "int24"
      }
    ],
    "stateMutability": "view"
  },
  {
    "type": "function",
    "name": "rebalance",
    "inputs": [
      {
        "name": "tickLower",
        "type": "int24",
        "internalType": "int24"
      },
      {
        "name": "tickUpper",
        "type": "int24",
        "internalType": "int24"
      },
      {
        "name": "liquidity",
        "type": "uint128",
        "internalType": "uint128"
      },
      {
        "name": "amount0Max",
        "type": "uint256",
        "internalType": "uint256"
      },
      {
        "name": "amount1Max",
        "type": "uint256",
        "internalType": "uint256"
      }
    ],
    "outputs": [],
    "stateMutability": "nonpayable"
  },
  {
    "type": "function",
    "name": "settleEpoch",
    "inputs": [],
    "outputs": [
      {
        "name": "alphaUsdWad",
        "type": "int256",
        "internalType": "int256"
      }
    ],
    "stateMutability": "nonpayable"
  },
  {
    "type": "function",
    "name": "settlementOracle",
    "inputs": [],
    "outputs": [
      {
        "name": "",
        "type": "address",
        "internalType": "contract SettlementOracle"
      }
    ],
    "stateMutability": "view"
  },
  {
    "type": "function",
    "name": "sharesOf",
    "inputs": [
      {
        "name": "",
        "type": "address",
        "internalType": "address"
      }
    ],
    "outputs": [
      {
        "name": "",
        "type": "uint256",
        "internalType": "uint256"
      }
    ],
    "stateMutability": "view"
  },
  {
    "type": "function",
    "name": "totalShares",
    "inputs": [],
    "outputs": [
      {
        "name": "",
        "type": "uint256",
        "internalType": "uint256"
      }
    ],
    "stateMutability": "view"
  },
  {
    "type": "function",
    "name": "unlockCallback",
    "inputs": [
      {
        "name": "data",
        "type": "bytes",
        "internalType": "bytes"
      }
    ],
    "outputs": [
      {
        "name": "",
        "type": "bytes",
        "internalType": "bytes"
      }
    ],
    "stateMutability": "nonpayable"
  },
  {
    "type": "function",
    "name": "vaultClosed",
    "inputs": [],
    "outputs": [
      {
        "name": "",
        "type": "bool",
        "internalType": "bool"
      }
    ],
    "stateMutability": "view"
  },
  {
    "type": "function",
    "name": "withdrawAll",
    "inputs": [],
    "outputs": [],
    "stateMutability": "nonpayable"
  },
  {
    "type": "event",
    "name": "CuratorFeeAccrued",
    "inputs": [
      {
        "name": "epochStart",
        "type": "uint64",
        "indexed": true,
        "internalType": "uint64"
      },
      {
        "name": "feeUsdWad",
        "type": "uint256",
        "indexed": false,
        "internalType": "uint256"
      },
      {
        "name": "feeAmount0",
        "type": "uint256",
        "indexed": false,
        "internalType": "uint256"
      },
      {
        "name": "feeAmount1",
        "type": "uint256",
        "indexed": false,
        "internalType": "uint256"
      }
    ],
    "anonymous": false
  },
  {
    "type": "event",
    "name": "CuratorFeesClaimed",
    "inputs": [
      {
        "name": "curator",
        "type": "address",
        "indexed": true,
        "internalType": "address"
      },
      {
        "name": "amount0",
        "type": "uint256",
        "indexed": false,
        "internalType": "uint256"
      },
      {
        "name": "amount1",
        "type": "uint256",
        "indexed": false,
        "internalType": "uint256"
      }
    ],
    "anonymous": false
  },
  {
    "type": "event",
    "name": "EpochSettlementRecorded",
    "inputs": [
      {
        "name": "epochStart",
        "type": "uint64",
        "indexed": true,
        "internalType": "uint64"
      },
      {
        "name": "observedAt",
        "type": "uint64",
        "indexed": false,
        "internalType": "uint64"
      },
      {
        "name": "alphaUsdWad",
        "type": "int256",
        "indexed": false,
        "internalType": "int256"
      },
      {
        "name": "curatorEndValueUsdWad",
        "type": "uint256",
        "indexed": false,
        "internalType": "uint256"
      },
      {
        "name": "twinEndValueUsdWad",
        "type": "uint256",
        "indexed": false,
        "internalType": "uint256"
      },
      {
        "name": "roundId0",
        "type": "uint80",
        "indexed": false,
        "internalType": "uint80"
      },
      {
        "name": "roundId1",
        "type": "uint80",
        "indexed": false,
        "internalType": "uint80"
      }
    ],
    "anonymous": false
  },
  {
    "type": "event",
    "name": "LiquidityAdded",
    "inputs": [
      {
        "name": "poolId",
        "type": "bytes32",
        "indexed": true,
        "internalType": "PoolId"
      },
      {
        "name": "tickLower",
        "type": "int24",
        "indexed": false,
        "internalType": "int24"
      },
      {
        "name": "tickUpper",
        "type": "int24",
        "indexed": false,
        "internalType": "int24"
      },
      {
        "name": "liquidity",
        "type": "uint128",
        "indexed": false,
        "internalType": "uint128"
      }
    ],
    "anonymous": false
  },
  {
    "type": "event",
    "name": "PositionRebalanced",
    "inputs": [
      {
        "name": "poolId",
        "type": "bytes32",
        "indexed": true,
        "internalType": "PoolId"
      },
      {
        "name": "tickLower",
        "type": "int24",
        "indexed": false,
        "internalType": "int24"
      },
      {
        "name": "tickUpper",
        "type": "int24",
        "indexed": false,
        "internalType": "int24"
      },
      {
        "name": "liquidity",
        "type": "uint128",
        "indexed": false,
        "internalType": "uint128"
      }
    ],
    "anonymous": false
  },
  {
    "type": "event",
    "name": "PositionWithdrawn",
    "inputs": [
      {
        "name": "poolId",
        "type": "bytes32",
        "indexed": true,
        "internalType": "PoolId"
      },
      {
        "name": "liquidity",
        "type": "uint128",
        "indexed": false,
        "internalType": "uint128"
      }
    ],
    "anonymous": false
  },
  {
    "type": "event",
    "name": "SlashedBondAccrued",
    "inputs": [
      {
        "name": "epochStart",
        "type": "uint64",
        "indexed": true,
        "internalType": "uint64"
      },
      {
        "name": "slashAmount",
        "type": "uint256",
        "indexed": false,
        "internalType": "uint256"
      },
      {
        "name": "slashUsdWad",
        "type": "uint256",
        "indexed": false,
        "internalType": "uint256"
      }
    ],
    "anonymous": false
  },
  {
    "type": "event",
    "name": "SlashedBondClaimed",
    "inputs": [
      {
        "name": "depositor",
        "type": "address",
        "indexed": true,
        "internalType": "address"
      },
      {
        "name": "amount",
        "type": "uint256",
        "indexed": false,
        "internalType": "uint256"
      }
    ],
    "anonymous": false
  },
  {
    "type": "event",
    "name": "TwinAnchorInitialized",
    "inputs": [
      {
        "name": "poolId",
        "type": "bytes32",
        "indexed": true,
        "internalType": "PoolId"
      },
      {
        "name": "tickLower",
        "type": "int24",
        "indexed": false,
        "internalType": "int24"
      },
      {
        "name": "tickUpper",
        "type": "int24",
        "indexed": false,
        "internalType": "int24"
      },
      {
        "name": "salt",
        "type": "bytes32",
        "indexed": false,
        "internalType": "bytes32"
      }
    ],
    "anonymous": false
  },
  {
    "type": "event",
    "name": "TwinEpochCheckpointed",
    "inputs": [
      {
        "name": "epochStart",
        "type": "uint64",
        "indexed": true,
        "internalType": "uint64"
      },
      {
        "name": "feeGrowthInside0X128",
        "type": "uint256",
        "indexed": false,
        "internalType": "uint256"
      },
      {
        "name": "feeGrowthInside1X128",
        "type": "uint256",
        "indexed": false,
        "internalType": "uint256"
      }
    ],
    "anonymous": false
  },
  {
    "type": "event",
    "name": "TwinPositionRecorded",
    "inputs": [
      {
        "name": "epochStart",
        "type": "uint64",
        "indexed": true,
        "internalType": "uint64"
      },
      {
        "name": "poolId",
        "type": "bytes32",
        "indexed": true,
        "internalType": "PoolId"
      },
      {
        "name": "tickLower",
        "type": "int24",
        "indexed": false,
        "internalType": "int24"
      },
      {
        "name": "tickUpper",
        "type": "int24",
        "indexed": false,
        "internalType": "int24"
      },
      {
        "name": "liquidity",
        "type": "uint128",
        "indexed": false,
        "internalType": "uint128"
      }
    ],
    "anonymous": false
  },
  {
    "type": "error",
    "name": "AddressEmptyCode",
    "inputs": [
      {
        "name": "target",
        "type": "address",
        "internalType": "address"
      }
    ]
  },
  {
    "type": "error",
    "name": "AddressInsufficientBalance",
    "inputs": [
      {
        "name": "account",
        "type": "address",
        "internalType": "address"
      }
    ]
  },
  {
    "type": "error",
    "name": "DepositDuringActiveEpoch",
    "inputs": []
  },
  {
    "type": "error",
    "name": "EpochAlreadySettled",
    "inputs": []
  },
  {
    "type": "error",
    "name": "EpochNotComparable",
    "inputs": []
  },
  {
    "type": "error",
    "name": "EpochNotExpired",
    "inputs": []
  },
  {
    "type": "error",
    "name": "EpochSettlementNotFound",
    "inputs": []
  },
  {
    "type": "error",
    "name": "EpochStateMismatch",
    "inputs": []
  },
  {
    "type": "error",
    "name": "FailedInnerCall",
    "inputs": []
  },
  {
    "type": "error",
    "name": "InexactTokenTransfer",
    "inputs": []
  },
  {
    "type": "error",
    "name": "InsufficientTokenFunding",
    "inputs": []
  },
  {
    "type": "error",
    "name": "InvalidAnchorIndex",
    "inputs": []
  },
  {
    "type": "error",
    "name": "InvalidConfiguration",
    "inputs": []
  },
  {
    "type": "error",
    "name": "InvalidDecimals",
    "inputs": []
  },
  {
    "type": "error",
    "name": "InvalidPosition",
    "inputs": []
  },
  {
    "type": "error",
    "name": "InvalidPositionRange",
    "inputs": []
  },
  {
    "type": "error",
    "name": "InvalidTwinAnchorRange",
    "inputs": []
  },
  {
    "type": "error",
    "name": "NoClaimableFees",
    "inputs": []
  },
  {
    "type": "error",
    "name": "NoClaimableSlashedBond",
    "inputs": []
  },
  {
    "type": "error",
    "name": "OnlyPoolManager",
    "inputs": []
  },
  {
    "type": "error",
    "name": "OraclePoolMismatch",
    "inputs": []
  },
  {
    "type": "error",
    "name": "PositionStateMismatch",
    "inputs": []
  },
  {
    "type": "error",
    "name": "RebalanceAmountExceeded",
    "inputs": []
  },
  {
    "type": "error",
    "name": "ReentrancyGuardReentrantCall",
    "inputs": []
  },
  {
    "type": "error",
    "name": "SafeERC20FailedOperation",
    "inputs": [
      {
        "name": "token",
        "type": "address",
        "internalType": "address"
      }
    ]
  },
  {
    "type": "error",
    "name": "SettlementRequired",
    "inputs": []
  },
  {
    "type": "error",
    "name": "TwinPositionNotInitialized",
    "inputs": []
  },
  {
    "type": "error",
    "name": "UnauthorizedCurator",
    "inputs": []
  },
  {
    "type": "error",
    "name": "UnauthorizedDepositor",
    "inputs": []
  },
  {
    "type": "error",
    "name": "UnexpectedUnlockCallback",
    "inputs": []
  },
  {
    "type": "error",
    "name": "UnsupportedCurrency",
    "inputs": []
  },
  {
    "type": "error",
    "name": "ValuationSnapshotNotFound",
    "inputs": []
  },
  {
    "type": "error",
    "name": "ValueOutOfRange",
    "inputs": []
  },
  {
    "type": "error",
    "name": "VaultClosed",
    "inputs": []
  }
] as const;
