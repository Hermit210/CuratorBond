# Assumptions

## Implemented hook

- `CuratorBondHook` escrows the configured bond token and records the received amount. A transfer whose balance delta differs from the requested amount reverts atomically.
- Deployments must use a standard, exact-transfer, non-rebasing ERC20. Fee-on-transfer deposits are rejected. Rebasing behavior cannot be reliably detected through `IERC20`; balance-delta checks do not make a rebasing token safe.
- Bond requirements and stored bond values are denominated in the configured token's raw units. No pool-token conversion or performance settlement is implemented.
- A rebalance is counted on each actual liquidity removal and each add-only operation. A removal and a later addition are paired as one logical rebalance only for the same registered vault, pool, and position salt in the same epoch. Zero-delta callbacks do not count.
- The hook address must encode exactly the flags returned by `getHookPermissions()`. The deployment script mines a CREATE2 salt against the configured factory proxy and constructor arguments.
- The hook relies on a registered vault's `curator()` identity; this repository does not yet include a production vault or demonstrate that it safely authorizes its curator.

## Test assumptions

- Mock ERC20 tokens and direct PoolManager-caller impersonation are used in local hook tests. These tests are not a complete PoolManager unlock or vault integration test.
- Currency0 and currency1 are ordered by address according to Uniswap v4 conventions. Pool fee and tick spacing are explicit in each test.
- Twin fee-growth tests exercise installed v4 state library behavior; they do not implement a production twin strategy or settlement.

## Simulation assumptions

- Strategy names describe rule-based simulated behavior, not deployed or live curators.
- The bundled `sim/data/ethusdt-1h.csv` is Binance public ETH/USDT 1-hour kline data. Simulation fee income is a parameter, not observed on-chain income or proof of curator performance.
- Transaction costs and all simulated fee-income assumptions must be labeled.

## Deferred design assumptions

- Token1-denominated settlement, oracle valuation, depositors' shares, rewards, and slashing remain future design choices and are not current behavior.
- No production oracle, network pair, production bond token, or real deployment is configured.

## Verification configuration

- Solidity `0.8.30` and EVM `cancun` are configured in `foundry.toml`.
- `StateLibrary.getPositionInfo`, `StateLibrary.getFeeGrowthInside`, and `LiquidityAmounts.getLiquidityForAmounts` exist in the installed v4 dependencies.
