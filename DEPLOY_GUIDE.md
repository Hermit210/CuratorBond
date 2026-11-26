# CuratorBond Local Deployment Guide

**Status**: Protocol compiled and verified. Ready for contract deployment to Anvil.

## Prerequisites

✅ Anvil running on `http://127.0.0.1:8545`  
✅ Contracts compiled in `out/`  
✅ Foundry CLI installed with `cast` command  
✅ Private key available (Anvil test account 0)

## Deployment Architecture

```
Deployment Flow:
1. Bond Token (MockERC20)
   ├─ Price Feeds (MockAggregatorV3 x3)
   └─ SettlementOracle
      └─ CuratorBondHook
         └─ PoolManager.initialize(poolKey)
            └─ CuratorVault
```

## Step 1: Deploy Bond Token (ERC20)

### Constructor Arguments
- `name`: "Curator Bond" (string)
- `symbol`: "CBOND" (string)
- `decimals`: 18 (uint8)

### Method

For MockERC20, the constructor takes:
```solidity
constructor(string memory _name, string memory _symbol, uint8 _decimals)
```

**Encoded constructor args** (you can generate using Forge):
```bash
cast abi-encode "constructor(string,string,uint8)" "Curator Bond" "CBOND" 18
```

This outputs something like:
```
0x...
```

**Full deployment command**:
```bash
cast send --rpc-url http://127.0.0.1:8545 \
  --private-key 0xac0974bec39a17e36ba4a6b4d238ff944bacb476c6b8d6c1f02160950da67c0d \
  "" \
  "0x<MockERC20_bytecode><constructor_args>"
```

### Expected Output
```
transactionHash: 0x...
blockNumber: 1
gasUsed: ~40000
contractAddress: 0x... (save this!)
```

**Save as**: `BOND_TOKEN_ADDRESS`

---

## Step 2: Mint Bond Tokens to Deployer

After deployment, mint tokens to the deployer account:

```bash
cast send --rpc-url http://127.0.0.1:8545 \
  --private-key 0xac0974bec39a17e36ba4a6b4d238ff944bacb476c6b8d6c1f02160950da67c0d \
  <BOND_TOKEN_ADDRESS> \
  "mint(address,uint256)()" \
  0xf39Fd6e51aad88F6F4ce6aB8827279cffFb92266 \
  20000000000000000000000
```

(20,000 tokens at 18 decimals)

---

## Step 3: Deploy Price Feed Aggregators

Deploy 3 MockAggregatorV3 contracts (for token0, token1, bond token):

### Constructor Arguments for MockAggregatorV3
```solidity
constructor(uint8 _decimals)
```

**Example for Feed 0** (8 decimals):
```bash
# Encode constructor args
cast abi-encode "constructor(uint8)" 8

# Deploy
cast send --rpc-url http://127.0.0.1:8545 \
  --private-key 0xac0974bec39a17e36ba4a6b4d238ff944bacb476c6b8d6c1f02160950da67c0d \
  "" \
  "0x<MockAggregatorV3_bytecode>0000000000000000000000000000000000000000000000000000000000000008"
```

**Repeat for**:
- `FEED0_ADDRESS` (token0)
- `FEED1_ADDRESS` (token1)
- `BOND_FEED_ADDRESS` (bond token)

---

## Step 4: Initialize Feeds with Price Data

For each feed, call `setRound()`:

```bash
cast send --rpc-url http://127.0.0.1:8545 \
  --private-key 0xac0974bec39a17e36ba4a6b4d238ff944bacb476c6b8d6c1f02160950da67c0d \
  <FEED0_ADDRESS> \
  "setRound(uint80,int256,uint256,uint256,uint80)" \
  1 \
  100000000 \
  $(date +%s) \
  $(date +%s) \
  1
```

Arguments:
- `roundId`: 1 (uint80)
- `answer`: 100000000 (1 * 10^8, standard 8-decimal price) (int256)
- `startedAt`: current timestamp (uint256)
- `updatedAt`: current timestamp (uint256)
- `answeredInRound`: 1 (uint80)

**Repeat for**: `FEED1_ADDRESS`, `BOND_FEED_ADDRESS`

---

## Step 5: Deploy SettlementOracle

### Constructor Arguments
```solidity
constructor(
    address token0,
    address token1,
    address bondToken,
    MockAggregatorV3 feed0,
    MockAggregatorV3 feed1,
    MockAggregatorV3 bondFeed
)
```

**Encode**:
```bash
cast abi-encode \
  "constructor(address,address,address,address,address,address)" \
  <TOKEN0> <TOKEN1> <BOND_TOKEN> <FEED0> <FEED1> <BOND_FEED>
```

**Deploy**:
```bash
cast send --rpc-url http://127.0.0.1:8545 \
  --private-key 0xac0974bec39a17e36ba4a6b4d238ff944bacb476c6b8d6c1f02160950da67c0d \
  "" \
  "0x<SettlementOracle_bytecode><encoded_args>"
```

**Save as**: `ORACLE_ADDRESS`

---

## Step 6: Deploy CuratorBondHook

### Constructor Arguments
```solidity
constructor(
    IPoolManager poolManager,
    IERC20 bondToken,
    uint256 baseBond,
    uint256 bondPerRiskUnit,
    uint64 epochLength
)
```

Where:
- `poolManager`: 0x0D9BAf34817Fccd3b3068768E5d20542B66424A5 (from Deployers, deployed by test infrastructure on chainid 31337)
- `bondToken`: <BOND_TOKEN_ADDRESS>
- `baseBond`: 100000000000000000000 (100 tokens)
- `bondPerRiskUnit`: 1000000000000000000 (1 token)
- `epochLength`: 604800 (7 days in seconds)

**Get PoolManager address** (if not known):
```bash
# It's deployed automatically; check test utils
# Or use a fixed known address from Deployers.sol
```

**Encode args**:
```bash
cast abi-encode \
  "constructor(address,address,uint256,uint256,uint64)" \
  0x0D9BAf34817Fccd3b3068768E5d20542B66424A5 \
  <BOND_TOKEN_ADDRESS> \
  100000000000000000000 \
  1000000000000000000 \
  604800
```

**Deploy**:
```bash
cast send --rpc-url http://127.0.0.1:8545 \
  --private-key 0xac0974bec39a17e36ba4a6b4d238ff944bacb476c6b8d6c1f02160950da67c0d \
  "" \
  "0x<CuratorBondHook_bytecode><encoded_args>"
```

**Save as**: `HOOK_ADDRESS`

---

## Step 7: Initialize Pool in PoolManager

The PoolKey and pool initialization must happen through the PoolManager. This requires calling:

```bash
cast send --rpc-url http://127.0.0.1:8545 \
  --private-key 0xac0974bec39a17e36ba4a6b4d238ff944bacb476c6b8d6c1f02160950da67c0d \
  0x0D9BAf34817Fccd3b3068768E5d20542B66424A5 \
  "initialize((address,address,uint24,int24,address),uint160)" \
  "(<TOKEN0>,<TOKEN1>,3000,60,<HOOK_ADDRESS>)" \
  79228162514264337593543950336
```

Where:
- `poolKey`: (token0, token1, 3000 fee, 60 tick spacing, hook address)
- `sqrtPriceX96`: 79228162514264337593543950336 (Constants.SQRT_PRICE_1_1)

**Save result**: Pool is initialized; note the PoolId

---

## Step 8: Deploy CuratorVault

### Constructor Arguments
```solidity
constructor(
    IPoolManager poolManager,
    address curator,
    address depositor,
    SettlementOracle oracle
)
```

**Encode**:
```bash
cast abi-encode \
  "constructor(address,address,address,address)" \
  0x0D9BAf34817Fccd3b3068768E5d20542B66424A5 \
  0xf39Fd6e51aad88F6F4ce6aB8827279cffFb92266 \
  0xf39Fd6e51aad88F6F4ce6aB8827279cffFb92266 \
  <ORACLE_ADDRESS>
```

**Deploy**:
```bash
cast send --rpc-url http://127.0.0.1:8545 \
  --private-key 0xac0974bec39a17e36ba4a6b4d238ff944bacb476c6b8d6c1f02160950da67c0d \
  "" \
  "0x<CuratorVault_bytecode><encoded_args>"
```

**Save as**: `VAULT_ADDRESS`

---

## Configuration

Update `frontend/.env`:

```env
VITE_CHAIN_ID=31337
VITE_RPC_URL=http://127.0.0.1:8545

# Deployed contract addresses
VITE_HOOK_ADDRESS=0x...
VITE_VAULT_ADDRESS=0x...
VITE_ORACLE_ADDRESS=0x...
VITE_BOND_TOKEN_ADDRESS=0x...
VITE_TOKEN0_ADDRESS=<TOKEN0>
VITE_TOKEN1_ADDRESS=<TOKEN1>
VITE_POOL_ID=0x... (from pool initialization)
VITE_POOL_FEE=3000
VITE_TICK_SPACING=60
```

---

## Verification

### Check Deployed Contracts

```bash
# Get code at address (should not be empty)
cast code --rpc-url http://127.0.0.1:8545 <CONTRACT_ADDRESS>

# Get balance
cast balance --rpc-url http://127.0.0.1:8545 <ADDRESS>

# Call a view function
cast call --rpc-url http://127.0.0.1:8545 \
  <HOOK_ADDRESS> \
  "epochLength()(uint64)"
```

---

## Run Frontend

```bash
cd frontend
npm run dev
```

Navigate to `http://localhost:5173`

---

## Test Protocol

1. Connect wallet (Anvil test account)
2. Register as curator
3. Deposit bond
4. Add liquidity
5. Rebalance position
6. Settle epoch
7. Claim fees

---

## Troubleshooting

**"Contract creation failed"**
- Check bytecode is not empty
- Verify constructor arguments encoding
- Check gas limit

**"Transaction reverted"**
- Verify contract addresses are correct
- Check permissions (approve tokens if needed)
- Review contract state requirements

**"Pool initialization failed"**
- Ensure PoolManager exists at correct address
- Check token addresses are valid
- Verify pool fee is standard (3000, 500, 10000)

---

## Alternative: Automated Deployment

For a fully automated deployment, create a Hardhat/Ethers script or use a custom CLI tool. The manual approach here is to prove the protocol works with real bytecode on a real local chain.

---

## See Also

- `DEPLOYMENT_STATUS.md` - Project status and overview
- `out/` - Compiled contract artifacts
- `test/integration/CuratorBondE2EDemoTest.t.sol` - Protocol correctness verified
- `frontend/src/` - Frontend application code
