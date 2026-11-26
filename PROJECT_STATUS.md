# CuratorBond — Project Status & Demo Guide

> Verified against branch `curatorbond-project-import` (base `13be658` + uncommitted bond-slashing & documentation updates).

## 1. Completion Summary

| Area | Status | Verification |
|---|---|---|
| `src/libraries/PortfolioValuation.sol` | Complete & verified | 28/28 unit tests pass (`calculateHwmAndFee`, `feeAmountsInKind`, `calculateSlash`) |
| `src/CuratorBondHook.sol` | Complete & verified | 31/31 unit tests pass; 9,064 B runtime (15,512 B EIP-170 margin) |
| `src/CuratorVault.sol` | Complete & verified | 42/42 unit tests pass; 23,592 B runtime (984 B EIP-170 margin) |
| `src/oracle/SettlementOracle.sol` | Complete & verified | 17/17 unit tests pass; 3,271 B runtime |
| `test/integration/CuratorBondE2EDemo.t.sol` | Complete & verified | 1/1 full multi-epoch E2E lifecycle test passes (alpha fees, HWM, negative-alpha slash, `claimSlashedBond`, `withdrawAll`) |
| `foundry.toml` | Hardened | `optimizer = true`, `optimizer_runs = 200`, `via_ir = true`; all contracts under 24,576 B |
| `sim/` | Validated | 4/4 simulation tests pass; `npm run simulate` runs cleanly |
| `.env.example` | Added | Safe placeholder template for testnet deployment |
| Frontend / Backend | Not present | Repository is smart-contract + simulation only |

- **Prototype / Demo Readiness:** **~95%** (complete, tested, EIP-170 compliant on-chain prototype + E2E demo + simulation; only live testnet broadcast by operator remains).
- **Production / Mainnet Readiness:** **~40%** (single-depositor/single-curator/single-position prototype; lacks multi-depositor shares, governance, and independent security audit).

## 2. Reproducible Commands

```bash
# 1. Build & verify EIP-170 contract sizes
forge build --sizes

# 2. Run full Foundry unit & integration test suite (130 tests)
forge test

# 3. Run only the end-to-end prototype demo
forge test --match-path test/integration/CuratorBondE2EDemo.t.sol -vvv

# 4. Verify formatting
forge fmt --check src test script

# 5. Run simulation & simulation tests
cd sim
npm test
npm run simulate -- data/ethusdt-1h.csv
```

## 3. Known Limitations, Risks & Remaining Deployment Work

- **Prototype scope:** `CuratorVault` supports one immutable `depositor`, one immutable `curator`, and one active pool position.
- **EIP-170 headroom:** `CuratorVault` runtime size is `23,592 B` (`984 B` below the `24,576 B` limit); future additions should extract helpers to libraries.
- **Simulation scope:** `sim/src/model.js` models single-window performance with assumed CEX volume share rather than multi-epoch HWM or on-chain PoolManager execution.
- **Live deployment & audit:** No live testnet/mainnet deployment has been broadcast, and no independent security audit has been performed.
