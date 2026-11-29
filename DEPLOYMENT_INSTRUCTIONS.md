# CuratorBond Deployment Instructions

## Quick Start

### Prerequisites
- Node.js 18+ and npm 10+
- Foundry (forge) installed
- MetaMask browser extension

### 1. Start Anvil (Local Testnet)

```bash
anvil --chain-id 31337
```

This runs a local Ethereum testnet on `http://127.0.0.1:8545`

### 2. Deploy Contracts

From the project root:

```bash
# Step 1: Deploy infrastructure (PoolManager, tokens, oracle)
forge script script/01_DeployInfrastructure.s.sol \
  --rpc-url http://127.0.0.1:8545 \
  --broadcast \
  --start-fresh

# Step 2: Deploy hook via CREATE2 mining
forge script script/02_DeployHook.s.sol \
  --rpc-url http://127.0.0.1:8545 \
  --broadcast \
  --start-fresh

# Step 3: Initialize pool and deploy vault
forge script script/03_InitPoolAndVault.s.sol \
  --rpc-url http://127.0.0.1:8545 \
  --broadcast \
  --start-fresh
```

### 3. Configure Frontend

```bash
cd frontend
npm install
cp .env.example .env
# .env already has correct addresses from .env.example
npm run dev
```

Frontend runs on `http://localhost:5173/`

### 4. Configure MetaMask

1. Open MetaMask settings
2. Add network:
   - Name: Anvil
   - RPC URL: http://127.0.0.1:8545
   - Chain ID: 31337
   - Currency: ETH
3. Import test account:
   - Address: 0x0ea1d6CFDb64Dc3BD8348F4411D9d3205B4250FA
   - Private Key: 0xac0974bec39a17e36ba4a6b4d238ff944bacb476c6b8d6c1f02160950da67c0d
4. Connect to Anvil network

### 5. Use Frontend

1. Open `http://localhost:5173/`
2. Click "Connect Wallet" → Select Anvil network
3. Go to Dashboard
4. Register as curator (Tab 2)
5. Top-up bond
6. Add liquidity (Tab 3)

## Deployed Addresses (After Step 2)

```
Hook:         0x7cEA30C1042C3fd99B44D7720140a2EeAEE50a00
Vault:        0x6dB7Dc58389b6C3dc9F17AE02A24e49693B0B373
Bond Token:   0xdED39D6C49CD9655AcaFdB22612898585A862E24
Token0:       0xA76241a24Eb267261125a06C67a479606DEfEAc0
Token1:       0xC3AF65778e2E91a0731983627F90d74E3E79DD37
Oracle:       0x8272f6e754AaccA71D8ca316F5acd6A360c1868d
Pool Manager: 0x0D9BAf34817Fccd3b3068768E5d20542B66424A5
```

## Key Features Tested

✅ Hook deployed via CREATE2 with correct permission bits  
✅ Bond approval and curator registration  
✅ Bond top-up functionality  
✅ Add liquidity to vault  
✅ Rebalance position  
✅ Error handling for invalid inputs  
✅ Transaction receipts visible  

## Troubleshooting

**MetaMask connection fails**
- Ensure Anvil is running on 127.0.0.1:8545
- Verify network is added to MetaMask
- Reload frontend

**"Data unavailable" in dashboard**
- Check browser console (F12 → Console)
- Verify contract addresses in .env.example match actual deployments
- Try clicking "Refresh" button

**Transaction reverts**
- Ensure curator is registered (Tab 2)
- Check bond is sufficient (required = baseBond + bondPerRiskUnit × maxRebalances × maxRangeWidth)
- If frozen, top-up more bond

## Project Structure

```
root/
├── script/
│   ├── 01_DeployInfrastructure.s.sol  # Deploy base contracts
│   ├── 02_DeployHook.s.sol             # Mine & deploy hook
│   └── 03_InitPoolAndVault.s.sol       # Initialize pool & vault
├── src/
│   ├── CuratorBondHook.sol
│   ├── CuratorVault.sol
│   └── oracle/
│       └── SettlementOracle.sol
├── frontend/
│   ├── .env.example                    # Configuration reference
│   ├── src/
│   │   ├── abis/                       # Contract ABIs
│   │   ├── components/                 # React components
│   │   ├── hooks/                      # Wagmi hooks
│   │   └── config/                     # Wagmi & contract config
│   └── package.json
└── README.md
```

## Next Steps

After deployment:
1. Test all dashboard tabs
2. Verify transaction receipts
3. Check on-chain state matches frontend display
4. Test error scenarios
5. Try rebalancing and settling epochs

For detailed frontend testing guide, see frontend documentation.
