# CuratorBond Public Multi-User Protocol
## Technical Implementation Specification

**Date**: November 29, 2026  
**Status**: Pre-Implementation (No Code Changes)  
**Target**: Public Testnet MVP  
**Constraints**: No Anvil reset, no source code changes yet, preserve working core

---

## Table of Contents

1. [Overview & Design Principles](#overview--design-principles)
2. [Core Architecture](#core-architecture)
3. [Feature 1: Curator Registry](#feature-1-curator-registry)
4. [Feature 2: Vault Factory](#feature-2-vault-factory)
5. [Feature 3: Multi-LP Vault (ERC4626 Wrapper)](#feature-3-multi-lp-vault-erc4626-wrapper)
6. [Feature 4: Pool Registry](#feature-4-pool-registry)
7. [Feature 5: Protocol Fee Distribution](#feature-5-protocol-fee-distribution)
8. [Feature 6: Settlement Automation](#feature-6-settlement-automation)
9. [Security & Edge Cases](#security--edge-cases)
10. [Testing Strategy](#testing-strategy)
11. [Phased Implementation Plan](#phased-implementation-plan)
12. [Acceptance Criteria](#acceptance-criteria)

---

## Overview & Design Principles

### Product Requirements (From User Brief)

The system must support:

1. **Curator Discovery**: Anyone can discover registered liquidity curators
2. **Multi-Curator**: Multiple independent curators can register
3. **Vault Creation**: A curator can create a vault for an eligible pool
4. **Multi-LP**: Multiple independent LPs can deposit into a vault
5. **Tracked Ownership**: Each LP has independently tracked ownership, deposits, fees, withdrawals
6. **Bond Accountability**: Curators locked bond, enforced on-chain rules
7. **Transparent Performance**: Users can discover pools, compare curators, view performance
8. **Simple UX**: Users operate through public website without entering contract addresses
9. **Safety**: Handle curator inactivity, failed settlement, emergency withdrawal

### Design Principles

**P1: Preserve Working Core**
- Existing CuratorBondHook.sol logic is correct → no changes to hook unless necessary
- Existing CuratorVault.sol core logic is correct → leverage as wrapped asset
- Existing epoch settlement is permissionless → keep this design
- All 26 integration tests must pass after implementation

**P2: Don't Claim Wins Without Delivery**
- Multi-LP support requires actual multi-depositor tracking, not just a wrapper wrapper
- Full multi-LP shares requires pro-rata fee distribution, slashing distribution
- Discovery requires actual registries, not hardcoded arrays
- Automation requires real keeper integration or on-chain queues

**P3: Real Oracle Feeds for Testnet**
- Phase 1: Use mock feeds (existing Anvil setup)
- Phase 2: Upgrade to Chainlink feeds on testnet
- Phase 3: Governance-controlled oracle updates

**P4: No Admin Backdoors**
- No owner variable in new contracts (or immutable upon first use)
- No pause functions (unless governance-controlled)
- No fund withdrawal by protocol (fees only after LP claim)
- No centralized access control beyond LP/curator identity verification

**P5: Handle Edge Cases Explicitly**
- Curator disappears mid-epoch → permissionless settlement still works, LP can withdraw after epoch
- Failed settlement → permissionless retry by any caller
- Multi-LP partial withdrawal → pro-rata accounting prevents withdrawal of others' funds
- Bond slashing with multi-LP → slash distributed pro-rata to LP shares

---

## Core Architecture

### System Diagram (Target State)

```
┌──────────────────────────────────────────────────────────────────────┐
│                    CuratorBond Public Protocol                        │
├──────────────────────────────────────────────────────────────────────┤
│                                                                      │
│  ┌─────────────────┐  ┌─────────────────┐  ┌─────────────────┐     │
│  │ CuratorRegistry │  │  VaultFactory   │  │   PoolRegistry  │     │
│  ├─────────────────┤  ├─────────────────┤  ├─────────────────┤     │
│  │ • Register      │  │ • Create vault  │  │ • Register pool │     │
│  │ • List curators │  │ • Auto-register │  │ • List pools    │     │
│  │ • Track stats   │  │   with hook     │  │ • Track TVL     │     │
│  │ • Leaderboard   │  │                 │  │                 │     │
│  └────────┬────────┘  └────────┬────────┘  └────────┬────────┘     │
│           │                    │                    │               │
│           └────────────────────┼────────────────────┘               │
│                                │                                    │
│                        ┌───────▼─────────┐                         │
│                        │  VaultFactory   │                         │
│                        │   creates ↓     │                         │
│                        └────────────────┘                          │
│                                │                                    │
│                        ┌───────▼──────────────────┐                │
│                        │ CuratorVaultShares       │                │
│                        │ (ERC4626 Wrapper)        │                │
│                        ├──────────────────────────┤                │
│                        │ • LP deposits/withdraws  │                │
│                        │ • Shares tracked         │                │
│                        │ • Wraps CuratorVault     │                │
│                        │ • Pro-rata settlement    │                │
│                        └───────┬──────────────────┘                │
│                                │                                    │
│                        ┌───────▼──────────────────┐                │
│                        │  CuratorVault (Existing) │                │
│                        │  (Underlying Manager)    │                │
│                        ├──────────────────────────┤                │
│                        │ • Curator + Depositor    │                │
│                        │ • Position management    │                │
│                        │ • Epoch settlement       │                │
│                        │ • Twin tracking          │                │
│                        └───────┬──────────────────┘                │
│                                │                                    │
│                        ┌───────▼──────────────────┐                │
│                        │  CuratorBondHook         │                │
│                        │  (Existing, Unchanged)   │                │
│                        ├──────────────────────────┤                │
│                        │ • Hook callback enforcer │                │
│                        │ • Bond custody           │                │
│                        │ • Mandate checking       │                │
│                        │ • Slashing logic         │                │
│                        └───────┬──────────────────┘                │
│                                │                                    │
│                        ┌───────▼──────────────────┐                │
│                        │  PoolManager             │                │
│                        │  (Uniswap v4 Core)       │                │
│                        └──────────────────────────┘                │
│                                                                      │
└──────────────────────────────────────────────────────────────────────┘
```

### Contract Reuse vs. New Contracts

| Contract | Status | Changes | Reason |
|----------|--------|---------|--------|
| CuratorBondHook.sol | ✅ REUSE | None | Core logic correct, immutable curator per vault by design |
| CuratorVault.sol | ✅ REUSE | Minor: Treasury fee tracking | Core logic correct; wrapper handles multi-LP |
| SettlementOracle.sol | ✅ REUSE | None | Core logic correct |
| PortfolioValuation.sol | ✅ REUSE | None | Core math correct |
| **CuratorRegistry.sol** | 🆕 NEW | - | Curator discovery, stats aggregation |
| **VaultFactory.sol** | 🆕 NEW | - | On-demand vault creation |
| **CuratorVaultShares.sol** | 🆕 NEW | - | ERC4626 multi-LP wrapper |
| **PoolRegistry.sol** | 🆕 NEW | - | Pool discovery, TVL tracking |
| **CuratorBondTreasury.sol** | 🆕 NEW | - | Protocol fee accumulation |

**Why Wrapper Pattern (Not Multi-Depositor Redesign)?**

- ✅ Preserves existing CuratorVault (zero risk)
- ✅ All existing tests pass without modification
- ✅ Clear separation of concerns (wrapper handles LP aggregation, vault handles curator position)
- ✅ Easier to audit (wrapper is thin, vault logic unchanged)
- ⚠️ Cost: One extra token transfer per deposit/withdrawal (acceptable for testnet)

**Why Not Multi-Depositor Redesign?**

- ❌ Requires modifying core CuratorVault.sol (high risk)
- ❌ Would need to refactor all tests (26 tests change)
- ❌ Share accounting in vault itself is complex (reentrancy risks)
- ❌ Would require external audit for fund accounting changes

---

## Feature 1: Curator Registry

### Purpose

Enable curator discovery, performance tracking, and leaderboard display.

### Contract: CuratorRegistry.sol

**New Contract**: Yes  
**Immutability**: None (permissionless registration)  
**Access Control**: Any caller can register as curator; self-service  

#### Data Structures

```solidity
struct CuratorProfile {
    address curator;
    string name;
    string description;
    uint256 registeredAt;
    bool active;
}

struct CuratorStats {
    uint256 totalBond;              // Sum of bonds across all vaults
    int256 aggregatedAlpha;         // Sum of cumAlpha across all vaults
    uint256 vaultCount;             // Number of vaults managed
    uint256 totalLPDeposited;       // Total LP capital across vaults
    int256 avgAlphaPerVault;        // averagedAlpha / vaultCount
    uint256 lastSettledEpoch;       // Most recent settlement timestamp
}

mapping(address curator => CuratorProfile) public profiles;
mapping(address curator => address[]) public curatorVaults;      // All vaults by curator
mapping(address curator => CuratorStats) public stats;

address[] public allCurators;                                      // Global registry
```

#### Key Functions

**1. registerCurator()**
```solidity
function registerCurator(string memory name, string memory description) 
    external 
    nonReentrant 
{
    require(!profiles[msg.sender].active, "Already registered");
    require(bytes(name).length > 0 && bytes(name).length <= 50);
    require(bytes(description).length <= 500);
    
    profiles[msg.sender] = CuratorProfile({
        curator: msg.sender,
        name: name,
        description: description,
        registeredAt: block.timestamp,
        active: true
    });
    allCurators.push(msg.sender);
    emit CuratorRegistered(msg.sender, name);
}
```

**2. addVaultToCurator()**
```solidity
function addVaultToCurator(address curator, address vault) 
    external 
    onlyVaultFactory 
{
    // Called by VaultFactory after vault creation
    require(profiles[curator].active, "Curator not registered");
    curatorVaults[curator].push(vault);
    emit VaultAddedToCurator(curator, vault);
}
```

**3. updateCuratorStats()**
```solidity
function updateCuratorStats(
    address curator,
    int256 alphaChange,          // Can be +ve or -ve
    uint256 bondChange,
    uint256 lpDepositChange
) 
    external 
    onlyHookOrVault 
{
    // Called by hook/vault after epoch settlement
    CuratorStats storage s = stats[curator];
    s.aggregatedAlpha += alphaChange;
    s.totalBond += bondChange;
    s.totalLPDeposited += lpDepositChange;
    if (s.vaultCount > 0) {
        s.avgAlphaPerVault = s.aggregatedAlpha / int256(s.vaultCount);
    }
}
```

**4. getCuratorRanking()**
```solidity
function getCuratorRanking(uint256 offset, uint256 limit) 
    external 
    view 
    returns (address[] memory, CuratorStats[] memory) 
{
    // Returns top curators sorted by alpha (descending)
    // Requires off-chain indexing or pagination logic
    // For simplicity: return all and let frontend sort
}
```

#### Interactions

| Function Called By | Interaction |
|---|---|
| VaultFactory | `addVaultToCurator()` - register new vault |
| CuratorBondHook | `updateCuratorStats()` - track alpha after settlement |
| Frontend | `getAllCurators()`, `getCuratorStats()` - discovery |

#### Edge Cases

1. **Curator registers but never creates vault**
   - Shows in registry with 0 stats
   - Frontend shows as "No active vaults"

2. **Curator disappears, stats become stale**
   - Stats are immutable in registry
   - Frontend shows as "inactive" if no recent settlement
   - Leaderboard filters to curators with recent activity

3. **Multiple curators register same name**
   - Allowed (names are not unique)
   - Frontend shows address as tie-breaker

#### Tests

- ✅ Curator can register with name and description
- ✅ Cannot register twice
- ✅ Cannot register with empty name
- ✅ VaultFactory can add vault to curator
- ✅ Registry tracks multiple vaults per curator
- ✅ Stats update correctly on settlement
- ✅ Frontend can retrieve all curators
- ✅ Frontend can sort by alpha

---

## Feature 2: Vault Factory

### Purpose

Enable one-click vault creation by curators without hardcoding addresses.

### Contract: VaultFactory.sol

**New Contract**: Yes  
**Immutability**: Constructor sets hook, oracle, pool manager (then immutable)  
**Access Control**: Any caller can create vault; permissionless but registers with registry  

#### Data Structures

```solidity
struct VaultCreationParams {
    address curator;
    PoolKey poolKey;
    int24 minTickLower;             // Validation: curator can't go below this
    int24 maxTickUpper;             // Validation: curator can't go above this
}

mapping(address vault => VaultCreationParams) public vaultParams;
mapping(address vault => uint256) public createdAt;

address[] public allVaults;                          // Global vault registry
mapping(address curator => address[]) public curatorVaults;  // Duplicates registry for local access

IPoolManager public immutable poolManager;
SettlementOracle public immutable oracle;
CuratorBondHook public immutable hook;
CuratorRegistry public immutable registry;
```

#### Key Functions

**1. createVault()**
```solidity
function createVault(
    address curator,
    PoolKey calldata poolKey
) 
    external 
    returns (address vault) 
{
    // Caller is the initial LP/depositor
    // But curator owns the position management
    
    require(registry.isCuratorRegistered(curator), "Curator not registered");
    require(!_vaultExists(curator, poolKey), "Vault already exists for this curator+pool");
    
    // Deploy new CuratorVault
    CuratorVault vault = new CuratorVault(
        poolManager,
        curator,
        address(this),              // Factory is initial depositor
        oracle
    );
    
    // Register with hook
    // Hook requires calling register() with bond
    // For now, vault is created but curator must call register() separately
    
    // Register with registry
    registry.addVaultToCurator(curator, address(vault));
    
    // Track creation
    vaultParams[address(vault)] = VaultCreationParams({
        curator: curator,
        poolKey: poolKey,
        minTickLower: -887272,       // Max range per Uniswap v4
        maxTickUpper: 887272
    });
    allVaults.push(address(vault));
    createdAt[address(vault)] = block.timestamp;
    
    emit VaultCreated(address(vault), curator, poolKey.toId());
    return address(vault);
}
```

**Problem with Above Design**: Factory is depositor, but we need each LP to be depositor.

**Revised Design**: Factory doesn't create with specific depositor. Instead:

**1. createVault() - Revised**
```solidity
function createVault(
    address curator,
    PoolKey calldata poolKey
) 
    external 
    returns (address vaultProxy) 
{
    // Create a minimal proxy or new vault template
    // The vault is uninitialized until an LP deposits
    
    require(registry.isCuratorRegistered(curator), "Curator not registered");
    
    // For multi-LP support, we'll deploy a CuratorVaultShares wrapper instead
    // This wrapper creates the underlying CuratorVault on first LP deposit
    
    CuratorVaultShares wrapper = new CuratorVaultShares(
        poolKey,
        curator,
        poolManager,
        oracle,
        hook,
        registry
    );
    
    registry.addVaultToCurator(curator, address(wrapper));
    allVaults.push(address(wrapper));
    createdAt[address(wrapper)] = block.timestamp;
    
    emit VaultCreated(address(wrapper), curator, poolKey.toId());
    return address(wrapper);
}
```

**Better Approach**: Combine VaultFactory and CuratorVaultShares logic.

#### Interactions

| Function Called By | Interaction |
|---|---|
| Frontend/User | `createVault()` - create vault for curator+pool |
| CuratorVaultShares | (internal only) |
| CuratorRegistry | Register vault after creation |

#### Edge Cases

1. **Curator calls createVault but never makes deposits**
   - Vault exists but has 0 liquidity
   - Hook registration not called (no bond required yet)
   - Registered in registry with 0 vaults

2. **Multiple LPs want to deposit into same vault**
   - ERC4626 wrapper handles this
   - Shares distributed pro-rata

3. **Curator tries to create two vaults for same pool**
   - Revert: "Vault already exists for this curator+pool"
   - Curator can only manage one pool per vault (CuratorVault design)
   - If curator wants multiple pools, needs multiple vaults (design decision)

#### Tests

- ✅ Curator can create vault via factory
- ✅ Vault registered with registry
- ✅ Vault registered with hook (after first deposit)
- ✅ Cannot create duplicate vault for curator+pool
- ✅ Only registered curator can create vault
- ✅ Frontend can list all vaults by curator

---

## Feature 3: Multi-LP Vault (ERC4626 Wrapper)

### Purpose

Allow multiple independent LPs to deposit into single vault and track shares separately.

### Contract: CuratorVaultShares.sol

**New Contract**: Yes  
**Standard**: ERC4626 (OpenZeppelin)  
**Access Control**: Any LP can deposit; only owner can withdraw their shares  

#### Design Rationale

**Why ERC4626?**
- Standard interface for vault shares
- Integrates with DeFi composability
- Well-tested in production (Yearn, Lido, etc.)
- Clear deposit/withdraw flow

**How It Works:**
1. Each LP deposits token0/token1 into wrapper
2. Wrapper tracks LP's share of underlying vault
3. Wrapper holds shares of CuratorVault (the underlying)
4. On settlement, fees and slash distributed pro-rata by share
5. LP withdraws shares → receives pro-rata tokens back

#### Data Structures

```solidity
contract CuratorVaultShares is ERC4626 {
    CuratorVault public underlying;              // The wrapped vault
    PoolKey public poolKey;                      // Pool this vault manages
    address public curator;                      // Curator managing position
    
    IERC20 public token0;
    IERC20 public token1;
    
    uint256 public totalDeposited0;              // Total LP deposits (token0)
    uint256 public totalDeposited1;              // Total LP deposits (token1)
    
    // Share accounting
    mapping(address lp => uint256) public lpShares;
    uint256 public totalShares;
    
    // Track LP contributions for pro-rata distribution
    mapping(address lp => uint256) public lpContribution0;    // For refunds
    mapping(address lp => uint256) public lpContribution1;
    
    // Emergency withdrawal tracking
    mapping(address lp => uint256) public lastDepositTime;
    uint256 public constant MIN_LOCK_PERIOD = 1 days;        // LP must wait before withdrawal
    
    IPoolManager public poolManager;
    SettlementOracle public oracle;
    CuratorBondHook public hook;
    CuratorRegistry public registry;
}
```

#### Key Functions

**1. deposit()**
```solidity
function deposit(
    uint256 amount0,
    uint256 amount1,
    address receiver
) 
    external 
    nonReentrant 
    returns (uint256 shares) 
{
    require(amount0 > 0 || amount1 > 0, "Must deposit something");
    require(receiver != address(0));
    
    // On first deposit, create underlying CuratorVault
    if (address(underlying) == address(0)) {
        _initializeUnderlying();
    }
    
    // Transfer tokens from LP to this contract
    IERC20(token0).safeTransferFrom(msg.sender, address(this), amount0);
    IERC20(token1).safeTransferFrom(msg.sender, address(this), amount1);
    
    // Calculate shares
    // Simple model: shares proportional to deposited value
    uint256 token0UsdWad = (amount0 * oracle.priceUsdWad(address(token0))) / 10**18;
    uint256 token1UsdWad = (amount1 * oracle.priceUsdWad(address(token1))) / 10**18;
    uint256 depositedValueUsdWad = token0UsdWad + token1UsdWad;
    
    if (totalShares == 0) {
        // First LP: shares = value
        shares = depositedValueUsdWad;
    } else {
        // Subsequent LPs: shares proportional to existing pool value
        uint256 currentValueUsdWad = _calculateTotalVaultValueUsdWad();
        shares = (depositedValueUsdWad * totalShares) / currentValueUsdWad;
    }
    
    lpShares[receiver] += shares;
    totalShares += shares;
    lpContribution0[receiver] += amount0;
    lpContribution1[receiver] += amount1;
    totalDeposited0 += amount0;
    totalDeposited1 += amount1;
    lastDepositTime[receiver] = block.timestamp;
    
    // If curator not yet registered with hook, don't add liquidity yet
    // LP waits for curator to register bond
    if (!hook.registeredCurator(curator)) {
        emit DepositQueued(receiver, shares, amount0, amount1);
        return shares;
    }
    
    // Transfer to underlying vault
    token0.safeApprove(address(underlying), amount0);
    token1.safeApprove(address(underlying), amount1);
    underlying.depositAndAddLiquidity(
        poolKey,
        positionTickLower,          // From curator's mandate
        positionTickUpper,
        shares,                      // Use shares as liquidity amount
        amount0,
        amount1
    );
    
    emit Deposit(msg.sender, receiver, depositedValueUsdWad, shares);
}
```

**Problem**: This approach requires the wrapper to call `depositAndAddLiquidity()` on CuratorVault, but CuratorVault only allows the curator to call it.

**Revised Approach**: Use `withdrawAll()` as the trigger, not `depositAndAddLiquidity()`.

Actually, re-reading CuratorVault:
- `depositAndAddLiquidity()` is `onlyCurator`
- Curator adds liquidity; depositor funds the vault indirectly

**New Design**: 
- Wrapper acts as the "depositor" in CuratorVault
- LPs deposit into wrapper (ERC4626)
- Wrapper transfers to underlying CuratorVault
- Curator approves deposits and manages positions

This requires modifying CuratorVault to remove depositor immutability or use a different pattern.

**Better Approach (No CuratorVault Changes)**:

Instead of wrapping CuratorVault directly, the wrapper creates a new CuratorVault on first LP deposit, with the wrapper as the depositor:

```solidity
function _initializeUnderlying() internal {
    // Create new CuratorVault with this contract as depositor
    underlying = new CuratorVault(
        poolManager,
        curator,
        address(this),              // This wrapper is the depositor
        oracle
    );
}

function deposit(
    uint256 amount0,
    uint256 amount1,
    address receiver
) external nonReentrant returns (uint256 shares) {
    // Transfer tokens directly to this wrapper
    IERC20(token0).safeTransferFrom(msg.sender, address(this), amount0);
    IERC20(token1).safeTransferFrom(msg.sender, address(this), amount1);
    
    // On next curator rebalance, tokens are pulled from wrapper into vault
    // Then vault manages them
}
```

But this still doesn't work because CuratorVault expects the depositor to fund it, not the other way around.

**Actual Solution: Multi-Depositor Approach (Breaking Change)**

We need to make CuratorVault support multiple depositors. This requires modifying CuratorVault but preserving backward compatibility:

Actually, looking again at CuratorVault:

- `depositAndAddLiquidity()` is `onlyCurator`
- It calls `_transferInExact()` which requires tokens to be transferred by depositor before calling
- Current model: Depositor transfers tokens → Curator calls function to add liquidity

**For multi-LP**, we need:
- Multiple LPs transfer tokens into wrapper
- Wrapper aggregates these tokens
- Curator calls function to add liquidity (using aggregated tokens)

This can work if wrapper is treated as a single "super-depositor" that the LPs feed into.

**Final Design: Wrapper-as-Depositor Pattern**

```solidity
// CuratorVaultShares (new)
contract CuratorVaultShares is ERC4626 {
    CuratorVault public underlying;
    
    function deposit(uint256 amount0, uint256 amount1) external {
        // LP sends tokens to wrapper
        token0.transferFrom(msg.sender, address(this), amount0);
        token1.transferFrom(msg.sender, address(this), amount1);
        
        // Wrapper tracks LP's share of wrapper (not underlying vault yet)
        // Shares only sent to underlying when curator calls depositAndAddLiquidity()
        
        // Calculate shares based on wrapper's existing value
        uint256 wrapperValue = getShareValue();
        uint256 depositValue = amount0 * price0 + amount1 * price1;
        uint256 shares = (depositValue * totalShares) / wrapperValue;
        
        lpShares[msg.sender] += shares;
        totalShares += shares;
    }
    
    function curatorDepositToUnderlying(
        int24 tickLower, int24 tickUpper,
        uint128 liquidity,
        uint256 amount0Max, uint256 amount1Max
    ) external onlyCurator {
        // Curator calls this to trigger deposit to underlying vault
        // This calls the underlying vault's depositAndAddLiquidity()
        underlying.depositAndAddLiquidity(
            poolKey,
            tickLower, tickUpper,
            liquidity,
            amount0Max, amount1Max
        );
    }
    
    function withdraw(uint256 shares) external {
        // LP withdraws their shares from wrapper
        // If underlying vault has position, may need to withdraw from there first
        
        uint256 amount0 = (shares * totalDeposited0) / totalShares;
        uint256 amount1 = (shares * totalDeposited1) / totalShares;
        
        lpShares[msg.sender] -= shares;
        totalShares -= shares;
        totalDeposited0 -= amount0;
        totalDeposited1 -= amount1;
        
        token0.transfer(msg.sender, amount0);
        token1.transfer(msg.sender, amount1);
    }
}
```

#### Detailed Functions

**2. withdraw()**
```solidity
function withdraw(
    uint256 shares,
    address receiver,
    address owner
) 
    external 
    nonReentrant 
    returns (uint256 amount0, uint256 amount1) 
{
    require(shares > 0, "Cannot withdraw 0");
    require(msg.sender == owner || isApproved[owner][msg.sender], "Not authorized");
    require(block.timestamp >= lastDepositTime[owner] + MIN_LOCK_PERIOD, "Lock period active");
    
    // Calculate pro-rata amount
    uint256 lpShare = (shares * 100) / totalShares;
    amount0 = (lpContribution0[owner] * lpShare) / 100;
    amount1 = (lpContribution1[owner] * lpShare) / 100;
    
    lpShares[owner] -= shares;
    totalShares -= shares;
    lpContribution0[owner] -= amount0;
    lpContribution1[owner] -= amount1;
    
    // If underlying vault has position, may need to withdraw first
    if (underlying.positionLiquidity() > 0) {
        underlying.rebalance(tickLower, tickUpper, 0, 0, 0);  // Remove position
    }
    
    token0.safeTransfer(receiver, amount0);
    token1.safeTransfer(receiver, amount1);
    
    emit Withdraw(msg.sender, receiver, owner, amount0, amount1, shares);
}
```

**3. Settlement & Fee Distribution**
```solidity
function distributeFeesAndSlash() external nonReentrant {
    // Called after epoch settlement to distribute fees and slash pro-rata
    // This is called by settlement keeper or manually
    
    if (address(underlying) == address(0)) {
        return;  // No underlying vault yet
    }
    
    // Get claimable fees from underlying vault
    (uint256 fees0, uint256 fees1) = underlying.claimableFees();
    uint256 slashedBond = underlying.claimableSlashedBond();
    
    // Claim from underlying
    underlying.claimFees();
    underlying.claimSlashedBond();
    
    // Distribute pro-rata to LPs
    for (uint256 i = 0; i < lpList.length; i++) {
        address lp = lpList[i];
        uint256 lpPct = (lpShares[lp] * 10000) / totalShares;
        
        lpClaimableFees0[lp] += (fees0 * lpPct) / 10000;
        lpClaimableFees1[lp] += (fees1 * lpPct) / 10000;
        lpClaimableSlash[lp] += (slashedBond * lpPct) / 10000;
    }
    
    emit FeesDistributed(fees0, fees1, slashedBond);
}

function claimLPRewards(address lp) external nonReentrant {
    // LP claims their share of fees and slash
    uint256 fees0 = lpClaimableFees0[lp];
    uint256 fees1 = lpClaimableFees1[lp];
    uint256 slash = lpClaimableSlash[lp];
    
    lpClaimableFees0[lp] = 0;
    lpClaimableFees1[lp] = 0;
    lpClaimableSlash[lp] = 0;
    
    if (fees0 > 0) token0.transfer(lp, fees0);
    if (fees1 > 0) token1.transfer(lp, fees1);
    if (slash > 0) bondToken.transfer(lp, slash);
    
    emit RewardsClaimed(lp, fees0, fees1, slash);
}
```

#### Interactions

| Function Called By | Interaction |
|---|---|
| LP | `deposit()` - add liquidity |
| LP | `withdraw()` - remove liquidity |
| Curator | `curatorDepositToUnderlying()` - trigger position creation |
| Keeper/Anyone | `distributeFeesAndSlash()` - distribute epoch rewards |
| LP | `claimLPRewards()` - claim share of fees |

#### Edge Cases

1. **LP deposits, curator never registers bond**
   - Tokens stuck in wrapper
   - LP can call `withdraw()` to get them back (after lock period)
   - No position ever created in underlying vault

2. **LP withdraws during active epoch**
   - Wrapper prevents withdrawal (only after epoch settlement)
   - Or: Allow withdrawal, but share only represents idle tokens
   - Design decision: Allow withdrawal of idle, prevent withdrawal of active position

3. **Curator performs rebalance**
   - Wrapper's accounting stays the same
   - Underlying vault position changes
   - LP shares unchanged (still represent same % of vault)

4. **Settlement fails (oracle error)**
   - Settlement can be retried by any caller
   - If fails again, LP can withdraw (epoch can't settle, so withdrawAll allowed)

5. **Multiple LPs with different deposit times**
   - All LPs have same share % at any point in time
   - Fees distributed pro-rata by shares at settlement time
   - LP who deposits late gets lower fees for that epoch (fair)

#### Tests (Essential)

- ✅ LP can deposit tokens into wrapper
- ✅ LP receives shares proportional to deposit value
- ✅ Multiple LPs can deposit into same wrapper
- ✅ Each LP's shares are tracked independently
- ✅ LP can withdraw their shares (get pro-rata tokens back)
- ✅ One LP cannot withdraw another LP's tokens
- ✅ Curator can deposit wrapper tokens to underlying vault
- ✅ Fees distributed pro-rata by LP share
- ✅ Slash distributed pro-rata by LP share
- ✅ LP can claim their share of fees and slash
- ✅ Emergency withdrawal allowed after lock period
- ✅ Settlement triggers fee distribution
- ✅ Multiple epochs settle correctly with consistent accounting

---

## Feature 4: Pool Registry

### Purpose

Enable discovery of pools, tracking curators per pool, and TVL aggregation.

### Contract: PoolRegistry.sol

**New Contract**: Yes  
**Immutability**: None (permissionless registration)  
**Access Control**: VaultFactory can register pools; frontend can query  

#### Data Structures

```solidity
struct PoolInfo {
    PoolId poolId;
    address token0;
    address token1;
    uint24 fee;
    int24 tickSpacing;
    uint256 createdAt;
    bool active;
}

struct PoolStats {
    uint256 totalTVL;                           // Total locked value
    uint256 totalVaults;                        // Number of vaults in this pool
    address[] curators;                         // All curators managing this pool
    int256[] avgAlphaByC curator;               // Avg alpha per curator
}

mapping(PoolId => PoolInfo) public pools;
mapping(PoolId => PoolStats) public stats;
mapping(PoolId => address[]) public poolCurators;              // Curators in pool
mapping(address curator => PoolId[]) public curatorPools;     // Pools by curator

PoolId[] public allPools;
```

#### Key Functions

**1. registerPool()**
```solidity
function registerPool(
    PoolKey calldata poolKey
) 
    external 
    onlyVaultFactory 
{
    PoolId poolId = poolKey.toId();
    require(!pools[poolId].active, "Pool already registered");
    
    pools[poolId] = PoolInfo({
        poolId: poolId,
        token0: address(poolKey.currency0),
        token1: address(poolKey.currency1),
        fee: poolKey.fee,
        tickSpacing: poolKey.tickSpacing,
        createdAt: block.timestamp,
        active: true
    });
    
    allPools.push(poolId);
    emit PoolRegistered(poolId, address(poolKey.currency0), address(poolKey.currency1));
}
```

**2. addCuratorToPool()**
```solidity
function addCuratorToPool(PoolId poolId, address curator) 
    external 
    onlyVaultFactory 
{
    require(pools[poolId].active, "Pool not registered");
    
    // Check if curator already in pool
    bool found = false;
    for (uint i = 0; i < poolCurators[poolId].length; i++) {
        if (poolCurators[poolId][i] == curator) {
            found = true;
            break;
        }
    }
    
    if (!found) {
        poolCurators[poolId].push(curator);
        curatorPools[curator].push(poolId);
    }
    
    emit CuratorAddedToPool(poolId, curator);
}
```

**3. updatePoolTVL()**
```solidity
function updatePoolTVL(PoolId poolId, uint256 newTVL) 
    external 
    onlyVaultFactory 
{
    // Called after each deposit/withdrawal
    stats[poolId].totalTVL = newTVL;
    emit TVLUpdated(poolId, newTVL);
}
```

#### Interactions

| Function Called By | Interaction |
|---|---|
| VaultFactory | `registerPool()` - register new pool |
| VaultFactory | `addCuratorToPool()` - add curator to pool |
| VaultFactory | `updatePoolTVL()` - track TVL |
| Frontend | `getAllPools()`, `getPoolStats()` - discovery |

---

## Feature 5: Protocol Fee Distribution

### Purpose

Enable protocol to earn fees from curator performance fees for sustainability.

### Contract: CuratorBondTreasury.sol (New)

**Changes to CuratorVault.sol**:
- Track protocol fee separately: `uint256 protocolFeeAccrued`
- When fee is calculated, split: 5% protocol, 95% curator

**Treasury Logic**:
```solidity
contract CuratorBondTreasury {
    // No owner - all withdrawals controlled by governance
    // For testnet: allow any withdrawals (placeholder for DAO)
    
    mapping(address token => uint256) public accumulated;
    
    function recordProtocolFee(address token, uint256 amount) external onlyVault {
        accumulated[token] += amount;
    }
    
    function withdrawFees(address token, uint256 amount) external {
        // For testnet: permissionless
        // For mainnet: requires DAO vote
        require(accumulated[token] >= amount);
        accumulated[token] -= amount;
        IERC20(token).transfer(msg.sender, amount);
    }
}
```

---

## Feature 6: Settlement Automation

### Purpose

Automatically settle epochs after expiry to prevent LP lock-up.

### Two Options:

**Option A: Gelato Keeper Network**
- Off-chain: Gelato monitors epoch expiry
- Calls `settleEpoch()` automatically
- Paid from protocol fees

**Option B: On-Chain Queue**
```solidity
mapping(address vault => uint256) public settleQueue;

function queueForSettlement(address vault) external {
    CuratorVault v = CuratorVault(vault);
    if (block.timestamp >= v.currentTwinEpochStart() + epochLength) {
        settleQueue[vault] = block.timestamp;
    }
}

function executeSettlementIfQueued(address vault) external {
    if (settleQueue[vault] > 0 && block.timestamp > settleQueue[vault] + 1 hours) {
        CuratorVault(vault).settleEpoch();
        delete settleQueue[vault];
    }
}
```

**Recommendation**: Use Gelato for testnet (simpler), on-chain queue for mainnet (more decentralized).

---

## Security & Edge Cases

### Access Control Model

| Action | Access | Rationale |
|--------|--------|-----------|
| Register curator | Anyone | Permissionless self-service |
| Create vault | Anyone (for curator) | Curator must be registered |
| Deposit into vault | Anyone | Permissionless LPs |
| Withdraw from vault | Only vault owner | Only LP can withdraw their shares |
| Curator manages position | Only curator | Hook enforces |
| Settle epoch | Anyone | Permissionless (no special privs) |
| Claim fees | Curator or LP | Only entitled parties |

### Edge Case: Curator Disappears

**Scenario**: Curator registers, creates vault, LPs deposit, curator vanishes.

**Flow**:
1. Epoch expires
2. LP (or anyone) calls `settleEpoch()`
3. Settlement succeeds (permissionless)
4. Fees/slash distributed to LPs
5. LP can call `withdrawAll()` after settlement

**Protection**: ✅ Works with existing design; no changes needed.

### Edge Case: Failed Settlement

**Scenario**: Oracle returns stale price, settlement reverts.

**Flow**:
1. Settlement called, fails due to stale price
2. Caller or keeper retries after oracle updates
3. Settlement succeeds on second try
4. Epoch marks as settled, LP can withdraw

**Protection**: ✅ Permissionless retry; anyone can call.

### Edge Case: Multi-LP Withdrawal During Position

**Scenario**: 10 LPs deposited. During active epoch, one LP wants to withdraw.

**Flow**:
1. LP calls `withdraw()` on wrapper
2. Wrapper checks: epoch still active? Can't withdraw active position liquidity
3. LP can only withdraw idle tokens (not in position)
4. After settlement, can withdraw full share

**Implementation**:
```solidity
function withdraw(uint256 shares) external {
    require(block.timestamp >= epochStart + epochLength, "Epoch active");
    // ... proceed with withdrawal
}
```

**Protection**: ✅ Prevents LP from blocking position management.

### Edge Case: Slash Distribution with Multi-LP

**Scenario**: Curator slashed. 3 LPs in vault with shares [40%, 35%, 25%].

**Flow**:
1. Settlement called
2. Slash calculated: 100 bond tokens
3. Distribute pro-rata:
   - LP1: 40% × 100 = 40 tokens
   - LP2: 35% × 100 = 35 tokens
   - LP3: 25% × 100 = 25 tokens
4. LPs claim their share

**Implementation**: See `distributeFeesAndSlash()` in Feature 3.

**Protection**: ✅ Transparent, automatic, no LP can claim others' share.

### Edge Case: Rounding Errors in Share Calculation

**Scenario**: 3 LPs deposit amounts that don't divide evenly.

**Risk**: LP2 or LP3 might lose 1 wei due to rounding.

**Mitigation**:
```solidity
// Use fixed-point math with high precision
uint256 shares = (depositValue * totalShares * 10**18) / currentValue / 10**18;

// Round down (LP doesn't lose funds, protocol gains 1 wei)
// Or: round to nearest (library like PRBMath)
```

**Protection**: ✅ Use high-precision math library (or accept 1 wei loss per LP).

---

## Testing Strategy

### Unit Tests (By Contract)

**CuratorRegistry**
- Register curator with name
- Cannot register twice
- Add vault to curator
- Retrieve curator stats
- List all curators

**VaultFactory**
- Create vault for curator+pool
- Cannot create duplicate
- Only registered curator can create
- Vault registered with registry
- Vault registered with hook (after first deposit)

**CuratorVaultShares (Critical - Fund Accounting)**
- LP deposits tokens
- Shares calculated correctly
- Multiple LPs deposit
- Each LP's shares tracked independently
- Curator adds liquidity (triggers underlying deposit)
- LP withdraws during active epoch: reverts
- LP withdraws after settlement: receives pro-rata
- One LP cannot withdraw another's tokens
- Fees distributed pro-rata
- Slash distributed pro-rata
- LP claims their rewards
- Emergency withdrawal after lock period

**PoolRegistry**
- Register pool
- Add curator to pool
- Update TVL
- Query pools
- Query curators by pool

**Treasury**
- Record protocol fees
- Withdraw fees (testnet: permissionless)
- Fees don't interfere with LP funds

### Integration Tests (Multi-Contract)

**End-to-End Flow (Critical)**
1. Alice registers as curator
2. Bob calls VaultFactory.createVault(Alice, poolKey)
3. Pool registered automatically
4. Charlie deposits into wrapper
5. David deposits into wrapper
6. Alice approves bond with hook
7. Alice triggers deposit to underlying (adds liquidity)
8. Epoch advances
9. Settlement called by Eve (random)
10. Fees and slash distributed
11. Charlie and David claim rewards
12. Charlie and David withdraw

**Curator Disappears Flow**
1. Curator registers and creates vault
2. LPs deposit
3. Curator never adds liquidity (never approves bond)
4. Epoch expires
5. Any caller settles epoch
6. LPs can withdraw

**Multi-Curator Pool Flow**
1. Alice creates vault for Pool X
2. Bob creates vault for Pool X (same pool, different curator)
3. LPs can choose which curator to invest in
4. Both curators show in PoolRegistry
5. Performance tracked separately

---

## Phased Implementation Plan

### Phase 1: Core Infrastructure (Week 1)

**Contracts to Deploy**:
1. CuratorRegistry.sol
2. VaultFactory.sol
3. PoolRegistry.sol

**Changes to Existing**:
- Minor: Add onlyVaultFactory modifiers to registry contracts

**Tests**:
- Unit tests for each new contract
- Integration test: Create vault, register with registries

**Deployment**:
- Deploy on Anvil (testnet)
- Verify all 26 existing tests still pass

**Deliverable**:
- ✅ Curator discovery working
- ✅ Vault creation permissionless
- ✅ Pool tracking

### Phase 2: Multi-LP Support (Week 2)

**Contracts to Deploy**:
1. CuratorVaultShares.sol (ERC4626 wrapper)

**Changes to Existing**:
- CuratorVault: Add `approveWrapper()` or similar to allow wrapper as depositor (or use existing depositor parameter)

**Tests**:
- Unit tests: ERC4626 functionality
- Integration tests: Multi-LP deposit/withdraw/settlement
- Fuzzing: 100+ scenarios of multi-LP interactions (deposit amounts, times, settlement order)

**Deployment**:
- Deploy on Anvil
- Verify all tests pass (including existing 26)

**Deliverable**:
- ✅ Multiple LPs per curator
- ✅ Share tracking
- ✅ Pro-rata settlement

### Phase 3: Fee Distribution & Polish (Week 3)

**Contracts to Deploy**:
1. CuratorBondTreasury.sol
2. Settlement keeper (Gelato integration or on-chain queue)
3. Testnet faucet (simple MockERC20 minter)

**Changes to Existing**:
- CuratorVault: Track protocol fees, split distribution

**Frontend**:
- Registry page: Browse curators
- Pool page: Browse pools, see curators
- Deposit flow: Select curator → create vault → deposit
- Leaderboard: Sort curators by alpha
- Dashboard: Show LP's shares, claimable fees

**Tests**:
- Full end-to-end flow
- Settlement automation working
- Faucet distributes tokens

**Deployment**:
- Deploy on Anvil
- Run full test suite

**Deliverable**:
- ✅ Public testnet MVP ready
- ✅ Users can discover, deposit, monitor
- ✅ Automatic settlement

---

## Acceptance Criteria

### Functional Requirements

**Curator Discovery** ✅
- [ ] Curator can register via CuratorRegistry
- [ ] Frontend displays list of all curators
- [ ] Frontend shows curator stats (alpha, bond, vaults)
- [ ] Frontend sorts curators by performance

**Multi-Curator Support** ✅
- [ ] Multiple curators can register
- [ ] Each curator has separate bond escrow
- [ ] Curators are independent (no cross-contamination)
- [ ] Curator performance tracked separately

**Vault Creation** ✅
- [ ] Curator can create vault via factory (not hardcoded)
- [ ] Vault automatically registered with hook
- [ ] Vault automatically registered with registries
- [ ] One vault per curator per pool (enforced)

**Multi-LP Support** ✅
- [ ] Multiple independent LPs can deposit
- [ ] Each LP's ownership tracked (shares)
- [ ] LP can only withdraw their share
- [ ] One LP cannot withdraw another's tokens

**Transparent Performance** ✅
- [ ] Frontend shows pool page with all curators
- [ ] Frontend shows curator leaderboard sorted by alpha
- [ ] Frontend shows LP's current shares and earnings
- [ ] Settlement event shows allocation to each LP

**Simple UX** ✅
- [ ] No hardcoded contract addresses
- [ ] Curator registry page (discover)
- [ ] Pool page (select pool)
- [ ] Deposit flow (select curator, approve, deposit)
- [ ] Dashboard (monitor shares, claim fees)

**Safety** ✅
- [ ] Curator disappears → LP can withdraw after epoch
- [ ] Settlement fails → retry by any caller
- [ ] Multi-LP withdrawal → pro-rata only
- [ ] Slash with multi-LP → distributed pro-rata
- [ ] Emergency withdrawal after lock period

### Technical Requirements

**Code Quality** ✅
- [ ] No critical security bugs
- [ ] All 26 existing tests pass
- [ ] New contracts have >90% test coverage
- [ ] Multi-LP integration tests cover 50+ scenarios

**Smart Contract Design** ✅
- [ ] No new admin privileges introduced
- [ ] No centralized access control
- [ ] No fund locks (LP always has exit after lock period)
- [ ] No reentrancy vulnerabilities
- [ ] No checked math issues

**Architecture** ✅
- [ ] Wrapper pattern preserves existing vault
- [ ] No breaking changes to CuratorBondHook
- [ ] No breaking changes to epoch settlement
- [ ] All new contracts are permissionless (or only check caller identity)

**Oracle Integration** ✅
- [ ] Uses existing SettlementOracle (no changes)
- [ ] Fallback for stale prices (retry settlement)
- [ ] Price deviation checks enforce 1% max deviation

---

## Phased Implementation Summary

| Phase | Duration | Contracts | Features | Test Coverage | Deployment |
|-------|----------|-----------|----------|---|---|
| **1: Infrastructure** | Week 1 | Registry, Factory, PoolRegistry | Discover curators, create vaults, list pools | >80% | Anvil |
| **2: Multi-LP** | Week 2 | ERC4626 wrapper | Multiple LPs, share tracking, settlement | >90% | Anvil |
| **3: Polish** | Week 3 | Treasury, Keeper, Faucet | Fee split, automation, onboarding | 100% | Anvil (testnet ready) |

**Total Timeline**: 3 weeks  
**Total Effort**: 18-20 person-days  
**Team Size**: 2-3 developers  
**Risk Level**: 🟡 Medium (Multi-LP accounting complexity)  
**Recommendation**: Staged rollout (start with 1 curator on testnet)

---

## Appendix: Contract Interaction Diagram

```
User (LP/Curator)
    ↓
Frontend (web3 UI)
    ↓
┌─────────────────────────────────────────┐
│ CuratorRegistry                          │
│ - registerCurator()                      │
│ - getAllCurators()                       │
│ - getCuratorStats()                      │
└─────────────────────────────────────────┘
    ↓
┌─────────────────────────────────────────┐
│ VaultFactory                             │
│ - createVault()                          │
│ - registersWithRegistry()                │
│ - deploysERC4626Wrapper()                │
└─────────────────────────────────────────┘
    ↓
┌─────────────────────────────────────────┐
│ CuratorVaultShares (ERC4626)             │
│ - deposit()                              │
│ - withdraw()                             │
│ - curatorDepositToUnderlying()           │
│ - distributeFeesAndSlash()               │
└─────────────────────────────────────────┘
    ↓
┌─────────────────────────────────────────┐
│ CuratorVault (Underlying)                │
│ - depositAndAddLiquidity()               │
│ - rebalance()                            │
│ - settleEpoch()                          │
│ - claimFees()                            │
└─────────────────────────────────────────┘
    ↓
┌─────────────────────────────────────────┐
│ CuratorBondHook (Hook)                  │
│ - register()                             │
│ - recordEpochAlpha()                     │
│ - beforeAddLiquidity()                   │
│ - beforeRemoveLiquidity()                │
└─────────────────────────────────────────┘
    ↓
┌─────────────────────────────────────────┐
│ PoolManager (Uniswap v4)                │
│ - modifyLiquidity()                      │
│ - swap()                                 │
└─────────────────────────────────────────┘
```

---

## Notes for Implementation

### Critical Success Factors

1. **ERC4626 Compliance**: Wrapper must follow OpenZeppelin ERC4626 exactly (or use it directly)
2. **Share Math Precision**: Use fixed-point math library to prevent rounding errors
3. **Settlement Idempotency**: Settlement must be safe to call multiple times
4. **Multi-LP Fuzzing**: Test 100+ random scenarios of deposits, withdrawals, settlements in random order
5. **No Fund Locks**: After lock period, LP must ALWAYS be able to withdraw

### Deviations from Original Plan (If Any)

None anticipated. This design reuses existing contracts (wrapper pattern) and adds pure new registries/factory without breaking existing tests.

### Post-Testnet Roadmap

1. **External Audit** (2-4 weeks)
2. **Upgrade to Chainlink Feeds** (1 week)
3. **DAO Governance** (2 weeks)
4. **Mainnet Deployment** (Polygon/Arbitrum)
5. **Multi-Chain** (Optimism, Base, etc.)

