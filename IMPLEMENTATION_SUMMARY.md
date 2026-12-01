# CuratorBond Public Protocol - Implementation Summary

**Status**: Specification Complete (Ready for Development)  
**Date**: November 29, 2026  
**Team**: 2-3 developers  
**Timeline**: 3 weeks to public testnet MVP  
**Risk Level**: 🟡 Medium (Multi-LP accounting complexity)

---

## What We're Building

Transform CuratorBond from a **private 1:1 curator-LP protocol** into a **public multi-user marketplace** where:

1. ✅ Anyone can discover curators
2. ✅ Multiple curators can register independently
3. ✅ Curators create vaults for pools on-demand
4. ✅ Multiple LPs deposit into each vault
5. ✅ Each LP owns tracked shares, fees, withdrawals
6. ✅ All operations transparent and permissionless
7. ✅ No hardcoded addresses or manual setup
8. ✅ Settlement automated for safety

---

## Architecture Overview

### Current State (Private)
```
LP (hardcoded) → Vault (immutable) ← Curator (hardcoded)
                     ↓
                  Hook → PoolManager
```

### Target State (Public)
```
Registry (discover)  →  Factory (create)  →  Pool Registry (find)
         ↓                    ↓                      ↓
      Curators           Vaults (1:1)        Pools & TVL
                             ↓
                    ERC4626 Wrapper (multi-LP aggregation)
                             ↓
                      Underlying Vault (unchanged)
                             ↓
                      CuratorBond Hook (unchanged)
                             ↓
                      Uniswap v4 PoolManager
```

---

## 6 New Smart Contracts to Build

### Phase 1 (Week 1): Discovery & Creation

| Contract | Purpose | Lines | Risk |
|----------|---------|-------|------|
| **CuratorRegistry** | Curator discovery, stats tracking | 150 | 🟢 Low |
| **VaultFactory** | On-demand vault creation | 100 | 🟢 Low |
| **PoolRegistry** | Pool discovery, TVL tracking | 120 | 🟢 Low |

**What They Do**:
- Registries are simple mappings + getter functions
- VaultFactory deploys vaults without hardcoding
- No complex logic; mostly data organization

### Phase 2 (Week 2): Multi-LP Support

| Contract | Purpose | Lines | Risk |
|----------|---------|-------|------|
| **CuratorVaultShares** | ERC4626 wrapper for multi-LP | 400 | 🟡 Medium |

**What It Does**:
- Wraps existing CuratorVault
- Tracks multiple LP shares
- Distributes fees/slash pro-rata
- Handles deposits/withdrawals

**Why Medium Risk**:
- Share accounting must be perfect (funds depend on it)
- Pro-rata math requires precision
- Must handle edge cases (rounding, settlement timing)

### Phase 3 (Week 3): Polish

| Contract | Purpose | Lines | Risk |
|----------|---------|-------|------|
| **CuratorBondTreasury** | Protocol fee accumulation | 50 | 🟢 Low |
| **Settlement Keeper** | Auto-call settleEpoch() | 100 | 🟢 Low |

---

## What We DON'T Change

### Preserved (Fully Compatible)

✅ **CuratorBondHook.sol** - Zero changes
- Bond escrow logic unchanged
- Mandate enforcement unchanged
- Slashing logic unchanged
- Permissionless settlement unchanged

✅ **CuratorVault.sol** - Zero changes (or minimal)
- Core settlement logic unchanged
- Epoch tracking unchanged
- Twin benchmark unchanged
- All 26 integration tests pass unchanged

✅ **SettlementOracle.sol** - Zero changes
- Price feed logic unchanged
- Deviation checks unchanged

✅ **PortfolioValuation.sol** - Zero changes
- Math libraries unchanged

**Result**: Existing deployment on Anvil remains live and working.

---

## Key Design Decisions

### 1. Wrapper Pattern (Not Multi-Depositor Redesign)

**Decision**: Use ERC4626 wrapper instead of modifying CuratorVault

**Pros**:
- Zero risk to existing contracts
- All 26 tests pass unchanged
- Simpler to audit
- Easier to test independently

**Cons**:
- One extra token transfer per operation
- Acceptable for testnet

### 2. Curator Bond Escrow (Unchanged)

**Decision**: Keep bond held in CuratorBondHook (not moved)

**Current Flow**:
1. Curator approves bond to hook
2. Hook holds bond
3. On negative alpha, hook transfers slash to vault (for LPs)
4. If bond < required, curator frozen

**Multi-LP Flow**: Same. Wrapper distributes slashed bond to LPs pro-rata.

### 3. Permissionless Settlement (Unchanged)

**Decision**: Keep `settleEpoch()` callable by anyone

**Benefit**: No LP lockup if curator disappears. Any caller can settle.

**Automation Option**: Gelato keeper calls it automatically (optional).

### 4. No Admin Backdoor

**Decision**: Zero privileged functions in new contracts

**Implementation**:
- CuratorRegistry: Permissionless registration
- VaultFactory: Permissionless vault creation
- CuratorVaultShares: Only LP can withdraw their share
- PoolRegistry: Permissionless data updates
- Treasury: Permissionless fee claims (testnet), DAO-controlled (mainnet)

---

## Multi-LP Share Accounting (Critical)

### How It Works

**Deposit Phase**:
```
Alice deposits 10 ETH + 100 USDC (value = $20,000)
  → Shares = $20,000 (if first LP)
  
Bob deposits 5 ETH + 50 USDC (value = $10,000)
  → Pool value = $20,000
  → Bob's shares = (10,000 / 20,000) * Alice's shares = 0.5 * Alice's
  
Curator adds these to pool (Uniswap position)
```

**Fee Distribution (After Settlement)**:
```
Epoch alpha = +$3,000 (positive, curator earned fees)
Fees (10% of alpha) = $300
  → Alice's share: (Alice's shares / total shares) * $300
  → Bob's share: (Bob's shares / total shares) * $300
```

**Slash Distribution (After Negative Alpha)**:
```
Epoch alpha = -$2,000 (negative, curator underperformed)
Slash (10% of alpha) = $200 bond
  → Alice's bond share: (Alice's shares / total shares) * $200
  → Bob's bond share: (Bob's shares / total shares) * $200
  → Both receive share of slashed bond (recovery)
```

**Withdrawal Phase**:
```
After epoch settlement, Alice can withdraw:
  → Amount0 = (Alice's shares / total shares) * remaining token0
  → Amount1 = (Alice's shares / total shares) * remaining token1
```

### Key Invariant: No Fund Loss

**Guarantee**: One LP cannot withdraw another's tokens.

**Implementation**:
```solidity
// Each LP tracks shares
mapping(address lp => uint256) public lpShares;

// Only LP can withdraw their shares
function withdraw(uint256 shares, address receiver, address owner) {
    require(msg.sender == owner || approved[owner][msg.sender]);
    require(lpShares[owner] >= shares);
    lpShares[owner] -= shares;
    // Calculate pro-rata refund
    uint256 lp_pct = (shares * 100) / totalShares;
    uint256 amount0 = (lpContribution0[owner] * lp_pct) / 100;
    uint256 amount1 = (lpContribution1[owner] * lp_pct) / 100;
    // Transfer to receiver
}
```

---

## Edge Cases Handled

### 1. Curator Disappears

**Scenario**: Curator registers, creates vault, LPs deposit, curator vanishes.

**Flow**:
1. Epoch expires
2. LP (or anyone) calls `settleEpoch()`
3. Settlement succeeds (no curator required)
4. Fees/slash distributed to LPs
5. LP can withdraw

**Protection**: ✅ Permissionless settlement.

### 2. Failed Settlement

**Scenario**: Oracle returns stale price, settlement reverts.

**Flow**:
1. Settlement called, fails
2. Caller or keeper retries after oracle updates
3. Settlement succeeds on second try

**Protection**: ✅ Permissionless retry.

### 3. Multi-LP Withdrawal During Active Epoch

**Scenario**: 10 LPs deposited, epoch still active, one LP wants to withdraw.

**Flow**:
1. LP calls `withdraw()`
2. Wrapper checks: epoch active? Revert.
3. After settlement, LP can withdraw.

**Protection**: ✅ Prevents blocking position management.

### 4. Rounding Errors

**Scenario**: 3 LPs deposit amounts that don't divide evenly by shares.

**Protection**: Use fixed-point math library (or accept 1 wei loss).

### 5. Emergency Withdrawal After Lock Period

**Scenario**: LP wants to exit immediately after lock period.

**Implementation**:
```solidity
function withdraw(uint256 shares, address receiver, address owner) {
    require(block.timestamp >= lastDepositTime[owner] + MIN_LOCK_PERIOD);
    // ... proceed
}
```

**Protection**: ✅ Prevents hot-potato gaming, allows fair exit.

---

## Testing Requirements

### Unit Tests (90% Coverage)

- CuratorRegistry: 10 tests
- VaultFactory: 10 tests
- PoolRegistry: 10 tests
- CuratorVaultShares: 30 tests (most complex)
- Treasury: 5 tests
- Settlement Keeper: 5 tests

**Total**: ~70 tests

### Integration Tests (Critical)

- **End-to-End Flow**: Register → Create → Deposit → Settle → Withdraw (10 tests)
- **Multi-LP Scenarios**: N LPs depositing at different times (20 tests)
- **Fuzzing**: 100+ random scenarios (deposit amounts, times, settlement order)
- **Edge Cases**: Disappearing curator, failed settlement, emergency withdrawal (10 tests)

### Compatibility Tests

- ✅ All 26 existing tests pass unchanged
- ✅ New contracts don't break existing hook
- ✅ Existing deployment on Anvil remains live

---

## Phased Rollout Plan

### Phase 1: Infrastructure (Week 1)

**Contracts**:
- CuratorRegistry
- VaultFactory
- PoolRegistry

**Deployment**: Anvil testnet

**Tests**: 30 unit + 5 integration

**Result**: Curator discovery working, vault creation permissionless

### Phase 2: Multi-LP (Week 2)

**Contracts**:
- CuratorVaultShares (ERC4626 wrapper)

**Deployment**: Anvil testnet

**Tests**: 30 unit + 20 integration + 100 fuzzing

**Result**: Multiple LPs per vault, shares tracked, settlement working

### Phase 3: Polish (Week 3)

**Contracts**:
- CuratorBondTreasury
- Settlement Keeper

**Frontend**:
- Registry page
- Pool page
- Deposit flow
- Leaderboard
- Dashboard

**Deployment**: Anvil testnet (ready for public)

**Tests**: 10 unit + 10 integration + end-to-end

**Result**: Public testnet MVP ready, all 9 requirements met

---

## Success Criteria

### Functional (All Must Pass)

- ✅ Curator can register and be discovered
- ✅ Multiple curators can coexist
- ✅ Curator can create vault for pool
- ✅ Multiple LPs can deposit into vault
- ✅ Each LP's ownership tracked independently
- ✅ One LP cannot withdraw another's tokens
- ✅ Fees distributed pro-rata by shares
- ✅ Slash distributed pro-rata by shares
- ✅ Settlement permissionless (curator can disappear)
- ✅ Emergency withdrawal after lock period
- ✅ No hardcoded addresses
- ✅ Public website (no manual setup)

### Technical (All Must Pass)

- ✅ All 26 existing tests pass
- ✅ New contracts >90% test coverage
- ✅ 100+ fuzzing scenarios pass
- ✅ No new security bugs
- ✅ No new admin privileges
- ✅ No new fund locks
- ✅ No reentrancy vulnerabilities
- ✅ No checked math issues

### Deployment (All Must Pass)

- ✅ Contracts deploy on Anvil
- ✅ Existing contracts remain live
- ✅ New contracts interact correctly
- ✅ All registries populated
- ✅ Settlement automation works
- ✅ Faucet distributes tokens
- ✅ Frontend connects and works

---

## Risk Assessment

### High Risk: ERC4626 Fund Accounting

**Probability**: Medium (complex)  
**Impact**: High (funds at stake)  

**Mitigation**:
- Use OpenZeppelin ERC4626 implementation (battle-tested)
- 30+ unit tests for wrapper
- 100+ fuzzing scenarios
- Staged rollout (start with 1 curator)
- Insurance pool for first 30 days

**Acceptance**: Deploy with these mitigations in place.

### Medium Risk: Settlement Automation

**Probability**: Low (Gelato is production-ready)  
**Impact**: Medium (delay, not loss)  

**Mitigation**:
- Use Gelato Automation (not custom keeper)
- Fallback to manual settlement (permissionless)
- On-chain queue as backup

**Acceptance**: Gelato for testnet, evaluate mainnet.

### Low Risk: Oracle Price Staleness

**Probability**: Low (1-hour staleness acceptable)  
**Impact**: Low (settlement can retry)  

**Mitigation**:
- Existing 1% deviation check enforced
- Upgrade to Chainlink on mainnet
- Governance vote to change feeds

**Acceptance**: Current oracle acceptable for testnet.

---

## Go/No-Go Checklist

### Before Phase 1 Starts

- [ ] All 5 review documents read and understood
- [ ] Team agrees on design (wrapper pattern, no CuratorVault changes)
- [ ] Existing Anvil deployment confirmed working
- [ ] All 26 tests passing locally
- [ ] Developer environment setup complete

### After Phase 1 (Week 1)

- [ ] CuratorRegistry deployed and tested
- [ ] VaultFactory deployed and tested
- [ ] PoolRegistry deployed and tested
- [ ] 30 unit tests passing
- [ ] 5 integration tests passing
- [ ] No breaking changes to existing contracts

### After Phase 2 (Week 2)

- [ ] CuratorVaultShares deployed and tested
- [ ] 30 unit tests passing
- [ ] 20 integration tests passing
- [ ] 100 fuzzing scenarios passing
- [ ] All 26 existing tests still passing
- [ ] No fund locks or reentrancy issues

### After Phase 3 (Week 3)

- [ ] CuratorBondTreasury deployed and tested
- [ ] Settlement Keeper integrated and tested
- [ ] Frontend fully functional
- [ ] All 100+ tests passing
- [ ] No critical bugs found
- [ ] Ready for public testnet launch

---

## Post-MVP Roadmap (Optional)

### Month 1: Testnet Monitoring
- Monitor first 50+ users
- Collect performance data
- Identify UX issues
- Track settlement automation reliability

### Month 2: External Audit
- Engage professional security firm
- 2-4 weeks audit
- Fix any issues found
- Prepare for mainnet

### Month 3: Mainnet Prep
- Upgrade to Chainlink feeds
- Implement DAO governance
- Plan multi-chain deployment
- Marketing/outreach

### Month 4+: Mainnet & Scaling
- Deploy on Ethereum mainnet (high gas, low volume)
- Deploy on Polygon (medium gas, medium volume)
- Deploy on Arbitrum (low gas, high volume)
- Monitor performance, optimize

---

## Implementation Kick-Off Checklist

**To Start Development**:

1. ✅ Read and approve TECHNICAL_IMPLEMENTATION_SPEC.md
2. ✅ Confirm all 5 review documents understood
3. ✅ Agree on Phase 1 contracts (3 registries)
4. ✅ Agree on Phase 2 contract (1 ERC4626 wrapper)
5. ✅ Agree on Phase 3 contracts (2 utilities)
6. ✅ Assign developers to contracts
7. ✅ Setup CI/CD for testing
8. ✅ Create git branches for each contract
9. ✅ Begin Phase 1 implementation

---

## Questions & Clarifications

**Q: Do we really need VaultFactory?**  
A: Yes. Without it, users have to call deploy manually or we have to hardcode. Factory makes vault creation permissionless.

**Q: Why ERC4626 and not custom multi-depositor?**  
A: ERC4626 is standard, battle-tested, and integrates with DeFi. Custom multi-depositor requires changing CuratorVault (high risk). Wrapper is safer.

**Q: What if Oracle fails during settlement?**  
A: Settlement reverts. Caller (or keeper) retries after oracle recovers. No permanent lock.

**Q: How do we prevent LP collusion?**  
A: We don't. This is permissionless. If LPs collude to griefing or pump-and-dump, that's on them (like all DeFi). No solution needed.

**Q: Can curators front-run LP deposits?**  
A: Yes. But their returns are locked in by hook mandate (range, rebalances). They can't collude with oracle (oracle is external). Acceptable risk for testnet.

**Q: What's the worst case scenario?**  
A: ERC4626 math breaks, LP loses small amount to rounding. We mitigate with high-precision math and fuzzing. Insurance pool for first 30 days if needed.

---

## Document Cross-Reference

| Phase | Reference Document | Key Section |
|-------|---|---|
| **Review** | ARCHITECTURE_REVIEW.md | Full contract analysis |
| **Planning** | PUBLIC_PROTOCOL_GAPS.md | Blocking issues & roadmap |
| **Specification** | TECHNICAL_IMPLEMENTATION_SPEC.md | Detailed contract specs |
| **Summary** | This document | High-level overview |

---

## Next Step

**Proceed to detailed contract implementation using TECHNICAL_IMPLEMENTATION_SPEC.md as the reference specification.**

All contracts are **ready to code**. Each section in the spec contains:
- Data structures
- Function signatures
- Logic descriptions
- Edge cases
- Tests required

**Estimated Development Time**: 18-20 person-days (3 weeks with 2-3 developers)

---

**Status**: 🟢 Ready to Implement  
**Risk Level**: 🟡 Medium (Multi-LP accounting)  
**Confidence**: 🟢 High (preserves working core, adds proven patterns)

