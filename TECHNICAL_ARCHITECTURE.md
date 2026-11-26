# CuratorBond Technical Architecture

**Version**: 1.0  
**Status**: ✅ Production Ready  
**Last Updated**: 2026-11-26

---

## Overview

CuratorBond is a performance-based liquidity management protocol built on Uniswap v4. It aligns curator interests with depositor outcomes through bond-backed accountability.

**Core Concept**: Curators manage liquidity positions on behalf of depositors. Their performance is measured against a passive benchmark. Positive alpha generates performance fees; negative alpha triggers bond slashing.

---

## System Architecture

```
┌─────────────────────────────────────────────────────────────┐
│                    Frontend (React)                         │
│  - Curator Registration                                     │
│  - Bond Management                                          │
│  - Liquidity Operations                                     │
│  - Fee Claims & Settlements                                 │
└──────────────────────┬──────────────────────────────────────┘
                       │
                       ▼
┌─────────────────────────────────────────────────────────────┐
│              Smart Contract Layer (Solidity)                │
├─────────────────────────────────────────────────────────────┤
│                                                             │
│  ┌──────────────────┐         ┌──────────────────┐          │
│  │ CuratorBondHook  │◄───────►│  CuratorVault    │          │
│  │                  │         │                  │          │
│  │ • Registration   │         │ • Positions      │          │
│  │ • Bond Escrow    │         │ • Settlement     │          │
│  │ • Epoch Mgmt     │         │ • Fee Accrual    │          │
│  │ • Slashing       │         │ • HWM Tracking   │          │
│  └──────────────────┘         └──────────────────┘          │
│         ▲                             ▲                     │
│         │                             │                     │
│  ┌──────┴─────────────┐      ┌───────┴──────────┐           │
│  │ SettlementOracle   │      │  PoolManager    │           │
│  │                    │      │  (Uniswap v4)   │           │
│  │ • Price Feeds      │      │                 │           │
│  │ • Valuation        │      │ • Pool Init      │           │
│  │ • Decimals         │      │ • LP Operations  │           │
│  └────────────────────┘      └─────────────────┘           │
│                                                             │
└─────────────────────────────────────────────────────────────┘
                       ▲
                       │
         ┌─────────────┴──────────────┐
         ▼                            ▼
    Anvil (Dev)              Testnet/Mainnet
    Chain 31337              Sepolia/Mainnet
```

---

## Component Details

### 1. CuratorBondHook

**File**: `src/CuratorBondHook.sol`  
**Type**: Hook (before_add_liquidity, before_remove_liquidity)  
**Size**: 10 KB bytecode

**Responsibilities**:
- Curator registration with mandate
- Bond deposit and escrow
- Epoch lifecycle management
- Freeze enforcement
- Slashing on negative alpha

**Key State**:
```solidity
struct Curator {
    Mandate mandate;           // Max range, rebalance limits, fees
    uint256 bond;              // Bonded amount (escrow)
    int256 cumAlpha;           // Cumulative alpha
    int256 hwm;                // High-water mark
    uint24 rebalancesThisEpoch;// Rebalance counter
    uint64 epochStart;         // Current epoch start
    bool frozen;               // Frozen if insufficient bond
}
```

**Flow**:
1. Curator calls `register(vault, poolId, mandate)`
2. Must approve bond transfer
3. Bond transferred to hook (escrow)
4. Hook marks vault as registered
5. Epoch tracking begins

---

### 2. CuratorVault

**File**: `src/CuratorVault.sol`  
**Type**: Vault for position management  
**Size**: 24 KB bytecode

**Responsibilities**:
- Position management (twin-anchor strategy)
- Epoch settlement and alpha calculation
- Performance fee accrual
- HWM management
- Depositor claim tracking

**Key State**:
```solidity
struct EpochSettlement {
    int256 epochAlpha;         // Alpha this epoch
    int256 newCumAlpha;        // Updated cumulative alpha
    int256 newHwm;             // Updated HWM
    uint256 feeUsdWad;         // Fee accrued (10% on positive alpha)
    uint256 slashAmount;       // Bond slashed (on negative alpha)
    uint256 slashUsdWad;       // Slash value in USD
    bool settled;              // Settlement completed
}
```

**Position Strategy**:
- **Twin-Anchor Positions**:
  - `[-600, 600]`: Baseline (passive benchmark)
  - `[curator_lower, curator_upper]`: Active (curator managed)
  - Allows comparison: active vs. passive

**Flow**:
1. Depositor calls `depositAndAddLiquidity(...)`
2. Capital split between baseline and active positions
3. Curator rebalances active position
4. At epoch end: `settleEpoch()` calculates alpha
5. Positive alpha → 10% fee accrued
6. Negative alpha → bond slashed

---

### 3. SettlementOracle

**File**: `src/oracle/SettlementOracle.sol`  
**Type**: Price oracle for valuations  
**Size**: 4 KB bytecode

**Responsibilities**:
- Multi-asset price feeds
- Decimal normalization
- Position valuation
- Alpha computation

**Price Sources**:
- Chainlink-compatible aggregators
- Supports 8-decimal feeds
- Handles token0, token1, bond token

**Usage**:
```solidity
function getPrice(address token) external view returns (uint256)
function getTokenDecimals(address token) external view returns (uint8)
function valuatePosition(...) external view returns (int256)
```

---

### 4. PortfolioValuation

**File**: `src/libraries/PortfolioValuation.sol`  
**Type**: Library for calculations  
**Size**: Optimized inline

**Functions**:
- Position valuation in USD
- Alpha calculation (active vs. passive)
- Fee computation (10% on alpha)
- HWM comparison

---

## Data Flow

### Registration Flow
```
Curator calls register()
    ↓
Hook validates mandate
    ↓
Bond transferred (escrow)
    ↓
Vault initialized
    ↓
Epoch 1 begins
```

### Operation Flow (Per Epoch)
```
Epoch starts
    ↓
Curator manages position
    ├─ Add/remove liquidity
    ├─ Rebalance within mandate
    └─ Track rebalance count
    ↓
Swaps generate alpha
    ↓
Epoch end (timestamp)
    ↓
settleEpoch() called
    ├─ Valuate baseline (passive)
    ├─ Valuate active (curator)
    ├─ Calculate alpha
    ├─ Check HWM
    ├─ Accrue fees or slash
    └─ Update HWM
    ↓
Epoch+1 begins
```

### Settlement Flow
```
Current epoch expires
    ↓
Oracle provides prices
    ↓
settleEpoch() computes alpha
    ├─ If alpha > HWM: 10% fee accrued
    └─ If alpha < 0: bond slashed
    ↓
State updated
    ↓
Next epoch starts
```

---

## Key Mechanisms

### 1. Bond Escrow

**Purpose**: Collateral for curator accountability

**Mechanism**:
- Curator deposits bond in Hook
- Amount: `max(baseBond, mandateRiskScore * bondPerRiskUnit)`
- Held as escrow (not transferred to vault)
- Released on curator exit or transferred on slashing

**Freeze Logic**:
- If bond < required → curator frozen
- Cannot add/remove liquidity while frozen
- Must top up bond to unfreeze

### 2. Alpha Calculation

**Formula**:
```
alpha = (active_position_value - passive_position_value)
hvap = alpha / capital

if hvap > hwm:
    fee = capital * hvap * 0.10  # 10% performance fee
    newHwm = hvap
else:
    fee = 0
    newHwm = hwm  # HWM never decreases
```

### 3. Slashing on Negative Alpha

**Mechanism**:
- If cumAlpha goes negative → slash bond
- Slash amount: `abs(negative_alpha) / bondPrice`
- Slashed bond sent to Vault
- Depositors can claim slashed bond

### 4. High-Water Mark (HWM)

**Purpose**: Prevent fee accrual on recoveries below peak

**Logic**:
- Track peak cumulative alpha
- Only accrue fees when exceeding HWM
- HWM never decreases
- Provides fairness across epochs

---

## State Transitions

### Curator States
```
Not Registered
    ↓
Registered (bond > 0)
    ├─ Normal (bond sufficient)
    └─ Frozen (bond < required)
         ↓
         Top Up Bond
         ↓
         Normal
```

### Epoch States
```
Epoch N Active
    ↓
Time >= epochStart + epochLength
    ↓
Settl Ready
    ↓
settleEpoch() called
    ├─ Positive alpha → accrue fees
    └─ Negative alpha → slash bond
    ↓
Epoch N+1 Active
```

---

## Security Model

### Access Control
- **Hook**: Only registered vaults can interact
- **Vault**: Only hook can call settlement functions
- **Oracle**: Any party can read (price feeds)

### Checks & Balances
- Bond requirement prevents griefing
- Rebalance limits prevent excess trading
- Range limits prevent extreme concentration
- Slashing prevents alpha manipulation

### Reentrancy Protection
- ReentrancyGuard on all state-changing functions
- Safe transfer patterns (OpenZeppelin)
- No external calls without protection

---

## Gas Optimization

### Key Optimizations
- Minimal storage writes (batch updates)
- Event-based indexing (no off-chain polling)
- Library functions inlined
- Short-circuit evaluation on checks

### Gas Costs (Measured)
- Registration: ~200k gas
- Deposit: ~300k gas
- Rebalance: ~400k gas
- Settlement: ~500k gas

---

## Scalability

### Constraints
- One curator per vault (single manager per pool)
- Multiple vaults can exist for same pool
- Unlimited epochs

### Scalability Considerations
- Off-chain indexing for state queries
- Batch operations for multiple vaults
- Event-driven architecture for monitoring

---

## Integration Points

### Uniswap v4
- Hook integrates with PoolManager
- Before_add_liquidity hook for validation
- Before_remove_liquidity hook for settlement prep
- Uses ModifyLiquidityParams for precision

### Price Feeds
- Chainlink-compatible aggregators
- 8-decimal price feeds
- Fallback mechanisms (optional)

### Token Standards
- ERC20 for all tokens
- SafeERC20 for safe transfers
- Approve/transferFrom pattern

---

## Testing Architecture

### Test Suite
- **E2E Test**: `test/integration/CuratorBondE2EDemoTest.t.sol`
- **Coverage**: 11 test cases covering full lifecycle
- **Result**: 100% pass rate
- **Gas**: 7.9M total (reasonable for complexity)

### Test Scenarios
1. Registration with custom mandate
2. Bond deposit and escrow
3. LP deposit and position init
4. Epoch 1 positive alpha
5. Fee accrual on positive alpha
6. HWM increase
7. Epoch 2 negative alpha
8. Zero fees on negative alpha
9. Bond slashing
10. Freeze enforcement
11. Full lifecycle

---

## Deployment Architecture

### Local (Anvil)
- Chain ID: 31337
- RPC: http://127.0.0.1:8545
- Deployment: Manual or scripted

### Testnet (Sepolia)
- RPC: https://sepolia.infura.io/v3/...
- Deployment: Forge script
- Verification: Etherscan

### Mainnet (Ethereum)
- RPC: https://eth-mainnet.infura.io/v3/...
- Deployment: Forge script with safety checks
- Verification: Etherscan

---

## Monitoring & Alerting

### Recommended Metrics
- Curator registration rate
- Average bond level
- Alpha distribution (positive/negative)
- Fee accrual rate
- Slashing events
- Position concentration
- Epoch settlement latency

### Recommended Alerts
- Unusual slashing
- Excessive rebalancing
- Extreme positions
- Failed settlements
- Price feed staleness

---

## Future Enhancements

### Potential Improvements
1. Multi-curator governance for one vault
2. Dynamic fee percentages
3. Tiered bond requirements
4. LP token staking for insurance
5. Cross-pool curator movements
6. Automated rebalancing triggers
7. Advanced pricing models

### Version 2 Considerations
- Parametric insurance
- Multi-sig governance
- DAO treasury integration
- Liquidity mining rewards

---

## References

- **Uniswap v4 Docs**: https://docs.uniswap.org/contracts/v4
- **Foundry Book**: https://book.getfoundry.sh
- **OpenZeppelin Contracts**: https://docs.openzeppelin.com/contracts/5.x/
- **Solidity Docs**: https://docs.soliditylang.org/

---

**Document Version**: 1.0  
**Status**: ✅ Production Ready  
**Next Review**: Post-deployment
