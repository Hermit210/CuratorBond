# Design Decisions

## Current implementation

- `CuratorBondHook` registers one curator/vault pair against a specific `PoolId`, holds an ERC20 bond, and enforces range width and a per-epoch liquidity-change cap.
- The hook uses only before-add and before-remove permissions. The deployment script mines a CREATE2 address for those exact flags.
- `CuratorVault` is a minimal prototype that calls `PoolManager.unlock` and performs liquidity changes from `unlockCallback`. It fixes one curator and one depositor with one active position, and records the passive twin at the hook's `epochStart`.
- Twin fee growth is tracked as `StateLibrary.getFeeGrowthInside` deltas. A permanent 1-liquidity anchor at `[-600, 600]` and one persistent anchor per distinct twin range (reusing the fixed anchor when ranges coincide) keep boundary ticks initialized; curator rebalances modify only the curator position.
- Generic pool/liquidity scripts remain inherited template examples; they are not the CuratorBond product flow. The template `Counter` example has been removed.
- The vault prototype is not production-ready. Multi-depositor shares, share transfers, partial withdrawals, twin valuation, settlement, rewards, and slashing are not implemented. Anchor principal and fees are retained, and anchor adds are subject to the hook's range and rebalance limits.

## Security and policy decisions

1. Both `baseBond` and `bondPerRiskUnit` may individually be zero, but they may not both be zero. Every valid mandate then has a positive required bond.
2. The initial bond-token policy is standard, exact-transfer, non-rebasing ERC20 only. The hook rejects fee-on-transfer amounts by checking actual balance increase, but no generic constructor check can prove a token will not rebase.
3. Bonds are denominated in the configured token's raw units. Requiring token1 or implementing cross-token valuation is deferred.
4. A same-salt remove/add pair for the same vault and pool in one epoch counts as one logical rebalance. Each removal consumes one count immediately, so remove-only sequences cannot bypass the cap; add-only operations consume one count each. A matching add consumes one pending removal without incrementing again.
5. Registration checks that the vault has code and reports the registering curator through `curator()`. The current `CuratorVault` additionally restricts liquidity additions to that immutable curator, and its tests exercise the real unlock callback; this limited prototype does not establish production readiness.
6. External bond transfers are guarded by OpenZeppelin `ReentrancyGuard`; adversarial tests cover caught and propagated reentry for registration and top-up.

## Deferred design

- Curated-only pools are intended to use a vault as their sole liquidity caller; PositionManager is not a substitute for that vault authorization model.
- Positions are expected to be identified using vault, pool, ticks, and salt.
- Future settlement may choose token1 as a common unit, but this is not current bond accounting or implemented behavior.
- Twin records use the hook's authoritative `epochStart`; the current vault checkpoints per-range and fixed-anchor fee growth at epoch transitions but does not value or settle those deltas.
- Oracle choice, rewards, slashing, fee vesting, high-water marks, and circuit-breaker thresholds remain open.

## Rejected approaches

- Trusting `hookData` as vault identity is rejected because it is caller-controlled.
- Using only a single block's pool spot price for settlement is rejected because it is manipulable.
- Paying curator fees on gross LP profit is rejected; any future fee should require positive alpha above a defined high-water mark.

## Dated findings

### 2026-11-21: Twin fee-growth ranges require initialized boundary ticks

- `testUninitializedRangeDivergesAfterBoundaryCrossing` demonstrates that an uninitialized twin range can match an initialized reference while price remains inside, then diverge after price crosses below the lower tick and returns.
- `testAnchoredTwinRangeMatchesReferenceAcrossSwaps` verifies that a one-unit anchor at the twin range boundaries preserves matching fee-growth deltas across the same phases.
- `testRemovingAnchorMidEpochReintroducesFeeGrowthDivergence` shows that removing the anchor clears the boundary ticks and allows divergence to recur after a boundary crossing.
- Decision: keep anchor liquidity at fixed grid ticks for each twin range throughout the accounting epoch. Treat anchor liquidity and any fees it earns separately from the benchmark.
