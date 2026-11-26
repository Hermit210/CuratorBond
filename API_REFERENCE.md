# CuratorBond API Reference

**Version**: 1.0  
**Status**: ✅ Production Ready  
**Last Updated**: 2026-11-26

---

## CuratorBondHook

### Core Functions

#### `register(address vault, PoolId poolId, Mandate mandate)`

Registers a vault with the hook for curator management.

**Parameters**:
- `vault`: Address of the CuratorVault contract
- `poolId`: Uniswap v4 pool identifier
- `mandate`: Curator mandate struct

**Mandate Structure**:
```solidity
struct Mandate {
    int24 maxRangeWidthTicks;      // Max position range (ticks)
    uint24 maxRebalancesPerEpoch;  // Max rebalance count per epoch
    uint16 feeBps;                 // Performance fee (basis points)
    uint16 maxSlashBpsPerEpoch;    // Max slash per epoch (bps)
}
```

**Requirements**:
- Caller must approve bond transfer
- Bond ≥ `requiredBond(mandate)`
- Vault must exist
- PoolId must be valid

**Emits**:
- `CuratorRegistered(curator, vault, bond)`

**Returns**: None

**Gas**: ~200k

---

#### `topUpBond(uint256 amount)`

Add more bond collateral to increase curator buffer.

**Parameters**:
- `amount`: Additional bond amount (tokens)

**Requirements**:
- Caller must have approved bond transfer
- Amount > 0

**Emits**:
- `BondToppedUp(curator, amount)`

**Returns**: None

**Gas**: ~100k

---

#### `recordEpochAlpha(PoolId poolId, uint64 epochStart, int256 epochAlpha, uint256 bondPriceUsdWad, uint8 bondTokenDecimals)`

Record alpha for the epoch (called by vault after settlement).

**Parameters**:
- `poolId`: Pool identifier
- `epochStart`: Start of the epoch
- `epochAlpha`: Alpha value (can be negative)
- `bondPriceUsdWad`: Bond token price in USD (wad = 18 decimals)
- `bondTokenDecimals`: Bond token decimal places

**Returns**:
```solidity
(
    uint256 feeUsdWad,         // Fee accrued (USD wad)
    int256 newCumAlpha,        // Updated cumulative alpha
    int256 newHwm,             // Updated HWM
    uint256 slashAmount,       // Bond slashed (tokens)
    uint256 slashUsdWad        // Slash value (USD wad)
)
```

**Emits**:
- `EpochAlphaRecorded(curator, vault, poolId, epochStart, epochAlpha, newCumAlpha, newHwm, feeUsdWad)`
- `BondSlashed(...)` if slashing occurs

**Gas**: ~300k

---

### View Functions

#### `requiredBond(Mandate mandate) external view returns (uint256)`

Calculate the minimum bond required for a given mandate.

**Parameters**:
- `mandate`: Curator mandate

**Returns**:
- Minimum bond required (token amount)

**Formula**:
```
required = baseBond + (riskScore * bondPerRiskUnit)
riskScore = maxRangeWidthTicks * maxRebalancesPerEpoch / 1000
```

---

#### `curators(address curator) external view returns (Curator memory)`

Get curator state.

**Parameters**:
- `curator`: Curator address

**Returns**:
```solidity
{
    mandate,              // Registered mandate
    bond,                 // Current bond balance
    cumAlpha,             // Cumulative alpha
    hwm,                  // High-water mark
    rebalancesThisEpoch,  // Rebalance count
    epochStart,           // Epoch start timestamp
    frozen                // Frozen status
}
```

---

#### `registeredCurator(address curator) external view returns (bool)`

Check if curator is registered.

---

#### `registeredVault(address vault) external view returns (bool)`

Check if vault is registered.

---

#### `vaultCuratorByPool(address vault, PoolId poolId) external view returns (address)`

Get curator managing vault's liquidity in a pool.

---

### Hook Permissions

#### `getHookPermissions() external pure returns (Hooks.Permissions memory)`

Returns hook permissions (which liquidity lifecycle events this hook monitors).

**Returns**:
```solidity
{
    beforeAddLiquidity: true,     // Monitor before LP adds liquidity
    beforeRemoveLiquidity: true,  // Monitor before LP removes liquidity
    // All others: false
}
```

---

## CuratorVault

### Core Functions

#### `depositAndAddLiquidity(PoolKey poolKey, int24 tickLower, int24 tickUpper, uint128 liquidity, uint256 amount0Max, uint256 amount1Max)`

Deposit capital and initialize liquidity position.

**Parameters**:
- `poolKey`: Uniswap v4 PoolKey
- `tickLower`, `tickUpper`: Position range
- `liquidity`: Liquidity amount (liquidity units)
- `amount0Max`, `amount1Max`: Max tokens to spend

**Requirements**:
- Caller must have approved both tokens
- Curator must be registered
- Curator must not be frozen
- Position range must be within mandate

**Emits**: None (implicit)

**Returns**: None

**Gas**: ~400k

---

#### `rebalance(int24 newTickLower, int24 newTickUpper, uint128 newLiquidity, uint256 amount0Max, uint256 amount1Max)`

Rebalance liquidity position.

**Parameters**:
- `newTickLower`, `newTickUpper`: New position range
- `newLiquidity`: New liquidity amount
- `amount0Max`, `amount1Max`: Max tokens to spend

**Requirements**:
- Rebalance count < mandate limit
- Position range within mandate
- Curator not frozen

**Emits**:
- `RebalanceRecorded(vault, rebalanceCount)`

**Returns**: None

**Gas**: ~400k

---

#### `settleEpoch() external returns (int256 epochAlpha)`

Settle current epoch and calculate alpha.

**Called By**: Anyone (permissionless)

**Returns**:
- `epochAlpha`: Alpha for the epoch (can be negative)

**Emits**:
- Internal settlement events

**Gas**: ~500k

**Logic**:
1. Verify epoch has expired
2. Get baseline position value (passive [-600, 600])
3. Get active position value (curator managed)
4. Calculate alpha = active - baseline
5. Update HWM and fee accrual
6. Record slashing if needed
7. Emit settlement event

---

#### `claimFees()`

Claim accrued performance fees.

**Requirements**:
- Caller must be curator or depositor (delegated)
- Fees must be available

**Returns**: None (transfers tokens)

**Gas**: ~200k

---

### View Functions

#### `currentTwinEpochStart() external view returns (uint64)`

Get the start timestamp of the current epoch.

---

#### `getEpochSettlement(uint64 epochStart) external view returns (EpochSettlement memory)`

Get settlement data for a specific epoch.

**Parameters**:
- `epochStart`: Epoch start timestamp

**Returns**:
```solidity
{
    epochAlpha,        // Alpha for the epoch
    newCumAlpha,       // Updated cumulative alpha
    newHwm,            // Updated HWM
    feeUsdWad,         // Accrued fee (USD wad)
    slashAmount,       // Slashed bond (tokens)
    slashUsdWad,       // Slashed bond (USD wad)
    settled            // Whether epoch settled
}
```

---

#### `claimableFees0() external view returns (uint256)`

Get claimable token0 fees.

---

#### `claimableFees1() external view returns (uint256)`

Get claimable token1 fees.

---

#### `claimableSlashedBond() external view returns (uint256)`

Get claimable slashed bond (available to depositors).

---

## SettlementOracle

### View Functions

#### `getPrice(address token) external view returns (uint256)`

Get current price of token.

**Parameters**:
- `token`: Token address

**Returns**:
- Price in USD (8 decimals)

**Example**:
- ETH at $3000 returns `300000000`

---

#### `getTokenDecimals(address token) external view returns (uint8)`

Get token decimal places.

**Parameters**:
- `token`: Token address

**Returns**:
- Decimal places

---

## PortfolioValuation (Library)

### Functions

#### `computeAlpha(IPoolManager poolManager, PoolKey poolKey, ...) internal view returns (int256)`

Calculate alpha for a position.

---

## Events

### CuratorBondHook

#### `CuratorRegistered(address indexed curator, address indexed vault, uint256 bond)`
Emitted when curator registers.

#### `BondToppedUp(address indexed curator, uint256 amount)`
Emitted when curator adds bond.

#### `EpochAlphaRecorded(address indexed curator, address indexed vault, PoolId indexed poolId, uint64 epochStart, int256 epochAlpha, int256 newCumAlpha, int256 newHwm, uint256 feeUsdWad)`
Emitted when epoch alpha is recorded.

#### `BondSlashed(address indexed curator, address indexed vault, PoolId indexed poolId, uint64 epochStart, uint256 slashAmount, uint256 slashUsdWad, uint256 remainingBond, bool frozen)`
Emitted when bond is slashed.

---

### CuratorVault

#### `RebalanceRecorded(address indexed vault, uint24 count)`
Emitted when liquidity is rebalanced.

---

## Error Codes

| Error | Cause | Solution |
|-------|-------|----------|
| `InsufficientBond` | Bond < required | Call `topUpBond()` |
| `CuratorFrozen` | Bond < required | Top up bond to unfreeze |
| `VaultNotRegistered` | Vault not registered | Register vault first |
| `InvalidMandate` | Mandate violates constraints | Adjust mandate parameters |
| `MandateRangeExceeded` | Position outside mandate | Adjust position to fit mandate |
| `RebalanceLimitExceeded` | Too many rebalances | Wait for new epoch |
| `EpochNotExpired` | Epoch still active | Wait for epoch expiration |
| `EpochAlreadySettled` | Epoch already settled | Move to next epoch |

---

## Usage Examples

### Register as Curator

```solidity
// 1. Create mandate
Mandate memory mandate = Mandate({
    maxRangeWidthTicks: 1200,        // ±600 ticks max
    maxRebalancesPerEpoch: 10,       // 10 rebalances/epoch
    feeBps: 1000,                    // 10% performance fee
    maxSlashBpsPerEpoch: 1000        // 10% max slash/epoch
});

// 2. Calculate required bond
uint256 required = hook.requiredBond(mandate);
// Example: 100 + (1200 * 10 / 1000 * 1) = 112 tokens

// 3. Approve bond transfer
bondToken.approve(address(hook), required);

// 4. Register
hook.register(address(vault), poolId, mandate);
```

### Deposit Liquidity

```solidity
// 1. Approve tokens
token0.approve(address(vault), amount0);
token1.approve(address(vault), amount1);

// 2. Deposit and add liquidity
vault.depositAndAddLiquidity(
    poolKey,
    -600,          // tick lower (from mandate)
    600,           // tick upper (from mandate)
    liquidity,
    amount0,
    amount1
);
```

### Rebalance Position

```solidity
// 1. Calculate new position parameters
// 2. Rebalance within mandate
vault.rebalance(
    -120,          // new tick lower (within mandate)
    120,           // new tick upper (within mandate)
    newLiquidity,
    amount0,
    amount1
);
```

### Settle Epoch

```solidity
// 1. Wait for epoch to expire
// 2. Call settlement (anyone can call)
int256 alpha = vault.settleEpoch();

// 3. If alpha > HWM, fees accrued automatically
if (alpha > 0) {
    // Fees available for claiming
    uint256 fees0 = vault.claimableFees0();
    uint256 fees1 = vault.claimableFees1();
}
```

### Claim Fees

```solidity
// Claim accrued performance fees
vault.claimFees();
```

---

## Gas Optimization Tips

1. **Batch operations**: Group multiple rebalances in one epoch
2. **Monitor gas**: Check gas prices before submitting large transactions
3. **Use limits**: Set reasonable amount0Max/amount1Max to avoid slippage
4. **Epoch timing**: Settle epochs in batches (off-peak)

---

## Security Best Practices

1. **Approve safely**: Only approve necessary amounts
2. **Check mandates**: Understand your mandate constraints
3. **Monitor bond**: Keep bond well above minimum
4. **Verify addresses**: Double-check contract addresses
5. **Test on testnet**: Validate flows on Sepolia first

---

**Last Updated**: 2026-11-26  
**Next Version**: 2.0 (Post-audit)
