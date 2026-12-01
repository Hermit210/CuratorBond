# CuratorBond Implementation - Dependency Map

**Purpose**: Visualize contract dependencies and implementation order  
**Updated**: November 29, 2026

---

## Dependency Graph

```
Phase 1 (Week 1) - Independent Registries
═════════════════════════════════════════

    ┌─────────────────┐
    │ CuratorRegistry │
    │                 │
    │ • No deps       │
    │ • Independent   │
    └────────┬────────┘
             │
       Can start NOW

    ┌─────────────────┐
    │  VaultFactory   │
    │                 │
    │ • Calls:        │
    │   - CuratorRegistry
    │   - PoolRegistry
    │ • Deploys:      │
    │   - CuratorVaultShares
    └────────┬────────┘
             │
       Depends on registries

    ┌─────────────────┐
    │  PoolRegistry   │
    │                 │
    │ • No deps       │
    │ • Independent   │
    └────────┬────────┘
             │
       Can start NOW


Phase 2 (Week 2) - Multi-LP Support
═════════════════════════════════════════

    ┌────────────────────────┐
    │ CuratorVaultShares     │
    │ (ERC4626 Wrapper)      │
    │                        │
    │ • Wraps:               │
    │   - CuratorVault       │
    │ • Calls:               │
    │   - CuratorBondHook    │
    │   - SettlementOracle   │
    │ • Receives:            │
    │   - Deployed by        │
    │     VaultFactory       │
    └────────┬───────────────┘
             │
       Depends on Phase 1
       (VaultFactory)


Phase 3 (Week 3) - Utilities & Automation
═════════════════════════════════════════

    ┌─────────────────────┐
    │ CuratorBondTreasury │
    │                     │
    │ • Receives:         │
    │   - Protocol fees   │
    │     from            │
    │     CuratorVault    │
    └────────┬────────────┘
             │
       Independent
       (can start anytime)

    ┌──────────────────────┐
    │ Settlement Keeper    │
    │                      │
    │ • Calls:             │
    │   - CuratorVault     │
    │     settleEpoch()    │
    └────────┬─────────────┘
             │
       Independent
       (can start anytime)
```

---

## Parallelization Strategy

### Phase 1 (Week 1) - Can Run in Parallel

**Developer 1**: CuratorRegistry
```
Day 1-2: Implement CuratorRegistry
  - Data structures
  - registerCurator()
  - addVaultToCurator()
  - updateStats()
  - getters

Day 3: Unit tests (10 tests)
  - Register curator
  - Track vaults
  - Update stats
  - Query functionality

Day 4-5: Integration tests
  - Works with VaultFactory
  - Works with other registries
```

**Developer 2**: VaultFactory + PoolRegistry
```
Day 1-2: Implement PoolRegistry
  - Data structures
  - registerPool()
  - addCuratorToPool()
  - updateTVL()
  - getters

Day 2-3: Implement VaultFactory
  - Data structures
  - createVault()
  - Calls CuratorRegistry
  - Calls PoolRegistry

Day 4: Unit tests (20 tests)
  - Registry tests (10)
  - Factory tests (10)

Day 5: Integration tests
  - Create vault → both registries updated
  - Curator discoverable
  - Pool discoverable
```

**Developer 3** (Optional): Tests & Documentation
```
Day 1-5: Write comprehensive tests
  - Unit test templates
  - Integration test harness
  - Fuzzing setup
  - CI/CD configuration
```

**Result**: Phase 1 complete Friday EOD

### Phase 2 (Week 2) - ERC4626 Wrapper (Critical Path)

**Developer 1 + 2**: CuratorVaultShares
```
Day 1-3: Implement ERC4626 wrapper
  - Data structures
  - deposit()
  - withdraw()
  - curatorDepositToUnderlying()
  - distributeFeesAndSlash()
  - claimRewards()

Day 4-5: Unit tests (30 tests)
  - Deposit/withdraw mechanics
  - Share calculation
  - Multi-LP tracking
  - Fee distribution
  - Slash distribution

Day 5+: Integration tests (20 tests)
  - Multi-LP scenarios
  - Settlement integration
  - Wrapper → Vault → Hook flow

Day 5+: Fuzzing (100+ scenarios)
  - Random deposits/withdrawals
  - Random settlement timing
  - Edge case combos
```

**Result**: Phase 2 complete Friday EOD

### Phase 3 (Week 3) - Utilities & Frontend

**Developer 1**: Treasury + Keeper
```
Day 1: CuratorBondTreasury
  - recordProtocolFee()
  - withdrawFees()
  - 5 unit tests

Day 2-3: Settlement Keeper
  - Option A: Gelato integration
  - Option B: On-chain queue
  - 5 unit tests

Day 4-5: End-to-end testing
  - Full flow: register → deposit → settle → claim
  - All new contracts working together
  - All 26 existing tests still passing
```

**Developer 2**: Frontend Integration
```
Day 1-3: Connect to new contracts
  - Registry queries
  - Factory calls
  - Pool discovery UI
  - Curator leaderboard

Day 4-5: Dashboard integration
  - Show LP shares
  - Show claimable fees
  - Show settled epochs
  - Settlement status

Day 5: Testing
  - UI functional tests
  - Integration with deployed contracts
  - End-to-end flow testing
```

**Result**: Phase 3 complete Friday EOD (MVP ready)

---

## Implementation Order (Serial)

If parallelization not possible, execute in this order:

### Week 1
1. **Day 1-2: CuratorRegistry**
   - Simplest contract
   - No dependencies
   - Gets team comfortable with new patterns
   
2. **Day 2-3: PoolRegistry**
   - Similar to CuratorRegistry
   - Also independent
   - Gets 2 registries in place
   
3. **Day 3-5: VaultFactory**
   - Depends on registries (now complete)
   - Medium complexity
   - Bridges to Phase 2

### Week 2
4. **Day 1-5: CuratorVaultShares**
   - Most complex
   - Full focus needed
   - 100+ tests required
   - Don't rush

### Week 3
5. **Day 1-2: Treasury + Keeper**
   - Simpler utilities
   - Can do in parallel with frontend
   
6. **Day 3-5: Frontend Integration**
   - Connect everything
   - End-to-end testing

---

## Dependency Checklist

### Before Phase 1 Starts
- [ ] All developers read TECHNICAL_IMPLEMENTATION_SPEC.md
- [ ] Existing Anvil deployment confirmed working
- [ ] All 26 tests passing locally
- [ ] Git branches created for each contract
- [ ] CI/CD pipeline configured

### After CuratorRegistry (Day 2)
- [ ] Registry deployed and tested
- [ ] 10 unit tests passing
- [ ] Can be called from frontend

### After PoolRegistry (Day 3)
- [ ] Pool registry deployed and tested
- [ ] 10 unit tests passing
- [ ] Integrates with CuratorRegistry

### After VaultFactory (Day 5)
- [ ] Factory deployed and tested
- [ ] 10 unit tests passing
- [ ] Creates vaults correctly
- [ ] Registers with both registries
- [ ] All Phase 1 tests passing (30+)

### After CuratorVaultShares (Day 10)
- [ ] Wrapper deployed and tested
- [ ] 30 unit tests passing
- [ ] 20 integration tests passing
- [ ] 100+ fuzzing scenarios passing
- [ ] All 26 existing tests still passing ← CRITICAL

### After Utilities (Day 12)
- [ ] Treasury deployed and tested
- [ ] Keeper deployed and tested
- [ ] 10 unit tests passing
- [ ] Fee distribution working

### After Frontend (Day 15)
- [ ] All UI pages functional
- [ ] Registry page shows curators
- [ ] Pool page shows pools
- [ ] Deposit flow complete
- [ ] Dashboard shows LP shares
- [ ] End-to-end flow tested

---

## Communication Checkpoints

### Weekly Standups
**Every Monday 10 AM**:
- Phase progress
- Blockers
- Test coverage
- Risk assessment

### Daily (15 min) Sync
**4 PM Daily**:
- What did I build today?
- What am I building tomorrow?
- Do I need help?

### Code Review Gates
**Before Merging to Main**:
- [ ] Spec compliance verified
- [ ] All tests passing (new + existing)
- [ ] No security issues
- [ ] Code review approved
- [ ] CI/CD green

---

## Risk Mitigation Timeline

### Week 1: Low Risk (Registries)
- Simple data structures
- No fund accounting
- Easy to test
- Can redesign if needed

**Action**: Implement with confidence

### Week 2: Medium Risk (Wrapper)
- Complex fund accounting
- Share math critical
- Multiple edge cases
- Hard to redesign later

**Action**: 
- Implement slowly (don't rush)
- Test extensively (100+ fuzzing)
- Code review carefully
- Get second opinion on share math

### Week 3: Low Risk (Utilities)
- Simple fee distribution
- Keeper automation optional
- Can iterate if needed

**Action**: Implement with confidence

---

## Testing Parallelization

### Unit Test Writing (Can Start Immediately)
```
Registry tests: 20 unit tests (can write Day 1)
Factory tests: 10 unit tests (can write Day 1)
Wrapper tests: 30 unit tests (can write Day 1)
Treasury tests: 5 unit tests (can write Day 1)
Keeper tests: 5 unit tests (can write Day 1)

Total: 70 unit tests (all ready before contracts built)
```

### Integration Test Writing (After Phase 1)
```
Phase 1 integration: 5 tests (after registries work)
Phase 2 integration: 20 tests (after wrapper works)
Phase 3 integration: 10 tests (after utilities work)
Multi-LP fuzzing: 100+ tests (after wrapper works)

Total: 135+ tests
```

### Test Execution Flow
```
Day 1: Write all unit tests (templates ready)
Day 2-5: Run tests as contracts implemented
Day 10: Run all Phase 1+2 together
Day 15: Run full end-to-end (all contracts)
Day 15: Fuzzing + edge case testing (100+ scenarios)
```

---

## Deployment Timeline

### Friday Week 1 (Phase 1 Complete)
```
Deploy to Anvil:
  ✓ CuratorRegistry
  ✓ VaultFactory
  ✓ PoolRegistry

Verify:
  ✓ All 30 unit tests passing
  ✓ All 5 integration tests passing
  ✓ All 26 existing tests passing
  ✓ Curator discovery working
  ✓ Vault creation working
  ✓ Pool tracking working
```

### Friday Week 2 (Phase 1+2 Complete)
```
Deploy to Anvil:
  ✓ CuratorVaultShares

Verify:
  ✓ All 30 unit tests passing
  ✓ All 20 integration tests passing
  ✓ All 100+ fuzzing tests passing
  ✓ All 26 existing tests passing
  ✓ Multi-LP deposits/withdrawals working
  ✓ Fee distribution pro-rata
  ✓ Slash distribution pro-rata
```

### Friday Week 3 (Full MVP Complete)
```
Deploy to Anvil:
  ✓ CuratorBondTreasury
  ✓ Settlement Keeper

Verify:
  ✓ All 10 unit tests passing
  ✓ All 10 unit tests passing
  ✓ All 26 existing tests passing
  ✓ Full end-to-end flow working
  ✓ All 100+ tests passing
  ✓ Ready for public testnet launch
```

---

## Blockers & Mitigation

### Potential Blocker 1: ERC4626 Complexity
**Risk**: Wrapper takes >5 days to implement  
**Mitigation**:
- Use OpenZeppelin ERC4626 implementation directly
- Don't rewrite from scratch
- Focus on wrapper's unique logic only
- **If still blocked**: Bring in second developer

### Potential Blocker 2: Share Math Precision
**Risk**: Rounding errors cause 1 wei loss  
**Mitigation**:
- Use PRBMath or similar fixed-point library
- Test with 100+ scenarios
- Run fuzzing before deployment
- **If still issues**: Add manual rounding rules

### Potential Blocker 3: Existing Tests Fail
**Risk**: New contracts break existing hook/vault  
**Mitigation**:
- Don't modify CuratorBondHook.sol
- Don't modify CuratorVault.sol core
- Wrapper is only new integration
- **If tests fail**: Revert last changes, debug in isolation

### Potential Blocker 4: Oracle Staleness During Testing
**Risk**: Settlement fails during test  
**Mitigation**:
- Use mock oracle (already on Anvil)
- Control oracle prices in tests
- Don't mock oracle for real testnet
- **If still issues**: Use 1-hour staleness window (existing)

### Potential Blocker 5: Time Runs Out
**Risk**: Can't finish Phase 3 by Friday Week 3  
**Mitigation**:
- Phase 1+2 (registries + wrapper) are MUST-HAVE
- Phase 3 (utilities + keeper) are NICE-TO-HAVE
- If time tight: Deploy MVP with manual keeper calls
- **Priority**: MVP (Phases 1+2) over polish (Phase 3)

---

## Success Metrics (Track Daily)

### Phase 1 (Week 1)
- Day 1: CuratorRegistry code complete
- Day 2: CuratorRegistry tested (10 unit tests)
- Day 3: PoolRegistry code complete
- Day 4: PoolRegistry tested (10 unit tests)
- Day 5: VaultFactory code + tests (10 unit tests)
- **Target**: 30 unit tests + 5 integration tests passing

### Phase 2 (Week 2)
- Day 6: CuratorVaultShares structure designed
- Day 7: deposit()/withdraw() implemented
- Day 8: Fee/slash distribution implemented
- Day 9: Unit tests passing (30 tests)
- Day 10: Integration tests passing (20 tests)
- Day 10: Fuzzing passing (100+ scenarios)
- **Target**: All tests passing, 0 regressions in existing tests

### Phase 3 (Week 3)
- Day 11: Treasury + Keeper implemented
- Day 12: All utility tests passing (10 tests)
- Day 13-15: Frontend integration complete
- Day 15: End-to-end testing passing
- Day 15: Ready for testnet launch
- **Target**: Full MVP, all criteria met

---

## Communication Plan

### Git Branch Strategy
```
main (locked)
├── feature/curator-registry (Day 1-2)
├── feature/pool-registry (Day 2-3)
├── feature/vault-factory (Day 3-5)
├── feature/erc4626-wrapper (Day 6-10)
├── feature/treasury (Day 11)
├── feature/settlement-keeper (Day 11)
└── feature/frontend-integration (Day 12-15)

Each branch:
  - Independent tests (don't break main)
  - Code review gate
  - Merge to main only when complete
```

### Commit Message Format
```
feat(contract): Brief description

Longer description of what changed and why.

Tests: N unit tests + M integration tests
Spec: Reference section in TECHNICAL_IMPLEMENTATION_SPEC.md
Risk: Low/Medium/High
```

### Review Checklist
```
Before merging to main:
  - [ ] Spec compliance verified
  - [ ] All new tests passing
  - [ ] All existing tests still passing
  - [ ] No security issues
  - [ ] Code review approved
  - [ ] CI/CD green
```

---

## Post-Implementation Verification

### Regression Testing
```
After merging each contract:
  ✓ Run all 26 existing tests
  ✓ Verify hook still enforces
  ✓ Verify vault still settles
  ✓ Verify oracle still prices
  ✓ No breaking changes
```

### Integration Testing
```
After Phase 1 complete:
  ✓ Create vault via factory
  ✓ Registries populated
  ✓ Curator discoverable

After Phase 2 complete:
  ✓ Multiple LPs can deposit
  ✓ Shares calculated correctly
  ✓ Settlement distributes pro-rata
  ✓ LP can claim fees/slash
  ✓ LP can withdraw

After Phase 3 complete:
  ✓ End-to-end flow working
  ✓ All components integrated
  ✓ Ready for public launch
```

---

## Document Cross-Reference

| Phase | Contract | Spec Section | Risk | Tests |
|-------|----------|---|---|---|
| 1 | CuratorRegistry | Feature 1 | 🟢 Low | 10 unit |
| 1 | VaultFactory | Feature 2 | 🟢 Low | 10 unit |
| 1 | PoolRegistry | Feature 4 | 🟢 Low | 10 unit |
| 2 | CuratorVaultShares | Feature 3 | 🟡 Medium | 30 unit + 20 integration + 100 fuzzing |
| 3 | CuratorBondTreasury | Feature 5 | 🟢 Low | 5 unit |
| 3 | Settlement Keeper | Feature 6 | 🟢 Low | 5 unit |

---

## Final Checklist Before Kickoff

**Team Preparation**
- [ ] All developers have read TECHNICAL_IMPLEMENTATION_SPEC.md
- [ ] All developers understand multi-LP accounting
- [ ] All developers can explain wrapper pattern
- [ ] All developers know existing tests must pass
- [ ] All developers have access to repo + CI/CD

**Environment Setup**
- [ ] Anvil running with existing deployment
- [ ] All 26 tests passing locally
- [ ] Forge compiler configured correctly
- [ ] Git branches created for each contract
- [ ] CI/CD pipeline green

**Kick-Off Meeting**
- [ ] Everyone on same page about design
- [ ] Timeline and milestones clear
- [ ] Risk mitigation strategies reviewed
- [ ] Communication plan understood
- [ ] Questions answered before starting

**Go/No-Go Decision**
- [ ] All above items complete: **GO**
- [ ] Any item incomplete: **WAIT** (resolve first)

---

**Timeline**: 3 weeks from kickoff to public testnet MVP  
**Team Size**: 2-3 developers (can parallelize Phase 1)  
**Risk Level**: 🟡 Medium (Phase 2 ERC4626 complexity)  
**Confidence**: 🟢 High (preserves working core)

