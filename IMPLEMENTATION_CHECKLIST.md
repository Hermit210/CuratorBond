# CuratorBond Implementation Checklist

**Purpose**: Verify everything is ready before beginning development  
**Date**: November 29, 2026  
**Team**: 2-3 developers

---

## PRE-IMPLEMENTATION CHECKLIST

### Team Preparation

- [ ] **All developers have read all 5 review documents**
  - [ ] Developer 1: READ_ME_FIRST.txt, QUICK_REFERENCE.txt, REVIEW_SUMMARY.txt
  - [ ] Developer 2: PUBLIC_PROTOCOL_GAPS.md, ARCHITECTURE_REVIEW.md
  - [ ] Developer 3: TECHNICAL_IMPLEMENTATION_SPEC.md (all features)

- [ ] **All developers understand the design**
  - [ ] Can explain: Wrapper pattern vs multi-depositor redesign
  - [ ] Can explain: Why CuratorVault.sol doesn't change
  - [ ] Can explain: ERC4626 share accounting
  - [ ] Can explain: Pro-rata fee/slash distribution
  - [ ] Can explain: Permissionless settlement (LP protection)

- [ ] **All developers can run existing code**
  - [ ] Can start Anvil locally
  - [ ] Can run `forge build` without errors
  - [ ] Can run `forge test` and see all 26 tests passing
  - [ ] Understands existing test structure

- [ ] **All developers have access to resources**
  - [ ] Git repository cloned and updated
  - [ ] CI/CD pipeline configured and working
  - [ ] Forge/Foundry installed and working
  - [ ] GitHub/GitLab setup for PRs
  - [ ] Communication channels setup (Slack/Discord/Email)

### Environment Setup

- [ ] **Existing deployment working**
  - [ ] Anvil running: `anvil --chain-id 31337`
  - [ ] All tokens deployed (CBOND, TK0, TK1)
  - [ ] Hook deployed: 0x7cEA30C1042C3fd99B44D7720140a2EeAEE50a00
  - [ ] Vault deployed: 0x6dB7Dc58389b6C3dc9F17AE02A24e49693B0B373
  - [ ] Oracle deployed and working
  - [ ] All 26 tests passing: `forge test`

- [ ] **Development environment ready**
  - [ ] VSCode/IDE with Solidity extension
  - [ ] Git configured with correct user/email
  - [ ] Terminal/PowerShell ready
  - [ ] Enough disk space for artifacts
  - [ ] Network connectivity to Anvil (localhost:8545)

- [ ] **Git repository prepared**
  - [ ] `.gitignore` configured (ignores `out/`, `cache/`, etc.)
  - [ ] `main` branch protected (requires PR review)
  - [ ] CI/CD runs tests on PR creation
  - [ ] Protected against accidental pushes to main

- [ ] **Documentation ready**
  - [ ] TECHNICAL_IMPLEMENTATION_SPEC.md printed/bookmarked
  - [ ] CONTRACT_TEMPLATE.sol downloaded
  - [ ] DEPENDENCY_MAP.md printed/bookmarked
  - [ ] All 10 documents in one accessible place

### Code Review Standards

- [ ] **Understand existing code style**
  - [ ] Read CuratorBondHook.sol (understand patterns)
  - [ ] Read CuratorVault.sol (understand patterns)
  - [ ] Can identify: nonReentrant, SafeERC20, custom errors
  - [ ] Can identify: Modifier usage, event emission
  - [ ] Can identify: External vs internal functions

- [ ] **Know what NOT to change**
  - [ ] CuratorBondHook.sol is read-only
  - [ ] CuratorVault.sol core logic is read-only
  - [ ] SettlementOracle.sol is read-only
  - [ ] Existing tests cannot be broken
  - [ ] All 26 tests must pass after implementation

- [ ] **Know security requirements**
  - [ ] No reentrancy vulnerabilities (use nonReentrant)
  - [ ] No unchecked math (use SafeMath or just be careful)
  - [ ] No fund locks (LP always has exit)
  - [ ] No admin backdoors (permissionless or identity-only)
  - [ ] No token deflation issues (track before/after)

### Testing Standards

- [ ] **Unit testing prepared**
  - [ ] Understand Foundry testing syntax
  - [ ] Can run `forge test --match-contract TestName`
  - [ ] Can add new test files in `test/` directory
  - [ ] Knows where to put each test (unit vs integration)

- [ ] **Integration testing prepared**
  - [ ] Understand multi-contract testing
  - [ ] Can mock external calls (SettlementOracle, etc.)
  - [ ] Can test state transitions across contracts
  - [ ] Can test event emission

- [ ] **Fuzzing prepared**
  - [ ] Understand Foundry fuzzing syntax
  - [ ] Can write fuzz tests for share calculations
  - [ ] Can run with `forge test --fuzz-runs 1000`
  - [ ] Can interpret fuzz failures

---

## PHASE 1 CHECKLIST (Week 1)

### CuratorRegistry (Day 1-2)

**Code Preparation**:
- [ ] Create `src/CuratorRegistry.sol` from CONTRACT_TEMPLATE.sol
- [ ] Copy data structures from TECHNICAL_IMPLEMENTATION_SPEC.md, Feature 1
- [ ] Implement all functions in Feature 1 section
- [ ] Add comprehensive comments for each function
- [ ] Follow code style from existing contracts

**Testing Preparation**:
- [ ] Create `test/CuratorRegistry.t.sol`
- [ ] Write 10 unit tests (listed in Feature 1 section)
- [ ] All tests must pass with green checkmarks
- [ ] Run with existing tests: `forge test` (should pass all 36 tests: 26 existing + 10 new)

**Code Review Checklist**:
- [ ] No hardcoded addresses
- [ ] No privileged functions (or only identity-based)
- [ ] No fund transfers (registry only)
- [ ] Events emitted for all state changes
- [ ] Error messages clear (custom errors)
- [ ] Comments explain business logic
- [ ] No breaking changes to existing code

**Merge Gate**:
- [ ] `forge build` passes without warnings
- [ ] `forge test` passes (all 36 tests: 26 existing + 10 new)
- [ ] Code review approved by one other developer
- [ ] No TODO comments or incomplete code
- [ ] Ready to merge to main

### PoolRegistry (Day 2-3)

**Same checklist as CuratorRegistry**:
- [ ] Create `src/PoolRegistry.sol`
- [ ] Implement all functions from Feature 4 section
- [ ] Create `test/PoolRegistry.t.sol`
- [ ] Write 10 unit tests
- [ ] All tests pass: `forge test` (46 tests: 26 existing + 10 registry + 10 pool)
- [ ] Code review approved
- [ ] Ready to merge to main

### VaultFactory (Day 3-5)

**Code Preparation**:
- [ ] Create `src/VaultFactory.sol`
- [ ] Implement all functions from Feature 2 section
- [ ] VaultFactory calls CuratorRegistry (now available)
- [ ] VaultFactory calls PoolRegistry (now available)
- [ ] VaultFactory deploys CuratorVaultShares (not yet implemented)
  - [ ] Add empty CuratorVaultShares interface for now
  - [ ] Or use proxy pattern to defer deployment

**Testing Preparation**:
- [ ] Create `test/VaultFactory.t.sol`
- [ ] Write 10 unit tests
- [ ] Test integration with both registries
- [ ] All tests pass: `forge test` (56 tests)

**Phase 1 Completion**:
- [ ] All 3 registries deployed and tested
- [ ] All 30 unit tests passing
- [ ] All 5 integration tests passing
- [ ] All 26 existing tests still passing
- [ ] Ready to merge Phase 1 to main
- [ ] **Status**: 🟢 Phase 1 Complete (Friday EOD)

---

## PHASE 2 CHECKLIST (Week 2)

### CuratorVaultShares (Day 6-10) - CRITICAL PATH

**Code Preparation**:
- [ ] Create `src/CuratorVaultShares.sol`
- [ ] Extend ERC4626 from OpenZeppelin (don't implement from scratch)
- [ ] Import existing CuratorVault (now will be wrapped)
- [ ] Implement data structures from Feature 3 section
- [ ] Implement all functions from Feature 3 section

**Function Implementation Order**:
1. [ ] Data structures & state variables
2. [ ] Constructor
3. [ ] `deposit()` - critical function
4. [ ] `withdraw()` - critical function
5. [ ] `curatorDepositToUnderlying()` - bridges to vault
6. [ ] `distributeFeesAndSlash()` - pro-rata logic
7. [ ] `claimRewards()` - LP reward claiming
8. [ ] View functions (getters)

**Testing Preparation - COMPREHENSIVE**:

**Unit Tests (30 tests)**:
- [ ] `testDeposit` - basic deposit works
- [ ] `testDepositMultipleLP` - two LPs deposit
- [ ] `testDepositProRataShares` - shares calculated correctly
- [ ] `testDepositValueInUSD` - USD valuation works
- [ ] `testWithdraw` - basic withdrawal works
- [ ] `testWithdrawProRata` - withdrawal pro-rata correct
- [ ] `testWithdrawOnlyOwn` - LP cannot withdraw others' funds
- [ ] `testWithdrawLockPeriod` - lock period enforced
- [ ] `testDepositToUnderlying` - curator deposit trigger works
- [ ] `testFeeDistribution` - fees split pro-rata
- [ ] `testSlashDistribution` - slash split pro-rata
- [ ] `testClaimRewards` - LP can claim their rewards
- [ ] `testMultipleDepositsMultipleWithdrawals` - complex flow
- [ ] `testShareMathPrecision` - no rounding errors
- [ ] ... (15+ more from Feature 3 section)

**Integration Tests (20 tests)**:
- [ ] `testDepositThenSettlement` - full flow
- [ ] `testMultipleLPsEndToEnd` - multi-LP lifecycle
- [ ] `testCuratorDisappears` - LP still protected
- [ ] `testFailedSettlement` - retry works
- [ ] ... (16+ more from Feature 3 section)

**Fuzzing (100+ scenarios)**:
- [ ] `testFuzzDeposits` - random deposit amounts
- [ ] `testFuzzWithdrawals` - random withdrawal amounts
- [ ] `testFuzzSettlementOrder` - random settlement timing
- [ ] `testFuzzMultipleLPs` - N random LPs
- [ ] ... (many more scenarios)

**All Tests Must Pass**:
- [ ] `forge test --match-contract CuratorVaultShares` (50 tests pass)
- [ ] `forge test` (all 106 tests pass: 26 existing + 30 registry + 10 factory + 50 wrapper)
- [ ] `forge test --fuzz-runs 1000` (fuzzing completes without failure)

**Security Review - CRITICAL**:
- [ ] No LP can withdraw another LP's funds (audit critical)
- [ ] Share math has no rounding errors (audit critical)
- [ ] Settlement distributes correctly (audit critical)
- [ ] Reentrancy protected (nonReentrant guards)
- [ ] Token transfer safe (track before/after)
- [ ] Underlying vault not modified (only wrapped)
- [ ] All existing tests still pass (backward compatible)

**Code Review Checklist**:
- [ ] Uses OpenZeppelin ERC4626 (don't rewrite)
- [ ] All functions match Feature 3 specification
- [ ] Share calculation uses fixed-point math
- [ ] Pro-rata distribution is transparent
- [ ] Edge cases handled (disappeared curator, failed settlement, emergency withdrawal)
- [ ] Comments explain complex logic
- [ ] No breaking changes to CuratorVault
- [ ] All 26 existing tests still passing

**Merge Gate - STRICT**:
- [ ] `forge build` passes without warnings
- [ ] All 106 tests passing (26 + 30 + 10 + 50)
- [ ] All 1000 fuzzing runs pass
- [ ] Code review approved by TWO developers (not one)
- [ ] No fund accounting bugs
- [ ] Ready to merge to main

**Phase 2 Completion**:
- [ ] ERC4626 wrapper fully functional
- [ ] Multi-LP support working
- [ ] Share tracking verified
- [ ] Pro-rata settlement tested
- [ ] All 106 tests passing
- [ ] Ready to merge Phase 2 to main
- [ ] **Status**: 🟢 Phase 2 Complete (Friday EOD)

---

## PHASE 3 CHECKLIST (Week 3)

### CuratorBondTreasury (Day 11)

**Code Preparation**:
- [ ] Create `src/CuratorBondTreasury.sol`
- [ ] Implement functions from Feature 5 section
- [ ] Add `recordProtocolFee()` function
- [ ] Add `withdrawFees()` function

**Testing**:
- [ ] Create `test/CuratorBondTreasury.t.sol`
- [ ] Write 5 unit tests
- [ ] All tests pass

**Merge Gate**:
- [ ] `forge build` passes
- [ ] `forge test` passes (all 111 tests)
- [ ] Code review approved
- [ ] Ready to merge

### Settlement Keeper (Day 11-12)

**Code Preparation (Choose Option)**:

**Option A: Gelato Integration**:
- [ ] Research Gelato Automation API
- [ ] Implement keeper contract for Gelato
- [ ] Deploy on Anvil (or use mock)
- [ ] Test automatic settlement calls

**Option B: On-Chain Queue**:
- [ ] Create `src/SettlementQueue.sol`
- [ ] Implement functions from Feature 6 section
- [ ] Add `queueSettlement()` function
- [ ] Add `executeSettlement()` function
- [ ] Test queue logic

**Testing**:
- [ ] Create `test/SettlementKeeper.t.sol`
- [ ] Write 5 unit tests
- [ ] All tests pass

**Merge Gate**:
- [ ] `forge build` passes
- [ ] `forge test` passes (all 116 tests)
- [ ] Code review approved
- [ ] Ready to merge

### Frontend Integration (Day 12-15)

**Connect to CuratorRegistry**:
- [ ] Add registry queries to frontend
- [ ] Display all curators
- [ ] Show curator stats (alpha, bond, vaults)
- [ ] Sort by performance

**Connect to VaultFactory**:
- [ ] Add "Create Vault" button
- [ ] Call factory from UI
- [ ] Show vault created event
- [ ] Update registry page

**Connect to PoolRegistry**:
- [ ] Add "Available Pools" page
- [ ] List all pools
- [ ] Show TVL and curators per pool
- [ ] Filter by pair, curator, TVL

**Connect to CuratorVaultShares**:
- [ ] Add "Deposit" flow
- [ ] Show LP shares
- [ ] Show claimable fees
- [ ] Show settled epochs
- [ ] Add "Withdraw" flow
- [ ] Add "Claim Rewards" button

**Dashboard Updates**:
- [ ] Show current LP shares
- [ ] Show estimated fees (pending settlement)
- [ ] Show claimed fees (historical)
- [ ] Show curator bond status
- [ ] Show epoch timer (time until settlement)

**Testing**:
- [ ] All UI pages load without errors
- [ ] All contract calls work
- [ ] All transactions succeed
- [ ] Error messages display correctly
- [ ] Loading states show properly
- [ ] End-to-end flow works (register → deposit → settle → claim)

### End-to-End Testing (Day 13-15)

**Full Flow Test (From Start to Finish)**:
1. [ ] Alice registers as curator
2. [ ] Bob creates vault for Alice on Pool X
3. [ ] Alice approves bond with hook
4. [ ] Charlie deposits into wrapper
5. [ ] David deposits into wrapper
6. [ ] Alice triggers deposit to underlying (adds liquidity)
7. [ ] Alice manages position (rebalances)
8. [ ] Epoch expires
9. [ ] Eve (random person) calls settleEpoch()
10. [ ] Fees and slash distributed pro-rata
11. [ ] Charlie claims their fees + slash
12. [ ] David claims their fees + slash
13. [ ] Charlie withdraws their tokens
14. [ ] David withdraws their tokens

**All Steps Must Work**:
- [ ] No errors or reverts
- [ ] Events emitted correctly
- [ ] State updated correctly
- [ ] Gas usage reasonable
- [ ] UI reflects all changes

### Phase 3 Completion

- [ ] All utilities deployed and tested
- [ ] Frontend fully integrated
- [ ] All 120+ tests passing
- [ ] All 26 existing tests passing
- [ ] End-to-end flow verified
- [ ] Ready for public testnet launch
- [ ] **Status**: 🟢 Phase 3 Complete (Friday EOD)

---

## POST-IMPLEMENTATION VERIFICATION

### Regression Testing

After merging each phase:

- [ ] `forge test` (run all tests)
- [ ] All existing 26 tests pass
- [ ] All new tests pass
- [ ] No new warnings
- [ ] No gas regressions (compile size similar)

### Security Review

After Phase 2 (wrapper - most critical):

- [ ] LP cannot withdraw another LP's funds (verify code)
- [ ] Share math has no rounding errors (verify math)
- [ ] Pro-rata settlement is transparent (verify distribution)
- [ ] Reentrancy protected (verify guards)
- [ ] Token transfers safe (verify accounting)

### Documentation Check

After all phases complete:

- [ ] README.md updated with new contracts
- [ ] DEPLOYMENT_INSTRUCTIONS.md updated
- [ ] All contracts have comprehensive comments
- [ ] No TODO comments in code
- [ ] All functions documented (natspec)

### Performance Check

After all phases complete:

- [ ] Deploy all contracts on Anvil
- [ ] Gas usage acceptable for testnet
- [ ] No infinite loops or stack overflow
- [ ] Settlement completes in reasonable time
- [ ] No memory leaks (long-running operations)

---

## FINAL GO/NO-GO DECISION

### All Systems Go ✅
- [ ] All 3 phases complete
- [ ] All 120+ tests passing
- [ ] All 26 existing tests passing
- [ ] No critical bugs found
- [ ] Security review passed
- [ ] Team confident in deployment
- [ ] **Decision**: 🟢 DEPLOY TO PUBLIC TESTNET

### Issues Found 🚨
- [ ] Document issues and blockers
- [ ] Prioritize by severity
- [ ] Fix critical issues before testnet
- [ ] Re-test before retry
- [ ] **Decision**: ⏸️ HOLD (fix and retry)

---

## DEVELOPER SIGN-OFF

**Developer 1 Name**: ________________  
**Signature**: ________________  
**Date**: ________________  

**Developer 2 Name**: ________________  
**Signature**: ________________  
**Date**: ________________  

**Developer 3 Name** (if applicable): ________________  
**Signature**: ________________  
**Date**: ________________  

**Code Review Lead Approval**: ________________  
**Date**: ________________  

**Project Lead Approval**: ________________  
**Date**: ________________  

---

## IMPLEMENTATION NOTES

### Common Mistakes to Avoid

- ❌ Modifying CuratorBondHook.sol (don't do it)
- ❌ Modifying CuratorVault.sol core (don't do it)
- ❌ Skipping tests (write them first, TDD)
- ❌ Not checking for rounding errors (use fixed-point math)
- ❌ Not testing multi-LP scenarios (most critical)
- ❌ Not running all 26 existing tests (must pass)
- ❌ Not using nonReentrant (required for fund transfers)
- ❌ Not using SafeERC20 (required for token transfers)
- ❌ Hardcoding addresses (make them discoverable)
- ❌ Forgetting to emit events (required for transparency)

### Best Practices to Follow

- ✅ Read spec before coding
- ✅ Write tests first (TDD)
- ✅ Use CONTRACT_TEMPLATE.sol as starting point
- ✅ Follow existing code style
- ✅ Emit events for all state changes
- ✅ Validate all inputs
- ✅ Use custom errors (not require strings)
- ✅ Comment complex logic
- ✅ Test edge cases thoroughly
- ✅ Run full test suite after each change
- ✅ Get code review from second developer
- ✅ Verify all 26 existing tests still pass

### Support & Help

**Questions about spec**?
- Read TECHNICAL_IMPLEMENTATION_SPEC.md, Feature section
- Check edge cases section
- Look at test requirements

**Code not working**?
- Check CONTRACT_TEMPLATE.sol patterns
- Compare with CuratorBondHook.sol / CuratorVault.sol
- Run `forge build` to find syntax errors
- Run individual test: `forge test --match-test testName`

**Tests failing**?
- Read test error message carefully
- Check state: is contract in expected state?
- Check events: are they emitted?
- Check balances: before/after correct?
- Run with verbose: `forge test -vv`

**Security concerns**?
- Check nonReentrant guards
- Check token transfer tracking
- Check access control (who can call)
- Check state invariants (what should never change)

---

**Timeline**: 3 weeks (Mon-Fri × 3)  
**Team Size**: 2-3 developers  
**Expected Outcome**: Public testnet MVP ready  
**Risk Level**: 🟡 Medium (Phase 2 ERC4626 complexity)  

**You are ready to begin implementation when ALL checkboxes above are ✅**

