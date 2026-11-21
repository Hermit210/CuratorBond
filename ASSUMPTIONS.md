# Assumptions

## Implemented hook

- `CuratorBondHook` escrows the configured bond token and records the received amount. A transfer whose balance delta differs from the requested amount reverts atomically.
- Deployments must use a standard, exact-transfer, non-rebasing ERC20. Fee-on-transfer deposits are rejected. Rebasing behavior cannot be reliably detected through `IERC20`; balance-delta checks do not make a rebasing token safe.
- Bond requirements and stored bond values are denominated in the configured token's raw units. No pool-token conversion or performance settlement is implemented.
- A rebalance is counted on each actual liquidity removal and each add-only operation. A removal and a later addition are paired as one logical rebalance only for the same registered vault, pool, and position salt in the same epoch. Zero-delta callbacks do not count.
- The hook address must encode exactly the flags returned by `getHookPermissions()`. The deployment script mines a CREATE2 salt against the configured factory proxy and constructor arguments.
- The hook relies on a registered vault's `curator()` identity. The minimal `CuratorVault` prototype restricts liquidity additions to its immutable curator and uses one immutable depositor as sole share owner; it is not production-ready and does not support multiple depositors, share transfers, or partial withdrawals.
- At the hook's `epochStart`, the vault snapshots its current curator position as the passive twin and reads fee-growth deltas with `StateLibrary.getFeeGrowthInside`. It keeps the fixed 1-liquidity anchor at `[-600, 600]` and one persistent 1-liquidity anchor per distinct twin range, reusing the fixed anchor when ranges coincide; these positions are not withdrawn and their principal/fees are excluded from twin accounting. A withdrawal that rolls the epoch checkpoints the prior twin and defers the next snapshot until a new curator position is added.
- Anchors use normal hook authorization, range-width, and rebalance rules. The fixed anchor requires a maximum width of at least 1,200 ticks, and anchor adds consume rebalance allowance. User-supplied amount maxima must cover both the managed position and any newly created anchors.

## Test assumptions

- Local hook unit tests directly impersonate the PoolManager for callback checks. Separate vault tests exercise a real PoolManager unlock/callback and basic position creation and withdrawal, but do not provide full production integration coverage.
- Currency0 and currency1 are ordered by address according to Uniswap v4 conventions. Pool fee and tick spacing are explicit in each test.
- Twin fee-growth tests exercise installed v4 state library behavior, including boundary crossings and epoch checkpoints through real vault unlocks. They do not implement twin valuation, settlement, or a production benchmark.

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
