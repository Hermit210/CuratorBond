# CuratorBond: From Private Demo to Public Protocol

## Quick Reference: What's Missing for Public Use

---

## The 9 Critical Questions – Executive Summary

| Question | Status | Gap | Impact |
|----------|--------|-----|--------|
| 1. Multiple curators? | ❌ | Only 1 per vault (immutable) | BLOCKING |
| 2. Multiple LPs? | ❌ | Only 1 depositor per vault | BLOCKING |
| 3. See curator info? | ✅ | All public, fully queryable | ✓ Solved |
| 4. Easy deposit/withdraw? | ❌ | Hardcoded addresses required | HIGH |
| 5. Multiple pools? | 🟡 | Supported in hook; 1 per vault | MEDIUM |
| 6. Contract-enforced? | ✅ | All logic on-chain; no backdoors | ✓ Solved |
| 7. Curator disappears? | 🟡 | LP protected but epoch-locked | MEDIUM |
| 8. Admin privileges? | ✅ | None; fully decentralized | ✓ Solved |
| 9. Ready for public? | ❌ | Missing registry, factory, routing | BLOCKING |

---

## Current Architecture (Private Model)

```
┌──────────────────────────────────────────┐
│          Private CuratorBond            │
├──────────────────────────────────────────┤
│                                          │
│  User A (LP) → Vault A ← Curator B       │
│  (hardcoded)   (private)   (hardcoded)   │
│                 ↓                        │
│            PoolKey + Hook               │
│            (Uniswap v4)                 │
│                                          │
└──────────────────────────────────────────┘

Setup Process:
1. LP deploys vault with curator address
2. LP funds vault with tokens
3. Curator manages position (hook enforces mandate)
4. Epoch settlement (permissionless)
5. Fees/slash claimed

Each LP-Curator pair needs separate vault
```

---

## Required Architecture (Public Model)

```
┌─────────────────────────────────────────────────────────────┐
│          Public CuratorBond Protocol                        │
├─────────────────────────────────────────────────────────────┤
│                                                             │
│  ┌─────────────────┐  ┌──────────────┐  ┌──────────────┐  │
│  │ Curator Registry│  │ Vault Factory│  │ Pool Registry│  │
│  ├─────────────────┤  ├──────────────┤  ├──────────────┤  │
│  │ - Curator search│  │ - Deploy on  │  │ - List pools │  │
│  │ - Performance   │  │   demand     │  │ - TVL track  │  │
│  │ - Leaderboard   │  │ - Multi-LP   │  │ - Auto route │  │
│  └────────┬────────┘  └──────┬───────┘  └──────┬───────┘  │
│           │                   │                 │          │
│           └───────────────────┼─────────────────┘          │
│                               ▼                            │
│                    ┌──────────────────┐                    │
│                    │ Shared LP Vault  │                    │
│                    │ (ERC4626 or multi│                    │
│                    │  -depositor)     │                    │
│                    ├──────────────────┤                    │
│                    │ - Any LP deposits │                    │
│                    │ - Shares tracked  │                    │
│                    │ - Pro-rata fees   │                    │
│                    └────────┬─────────┘                    │
│                             ▼                              │
│                    ┌──────────────────┐                    │
│                    │ CuratorBond Hook │                    │
│                    │ (Uniswap v4)     │                    │
│                    ├──────────────────┤                    │
│                    │ - Range enforce  │                    │
│                    │ - Rebal limits   │                    │
│                    │ - Bond escrow    │                    │
│                    │ - Auto freeze    │                    │
│                    └────────┬─────────┘                    │
│                             ▼                              │
│                    ┌──────────────────┐                    │
│                    │ PoolManager      │                    │
│                    │ (Uniswap v4 Core)│                    │
│                    └──────────────────┘                    │
│                                                             │
└─────────────────────────────────────────────────────────────┘

User Onboarding:
1. Visit curator.app
2. Browse curator leaderboard
3. Click "Deposit" → Automatically get shares
4. LP funds distributed to vault
5. Settlement automatic (keeper network)
6. Fees/yield auto-claimed
```

---

## The 5 Blocking Issues for Public Launch

### 1️⃣ No Curator Discovery

**Problem**:
- Curator address must be known in advance
- No ranking, reputation, or browsing
- No way to find curators by performance

**Code**:
```solidity
// CURRENT: Hardcoded
vaultToCurator[vault] = msg.sender  // Set at registration, immutable

// MISSING: Registry
mapping(address curator => CuratorProfile) profiles;
```

**What's Needed**:
- CuratorRegistry contract
- Register as curator: `registerCurator(name, mandate)`
- List all curators: `getAllCurators()`
- Query stats: `getCuratorStats(curator)`

**Impact**: 🔴 **BLOCKING** – Can't onboard new users without this

---

### 2️⃣ No Multi-LP Support

**Problem**:
- Each LP must deploy separate vault
- One immutable `depositor` per vault
- Capital spread across N vaults instead of pooled

**Code**:
```solidity
// CURRENT: Single depositor
address public immutable depositor;  // Set once, can't change

// Current workaround: Deploy multiple vaults
Vault1(curator=A, depositor=LP1) → 10 ether
Vault2(curator=A, depositor=LP2) → 20 ether  // Same curator, 2nd vault!
Vault3(curator=A, depositor=LP3) → 15 ether
```

**What's Needed**:
- Multi-depositor vault OR ERC4626 wrapper
- Track LP shares: `mapping(address lp => uint256 shares) lpShares`
- Pro-rata distribution of fees and slash
- Example:
  ```solidity
  function deposit(uint256 amount) external {
      lpShares[msg.sender] += amount;  // Simple per-LP tracking
      totalShares += amount;
      token0.transferFrom(msg.sender, address(this), amount);
  }
  ```

**Impact**: 🔴 **BLOCKING** – Can't scale without shared vaults

---

### 3️⃣ No Vault Factory

**Problem**:
- Vault must be manually deployed for each LP-curator pair
- No automation; curator must be pre-known
- No "create vault" UX flow

**Code**:
```solidity
// CURRENT: Manual deployment
CuratorVault vault = new CuratorVault(
    poolManager,
    curator,  // Must know curator address
    depositor,
    oracle
);

// MISSING: One-click deployment
mapping(address curator => address[] vaults) curatorVaults;

function createVault(address curator, PoolKey pool) external returns (address vault) {
    vault = new CuratorVault(poolManager, curator, msg.sender, oracle);
    curatorVaults[curator].push(vault);
    return vault;
}
```

**What's Needed**:
- VaultFactory contract with `createVault(curator, pool)`
- Automatic registration with hook
- Mapping to track vaults per curator
- Frontend "Create Vault" button

**Impact**: 🔴 **BLOCKING** – UX requires this

---

### 4️⃣ No Pool Discovery/Registry

**Problem**:
- Pool ID hardcoded in `.env`
- No way to know which pools exist
- No "pool browser" in frontend

**Current**:
```
VITE_POOL_ID=0xd5976c8b080dd765213ce6e331a17d2802839baa35d56922d512604562e4b4b2
```

**What's Needed**:
```solidity
struct PoolListing {
    PoolId poolId;
    address token0;
    address token1;
    string pair;        // "ETH/USDC"
    address curator;
    uint256 tvl;
    int256 alphaAvg;    // Avg curator performance
}

function registerPool(PoolKey memory key, address curator) external;
function listPools() external view returns (PoolListing[]);
function getPoolStats(PoolId poolId) external view returns (PoolStats);
```

**What's Needed in Frontend**:
- "Available Pools" page
- Filter by curator, pair, TVL
- One-click to view curator profile + deposit

**Impact**: 🟠 **HIGH** – Users can discover but it's clunky

---

### 5️⃣ No User Onboarding

**Problem**:
- No testnet faucet
- Addresses hardcoded in code
- No guided flow: "Connect → Approve → Register → Deposit"
- MetaMask setup manual

**What's Needed**:
1. **Faucet Contract**:
   ```solidity
   function claimTestTokens() external {
       require(block.timestamp > lastClaim[msg.sender] + 1 days);
       bondToken.mint(msg.sender, 1000 ether);
       token0.mint(msg.sender, 10 ether);
       token1.mint(msg.sender, 10 ether);
   }
   ```

2. **Frontend Onboarding Flow**:
   ```
   Step 1: Connect MetaMask
   Step 2: Claim Test Tokens (faucet)
   Step 3: Select Curator (registry)
   Step 4: Approve & Deposit
   Step 5: Monitor Dashboard
   ```

3. **Tutorial/Docs**:
   - "What is CuratorBond?"
   - "How to use as LP"
   - "Risk explainer"

**Impact**: 🟠 **HIGH** – Without this, only dev-users will participate

---

## Implementation Roadmap

### Phase 1: MVP (Weeks 1-2) – Blocking Issues Only

```
Week 1:
  Mon-Tue: Curator Registry + Tests
  Wed-Thu: Vault Factory + Tests
  Fri:     Integration tests

Week 2:
  Mon-Tue: ERC4626 Wrapper (multi-LP)
  Wed-Thu: Pool Registry
  Fri:     Frontend integration + testnet deployment
```

**Contracts**:
- CuratorRegistry (new)
- VaultFactory (new)
- CuratorVaultShares (new ERC4626 wrapper)
- PoolRegistry (new)

**Tests Needed**:
- Multi-curator registration and performance tracking
- Multi-LP deposit/withdrawal and fee distribution
- Vault factory creates correct vaults
- Pool registry accuracy

**Deliverables**:
- ✅ Public testnet with registry
- ✅ Users can discover curators
- ✅ Users can create vault with curator
- ✅ Multiple LPs per vault

---

### Phase 2: Polish (Week 3) – UX & Automation

```
Week 3:
  Mon:     Protocol fee distribution
  Tue-Wed: Settlement automation (Gelato keeper)
  Thu:     Faucet + onboarding
  Fri:     Leaderboard & analytics
```

**Contracts**:
- Protocol fee logic (modify CuratorVault)
- Settlement keeper integration
- Testnet faucet

**Frontend**:
- Curator leaderboard
- Pool discovery page
- Onboarding tutorial
- One-click deposit flow

**Deliverables**:
- ✅ Curator leaderboard and stats
- ✅ Automatic epoch settlement
- ✅ Testnet faucet working
- ✅ New users can go from 0 → depositing in <5 min

---

### Phase 3: Production (Post-Testnet) – Security & Governance

- Full audit (external firm)
- Upgrade to real oracle feeds (Chainlink)
- Governance DAO for protocol upgrades
- Multi-chain deployment (Arbitrum, Optimism)

---

## Effort Estimates

| Task | Days | Risk |
|------|------|------|
| CuratorRegistry (contract + tests) | 2 | Low |
| VaultFactory (contract + tests) | 2 | Low |
| ERC4626 Wrapper (contract + tests) | 3 | **High** (fund accounting) |
| PoolRegistry (contract + tests) | 1 | Low |
| Integration tests (all together) | 2 | Medium |
| **Phase 1 Subtotal** | **10** | |
| Protocol fee split | 1 | Low |
| Settlement keeper (Gelato) | 2 | Medium |
| Testnet faucet | 1 | Low |
| Frontend leaderboard | 2 | Low |
| Frontend onboarding | 2 | Low |
| **Phase 2 Subtotal** | **8** | |
| **Total for Public MVP** | **18 days** | |
| External audit | 2-4 weeks | High |

---

## Risk Mitigation for Public Testnet

### High Risk: ERC4626 Fund Accounting
- **Risk**: Multi-LP vault breaks on complex rebalances
- **Mitigation**: 
  - Extensive fuzzing tests (500+ scenarios)
  - Staged rollout (start with 1 curator)
  - Insurance pool for first 30 days

### Medium Risk: Epoch Lock-Up
- **Risk**: If no one calls `settleEpoch()`, LP can't withdraw
- **Mitigation**:
  - Automate with Gelato keeper
  - Incentivize callers (small fee reward)
  - Emergency LP withdrawal (after 48h of expiry)

### Medium Risk: Oracle Price Manipulation
- **Risk**: Malicious oracle feed could slash incorrect curator
- **Mitigation**:
  - Price deviation check: 1% (enforced)
  - Upgrade to Chainlink for mainnet
  - Governance vote to update feeds

### Low Risk: Curator Griefing
- **Risk**: Curator hits mandate limits, blocks LP
- **Mitigation**:
  - LP can always withdraw (no forced positions)
  - Curator frozen after 1st negative epoch if severe
  - LPs choose curator freely

---

## Success Metrics for Public Testnet MVP

✅ **Go/No-Go Criteria**:

| Metric | Target | Current |
|--------|--------|---------|
| Curators discoverable | Yes | ❌ No |
| Multi-LP vaults | Yes | ❌ No (1 only) |
| Zero hardcoded addresses | Yes | ❌ 6 addresses hardcoded |
| Automated settlement | Yes | 🟡 Permissionless but manual |
| New user onboarding | <5 min | ❌ Not possible |
| Test coverage | >90% | 🟡 ~85% (core only) |

---

## Conclusion

**CuratorBond Protocol**: Smart contract core is **excellent and correct**.

**Public Readiness**: **50% complete** – All safety/economics logic works; missing **marketplace infrastructure**.

**Gap to Close**: 18 person-days (5 developers × 4 weeks part-time, or 2 developers × full 2 weeks).

**Recommendation**: 
- ✅ Launch curated testnet with whitelisted curators (Week 1)
- ✅ Open to multi-LP after Phase 2 (Week 3)
- ✅ Full public launch after audit (Month 2)

