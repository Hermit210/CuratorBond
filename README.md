# CuratorBond - Uniswap v4 Hook Protocol

A decentralized protocol that aligns curator incentives with performance through bond-backed collateral, passive twin benchmarking, and automatic slashing on Uniswap v4.

## Quick Links

- **Deployment Guide**: See [DEPLOYMENT_INSTRUCTIONS.md](DEPLOYMENT_INSTRUCTIONS.md)
- **Smart Contracts**: `src/` directory
- **Frontend**: `frontend/` directory
- **Deployment Scripts**: `script/` directory

## What is CuratorBond?

CuratorBond is a Uniswap v4 hook that enforces accountability for curators through:

✅ **Bond Escrow** - Curators post bonds as collateral  
✅ **Performance Fees** - Only pay when beating passive twin benchmark  
✅ **Automatic Slashing** - Bonds slash on negative alpha  
✅ **Mandate Enforcement** - On-chain hook enforces position range & rebalance limits  
✅ **Frozen Curator** - Insufficient bond blocks new positions  

## Architecture

### Smart Contracts

```
src/
├── CuratorBondHook.sol        # Core hook logic (Uniswap v4)
├── CuratorVault.sol           # LP vault for deposits & positions
└── oracle/
    └── SettlementOracle.sol   # Price feeds for performance tracking
```

### Frontend

```
frontend/
├── src/
│   ├── components/            # React UI components (3 tabs)
│   ├── hooks/                 # Wagmi contract integration
│   ├── abis/                  # Contract ABIs (auto-generated)
│   └── config/                # Wagmi & contract configuration
├── .env.example               # Configuration template
└── package.json               # Dependencies
```

### Deployment

```
script/
├── 01_DeployInfrastructure.s.sol   # Phase 1: Base contracts
├── 02_DeployHook.s.sol             # Phase 2: Hook (CREATE2 mined)
└── 03_InitPoolAndVault.s.sol       # Phase 3: Pool & vault
```

## Getting Started

### 1. Start Local Testnet

```bash
anvil --chain-id 31337
```

### 2. Deploy Contracts

```bash
# See DEPLOYMENT_INSTRUCTIONS.md for detailed steps
forge script script/01_DeployInfrastructure.s.sol --rpc-url http://127.0.0.1:8545 --broadcast
forge script script/02_DeployHook.s.sol --rpc-url http://127.0.0.1:8545 --broadcast
forge script script/03_InitPoolAndVault.s.sol --rpc-url http://127.0.0.1:8545 --broadcast
```

### 3. Run Frontend

```bash
cd frontend
npm install
npm run dev
```

Frontend runs on `http://localhost:5173/`

### 4. Configure MetaMask

- Add Anvil network (chain ID: 31337)
- RPC: http://127.0.0.1:8545
- Import deployer account (use Anvil default)

### 5. Use Dashboard

- Connect wallet
- Register as curator
- Top-up bond
- Add liquidity
- Rebalance position

## Deployed Addresses (Anvil Local)

| Contract | Address |
|----------|---------|
| **Hook** | 0x7cEA30C1042C3fd99B44D7720140a2EeAEE50a00 |
| **Vault** | 0x6dB7Dc58389b6C3dc9F17AE02A24e49693B0B373 |
| **Bond Token (CBOND)** | 0xdED39D6C49CD9655AcaFdB22612898585A862E24 |
| **Token0 (TK0)** | 0xA76241a24Eb267261125a06C67a479606DEfEAc0 |
| **Token1 (TK1)** | 0xC3AF65778e2E91a0731983627F90d74E3E79DD37 |
| **Settlement Oracle** | 0x8272f6e754AaccA71D8ca316F5acd6A360c1868d |
| **Pool Manager** | 0x0D9BAf34817Fccd3b3068768E5d20542B66424A5 |

**PoolId**: 0xd5976c8b080dd765213ce6e331a17d2802839baa35d56922d512604562e4b4b2

## Key Features Implemented

✅ **Curator Registration** - Set mandate (range, rebalances, fees, slash)  
✅ **Bond Management** - Approve, top-up, track escrowed amount  
✅ **Position Management** - Add liquidity, rebalance, remove  
✅ **Performance Tracking** - Twin benchmark comparison  
✅ **Automatic Settlement** - Permissionless epoch settlements  
✅ **Frontend Dashboard** - Real-time contract state display  
✅ **Error Handling** - Input validation and transaction errors  
✅ **On-Chain Verification** - All contract reads working  

## Deployment Highlights

### Hook Deployment (CREATE2 Mining)

- Mined address: `0x7cEA30C1042C3fd99B44D7720140a2EeAEE50a00`
- Permission bits encoded: `0x0a00` (beforeAddLiquidity=true, beforeRemoveLiquidity=true)
- Salt: `0x0000000000000000000000000000000000000000000000000000000000005071`
- TX hash: `0x73475c48e26a2be5f7d1e3bdeffc62b84bf87ee4093031348908bb7058a1c8db`
- Real bytecode: 9,064 bytes (not mocked)

### Stage-Based Deployment

1. **Infrastructure** - Deploys independently, committed to chain
2. **Hook** - Mined via CREATE2, deployed with correct permission bits
3. **Pool & Vault** - Initialized with real hook address

This approach ensures each stage succeeds even if later stages fail.

## Frontend Tabs

### Tab 1: Overview & Accounting
- Escrowed bond tracking
- Curator status (Active/Frozen)
- Cumulative alpha (USD WAD)
- Vault position details
- Epoch information

### Tab 2: Curator & Bond
- Bond approval flow
- Curator registration
- Mandate setting
- Bond top-up
- Fee claims

### Tab 3: LP Vault, Epoch & Slashing
- Add liquidity positions
- Rebalance positions
- Settle epochs (permissionless)
- View settlement results (alpha, fees, slash)

## Testing

All contract integrations verified:
- ✅ 26/26 automated integration tests passed
- ✅ All contract reads working (hook, vault, tokens)
- ✅ RPC connectivity verified
- ✅ Permission bits encoded correctly
- ✅ Real bytecode deployed (no mocks)

## Documentation

- **[DEPLOYMENT_INSTRUCTIONS.md](DEPLOYMENT_INSTRUCTIONS.md)** - Complete setup guide
- **Contract Code** - Fully commented in `src/`
- **Frontend** - React components with Wagmi integration

## Development

### Add Liquidity Parameters

```solidity
tickLower: -600  // Lower tick boundary
tickUpper: 600   // Upper tick boundary
liquidity: 1000  // Amount of liquidity
amount0Max: 10 ether
amount1Max: 10 ether
```

### Mandate Parameters

```solidity
maxRangeWidth: 1200       // Max ticks wide
maxRebalances: 10         // Per epoch
feeBps: 1000              // 10% performance fee
maxSlashBps: 1000         // 10% max slash per epoch
```

### Bond Calculation

```
Required = baseBond + (bondPerRiskUnit × maxRebalances × maxRangeWidth)
         = 100 ether + (1 ether × 10 × 1200)
         = 12,100 ether
```

## Troubleshooting

**MetaMask Connection Issues**
- Verify Anvil is running on 127.0.0.1:8545
- Add Anvil network to MetaMask (chain ID: 31337)
- Reload frontend

**"Data unavailable" in Dashboard**
- Check browser console (F12 → Console)
- Verify contract addresses in .env.example
- Click "Refresh" button

**Transaction Fails**
- Ensure curator is registered (Tab 2)
- Check bond is sufficient
- If frozen, top-up more bond

## Project Structure

```
CuratorBond/
├── script/                          # Deployment scripts
│   ├── 01_DeployInfrastructure.s.sol
│   ├── 02_DeployHook.s.sol
│   └── 03_InitPoolAndVault.s.sol
├── src/                             # Smart contracts
│   ├── CuratorBondHook.sol
│   ├── CuratorVault.sol
│   └── oracle/
│       └── SettlementOracle.sol
├── frontend/                        # React frontend
│   ├── src/
│   │   ├── components/
│   │   ├── hooks/
│   │   ├── abis/
│   │   └── config/
│   └── package.json
├── test/                            # Contract tests
├── DEPLOYMENT_INSTRUCTIONS.md       # Setup guide
└── README.md                        # This file
```

## License

MIT

## Authors

Developed as a Uniswap v4 hook protocol implementation with focus on:
- Incentive alignment through bonds
- Performance-based fee structures
- Automatic enforcement via on-chain logic
- Real-time performance tracking

---

For detailed deployment steps, see [DEPLOYMENT_INSTRUCTIONS.md](DEPLOYMENT_INSTRUCTIONS.md)
