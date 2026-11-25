# CuratorBond — Project Status & Demo Guide

> Verified against commit `3b0100a` + final E2E demo/docs on branch `curatorbond-project-import`.

## 1. Completion Summary

| Area | Status | Verification |
|---|---|---|
| `src/libraries/PortfolioValuation.sol` | Complete & verified (Phase 4A) | 24/24 unit tests pass |
| `src/CuratorBondHook.sol` | Complete & verified (Phase 4B) | 30/30 unit tests pass; 7,909 B runtime |
| `src/CuratorVault.sol` | Complete & verified (Phase 4C) | 38/38 unit tests pass; 22,305 B runtime (EIP-170 compliant) |
| `src/oracle/SettlementOracle.sol` | Complete & verified | 17/17 unit tests pass; 3,271 B runtime |
| `test/integration/CuratorBondE2EDemo.t.sol` | Complete & verified (Phase 7) | 1/1 full multi-epoch E2E lifecycle test passes |
| `foundry.toml` | Hardened (Phase 4D) | `optimizer = true`, `optimizer_runs = 200`, `via_ir = true`; all contracts under 24,576 B |
| `sim/` | Validated (Phase 5) | 4/4 simulation tests pass; `npm run simulate` runs cleanly |
| `.env.example` | Added (Phase 7) | Safe placeholder template for testnet deployment |
| Frontend / Backend | Not present | Repository is smart-contract + simulation only |

- **Prototype / Demo Readiness:** **~95%** (complete, tested, reproducible on-chain protocol + E2E demo + simulation; only live testnet broadcast by operator remains).
- **Production / Mainnet Readiness:** **~35%** (single-depositor/single-curator/single-position prototype; lacks multi-depositor shares, bond slashing execution, governance, and independent security audit).

## 2. Reproducible Commands

```bash
# 1. Build & verify EIP-170 contract sizes
forge build --sizes

# 2. Run full Foundry unit & integration test suite (121 tests)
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

## 3. Known Limitations & Mainnet Requirements

- **Prototype scope:** `CuratorVault` supports one immutable `depositor`, one immutable `curator`, and one active pool position.
- **Simulation scope:** `sim/src/model.js` models single-window performance with assumed CEX volume share rather than multi-epoch HWM or on-chain PoolManager execution.
- **No independent audit:** Contracts have not undergone an external security audit and must not be deployed to mainnet as-is.
