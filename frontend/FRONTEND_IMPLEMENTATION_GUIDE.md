# CuratorBond Frontend - Multi-Wallet Implementation Guide

## Overview

This guide documents the multi-wallet implementation for the CuratorBond frontend, including EIP-6963 wallet discovery, real contract interaction, and proper wallet state management.

## Architecture Changes

### 1. Wallet Discovery & Connection

**Before:** Single "Connect Wallet" button that only supported MetaMask via `injected()` connector.

**Now:** 
- EIP-6963 wallet discovery with automatic detection of installed wallets
- Fallback to legacy `window.ethereum` for non-EIP-6963 wallets
- Optional WalletConnect support for mobile wallets
- Multi-wallet selection modal with wallet icons

### 2. Key Files

- **`src/config/wagmi.ts`** - Wagmi configuration with multi-connector support
- **`src/hooks/useEip6963Wallets.ts`** - EIP-6963 wallet discovery hook
- **`src/components/WalletBar.tsx`** - Wallet connection UI with modal
- **`src/components/WalletBar.css`** - Modal styling
- **`src/hooks/useProtocolState.ts`** - Real contract reads (unchanged, fully connected)

## Implementation Details

### Wallet Discovery (EIP-6963)

The `useEip6963Wallets` hook:

1. **Listens for EIP-6963 events:**
   - Dispatches `eip6963:requestProvider` event on mount
   - Collects all providers that announce themselves via `eip6963:announceProvider`

2. **Fallback to legacy `window.ethereum`:**
   - After 500ms timeout (allowing EIP-6963 providers to respond), checks for `window.ethereum`
   - Detects wallet type (MetaMask, Phantom, Coinbase, OKX) via specific properties
   - Creates a provider entry for legacy wallets not announcing via EIP-6963

3. **Returns discovered wallets** with metadata:
   - `uuid` - Unique identifier
   - `name` - Human-readable wallet name
   - `icon` - Base64-encoded SVG or image URL
   - `rdns` - Reverse DNS identifier
   - `provider` - EIP-1193 provider object

### Wallet Connection Flow

```
User clicks "Connect Wallet"
  ↓
WalletBar shows modal with discovered wallets
  ↓
User selects wallet
  ↓
Wagmi `connect()` with appropriate connector
  ↓
Wallet prompts user to approve connection
  ↓
Connected! WalletBar shows address + network + disconnect button
```

### Smart Contract Interaction

All dashboard panels connect to real contract state via `useProtocolState`:

**Hook reads (automatically updated):**
- Vault state: curator, depositor, position liquidity, vault closed status
- Curator state: bond amount, cumulative alpha, HWM, rebalance count
- Token metadata: symbols and decimals
- Wallet balances: bond, token0, token1

**Curator-only actions (gated by role check):**
- Register curator & post bond
- Deposit & add liquidity
- Rebalance position
- Claim performance fees
- Top up bond

**Depositor-only actions:**
- Initiate withdrawals

**All users:**
- View vault state
- Read claimable fees and slashed bonds

### Network Configuration

**Supported networks:**
- Anvil (local testnet): Chain ID 31337
- Sepolia (Ethereum testnet): Chain ID 11155111

**Contract addresses:**
- Loaded from `src/config/networks.ts` (network-specific)
- Can be overridden via environment variables
- Validated for proper address format before contract calls

### Error Handling

The dashboard properly handles:

1. **Wallet errors:**
   - User rejection of connection
   - Unsupported chain (shows "Switch to Supported Network" button)
   - Network switching in progress

2. **RPC errors:**
   - Shows banner: "RPC read error while fetching contract state"
   - Allows manual refresh via "Refresh" button

3. **Contract permission errors:**
   - Curator-only actions disabled if not curator wallet
   - Shows warning if connected wallet is not the vault curator
   - Frozen curator shows warning and disables liquidity modifications

## Configuration

### Environment Variables

```env
# Anvil (required for local development)
VITE_ANVIL_RPC_URL=http://127.0.0.1:8545

# Anvil deployed contracts (from deployment_info.json)
VITE_HOOK_ADDRESS=0x...
VITE_VAULT_ADDRESS=0x...
VITE_ORACLE_ADDRESS=0x...
VITE_BOND_TOKEN_ADDRESS=0x...
VITE_TOKEN0_ADDRESS=0x...
VITE_TOKEN1_ADDRESS=0x...
VITE_POOL_ID=0x...

# Sepolia RPC (optional, for Sepolia deployment)
VITE_SEPOLIA_RPC_URL=https://sepolia.infura.io/v3/YOUR_INFURA_KEY

# Sepolia contract addresses (optional)
VITE_SEPOLIA_HOOK_ADDRESS=0x...
VITE_SEPOLIA_VAULT_ADDRESS=0x...
# ... etc

# WalletConnect (optional, for mobile wallet support)
VITE_WALLETCONNECT_PROJECT_ID=your_project_id_here
```

### WalletConnect Setup (Optional)

To enable mobile wallet support via WalletConnect:

1. Register at https://cloud.walletconnect.com
2. Create a new project and get the `projectId`
3. Add to `.env.local`:
   ```env
   VITE_WALLETCONNECT_PROJECT_ID=your_project_id
   ```
4. Restart development server
5. "WalletConnect" option will appear in wallet selection modal

If not configured, only EIP-6963 and legacy `window.ethereum` wallets will be available.

## Testing Wallet Discovery

### Local Development

```bash
# Start the development server
cd frontend
npm install
npm run dev
```

Then test with:

1. **MetaMask:** Install MetaMask extension → connect via modal
2. **Phantom:** Install Phantom extension → connect via modal
3. **Any EIP-6963 wallet:** Discover and connect via modal

### Manual Wallet Simulation

If testing without actual wallets, the discovery hook will:
- Return empty array if no wallets installed
- Show "No wallets detected" message
- Suggest installing a Web3 wallet

## Contract Interaction Examples

### Reading Vault State

```typescript
const { state } = useProtocolState(addresses);

// Access real on-chain data
state.vaultCurator        // Current curator address
state.positionLiquidity   // Current LP position liquidity
state.vaultClosed         // Is vault in exit-only mode
state.curatorState        // { bond, cumAlpha, hwm, rebalancesThisEpoch, frozen }
```

### Writing Transactions

```typescript
const { txRunner } = useContractTx();

// Execute contract function
txRunner.execute("Deposit & Add Liquidity", {
  address: vaultAddress,
  abi: curatorVaultAbi,
  functionName: "depositAndAddLiquidity",
  args: [/* ... */],
});
```

## Supported Wallets

### EIP-6963 Discovery
- MetaMask
- Phantom
- Coinbase Wallet
- OKX Wallet
- Rabby Wallet
- Trust Wallet (EIP-6963 mode)
- Ledger (with EIP-6963 plugin)
- Trezor (with EIP-6963 adapter)
- And any other EIP-6963-compliant wallet

### Legacy window.ethereum
- MetaMask (fallback if EIP-6963 not available)
- And other wallets providing `window.ethereum`

### Mobile via WalletConnect
- MetaMask Mobile
- Phantom Mobile
- Coinbase Wallet Mobile
- Trust Wallet
- And any WalletConnect-compatible mobile wallet

## Development Notes

### Why Not AppKit?

The implementation uses Wagmi v2 + EIP-6963 instead of Reown's AppKit because:

- **Minimal dependencies:** Wagmi is already installed; no new packages needed
- **True wallet discovery:** EIP-6963 discovers actually-installed wallets, not a hardcoded list
- **Correct semantics:** AppKit adds unnecessary UI/UX abstractions
- **Proper error handling:** Wallets rejected connections properly distinguished from RPC failures

### Limitations

1. **Multiple wallets in one browser:** User can only connect one wallet at a time (Wagmi limitation, not a bug—this is Web3 standard)
2. **Wallet switching:** To use a different wallet, disconnect first, then reconnect with a different wallet
3. **Local Anvil:** Only works with localhost RPC; cannot bridge to production networks in Anvil mode (expected)

## Future Enhancements

1. **Multi-wallet session support:** Store connection history, allow quick reconnection
2. **Custom RPC endpoints:** Allow users to configure RPC endpoints in UI
3. **Testnet faucet integration:** Auto-fund test wallets for Sepolia
4. **ENS resolution:** Show ENS names for addresses when available
5. **Hardware wallet optimization:** Dedicated UX for Ledger/Trezor, reduce signing prompts

## Deployment

### Local Development
```bash
# Terminal 1: Start Anvil
anvil

# Terminal 2: Deploy contracts
forge script DeployInfrastructure --rpc-url http://127.0.0.1:8545 --broadcast

# Terminal 3: Start frontend dev server
cd frontend && npm run dev
```

### Sepolia Testnet
1. Get Sepolia RPC endpoint (Infura, Alchemy, QuickNode)
2. Deploy contracts to Sepolia
3. Update `.env` with Sepolia contract addresses
4. Add Sepolia RPC to Wagmi config (already done in `src/config/wagmi.ts`)
5. Users connect with any EIP-6963 wallet to Sepolia network
6. Frontend automatically loads Sepolia contract addresses

### Production (Ethereum Mainnet)
Add mainnet chain to `src/config/wagmi.ts`:
```typescript
import { mainnet } from "wagmi/chains";

export const SUPPORTED_CHAINS = [mainnet, anvil, sepolia] as const;
```

Then:
1. Deploy contracts to mainnet
2. Configure mainnet RPC and contract addresses in env
3. Users connect with any wallet to mainnet
4. Full protocol interaction available

## Troubleshooting

| Issue | Solution |
|-------|----------|
| "No wallets detected" | Install MetaMask or other EIP-6963 wallet in browser |
| "Switch to Supported Network" | Click button to automatically switch to Anvil or Sepolia |
| Dashboard shows "Data unavailable" | Check RPC endpoint in .env, verify local Anvil running |
| Transaction always fails | Verify connected wallet is vault curator for curator actions |
| Wallet not appearing in modal | Check if wallet supports EIP-6963; may need to enable it in wallet settings |

## See Also

- [EIP-6963 Standard](https://eips.ethereum.org/EIPS/eip-6963)
- [Wagmi Documentation](https://wagmi.sh)
- [Viem Documentation](https://viem.sh)
- [CuratorBond Architecture](../ARCHITECTURE_REVIEW.md)
- [Deployment Instructions](../DEPLOYMENT_INSTRUCTIONS.md)
