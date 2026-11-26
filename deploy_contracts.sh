#!/bin/bash
# CuratorBond Automated Deployment to Anvil
# Usage: ./deploy_contracts.sh [rpc_url] [private_key]

set -e

RPC_URL="${1:-http://127.0.0.1:8545}"
PRIVATE_KEY="${2:-0xac0974bec39a17e36ba4a6b4d238ff944bacb476c6b8d6c1f02160950da67c0d}"
DEPLOYER="0xf39Fd6e51aad88F6F4ce6aB8827279cffFb92266"

echo "╔════════════════════════════════════════════════════════╗"
echo "║      CuratorBond Automated Deployment to Anvil         ║"
echo "╚════════════════════════════════════════════════════════╝"
echo ""

# Verify Anvil is running
echo "→ Checking Anvil connectivity..."
CHAIN_ID=$(cast chain-id --rpc-url $RPC_URL)
if [ "$CHAIN_ID" != "31337" ]; then
    echo "✗ Not connected to Anvil. Got chain ID: $CHAIN_ID"
    exit 1
fi
echo "  ✓ Connected to Anvil (chain ID: 31337)"
echo ""

# Get bytecode
echo "→ Loading compiled artifacts..."
HOOK_BYTECODE=$(jq -r '.bytecode.object' out/CuratorBondHook.sol/CuratorBondHook.json)
VAULT_BYTECODE=$(jq -r '.bytecode.object' out/CuratorVault.sol/CuratorVault.json)
ORACLE_BYTECODE=$(jq -r '.bytecode.object' out/SettlementOracle.sol/SettlementOracle.json)
echo "  ✓ Bytecode loaded"
echo ""

# Encode constructor arguments
echo "→ Encoding constructor arguments..."

# MockERC20 constructor: (string, string, uint8)
BOND_TOKEN_ARGS=$(cast abi-encode "constructor(string,string,uint8)" "Curator Bond" "CBOND" 18)
echo "  ✓ Bond token args encoded"

# MockAggregatorV3 constructor: (uint8)
FEED_ARGS=$(cast abi-encode "constructor(uint8)" 8)
echo "  ✓ Feed args encoded"
echo ""

echo "→ Important: This script requires MockERC20 and MockAggregatorV3 bytecode"
echo "  which must be extracted separately from out/ or compiled."
echo ""
echo "For now, the deployment flow is documented in DEPLOY_GUIDE.md"
echo ""
echo "Next steps:"
echo "1. Read DEPLOY_GUIDE.md for step-by-step manual deployment"
echo "2. Use cast send commands to deploy each contract"
echo "3. Configure frontend/.env with deployed addresses"
echo "4. Run: cd frontend && npm run dev"
echo ""
