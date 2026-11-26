# CuratorBond Deployment to Anvil - Manual RPC Approach
# This script deploys using Forge's compiled artifacts via RPC calls

param(
    [string]$RPC_URL = "http://127.0.0.1:8545",
    [string]$PRIVATE_KEY = "0xac0974bec39a17e36ba4a6b4d238ff944bacb476c6b8d6c1f02160950da67c0d",
    [string]$DEPLOYER = "0xf39Fd6e51aad88F6F4ce6aB8827279cffFb92266"
)

$ErrorActionPreference = "Stop"

function Write-Header {
    param([string]$Message)
    Write-Host ""
    Write-Host "╔════════════════════════════════════════════════════════╗" -ForegroundColor Cyan
    Write-Host "║ $Message" -ForegroundColor Cyan
    Write-Host "╚════════════════════════════════════════════════════════╝" -ForegroundColor Cyan
    Write-Host ""
}

function Write-Step {
    param([string]$Message)
    Write-Host "→ $Message" -ForegroundColor Green
}

function Write-Info {
    param([string]$Message)
    Write-Host "  $Message" -ForegroundColor Gray
}

function Deploy-Contract {
    param(
        [string]$ContractName,
        [string]$Bytecode,
        [string]$ConstructorArgs = ""
    )
    
    Write-Step "Deploying $ContractName..."
    
    $deployData = $Bytecode
    if ($ConstructorArgs) {
        $deployData += $ConstructorArgs
    }
    
    try {
        $txResult = & cast send --rpc-url $RPC_URL --private-key $PRIVATE_KEY "" "$deployData" 2>&1
        
        if ($LASTEXITCODE -ne 0) {
            Write-Host "Error deploying $($ContractName):" -ForegroundColor Red
            Write-Host $txResult
            return $null
        }
        
        # Extract transaction hash
        $txHash = ($txResult | Select-String "transactionHash:" | Select-Object -First 1).ToString()
        if (-not $txHash) {
            # Try alternate format
            $txHash = $txResult | Select-Object -Last 1
        }
        
        Write-Info "Transaction hash: $txHash"
        
        # Wait for transaction and get receipt
        Start-Sleep -Seconds 2
        $receipt = & cast receipt --rpc-url $RPC_URL $txHash 2>&1
        
        if ($receipt -match "contractAddress" -or $receipt -match "0x[a-fA-F0-9]{40}") {
            # Parse address from receipt
            $lines = $receipt -split '\n'
            foreach ($line in $lines) {
                if ($line -match "contractAddress") {
                    $address = $line -replace ".*?: " -replace "\s+$"
                    Write-Info "✓ $ContractName deployed at: $address"
                    return $address
                }
            }
        }
        
        Write-Host "Failed to extract contract address from receipt" -ForegroundColor Red
        return $null
    }
    catch {
        Write-Host "Exception during deployment: $_" -ForegroundColor Red
        return $null
    }
}

# ============================================================================

Write-Header "CuratorBond Anvil Deployment"

Write-Step "Configuration"
Write-Info "RPC URL: $RPC_URL"
Write-Info "Deployer: $DEPLOYER"
Write-Info "Chain ID: 31337 (Anvil)"

# Verify Anvil connectivity
Write-Step "Verifying Anvil connection..."
$chainId = & cast chain-id --rpc-url $RPC_URL 2>&1
if ($chainId -eq "31337") {
    Write-Info "✓ Connected to Anvil"
} else {
    Write-Host "✗ Not connected to Anvil. Got chain ID: $chainId" -ForegroundColor Red
    exit 1
}

# Read compiled artifacts
Write-Header "Reading Compiled Artifacts"

Write-Step "Loading bytecode from out/"

$hookJsonPath = "out/CuratorBondHook.sol/CuratorBondHook.json"
$vaultJsonPath = "out/CuratorVault.sol/CuratorVault.json"
$oracleJsonPath = "out/SettlementOracle.sol/SettlementOracle.json"

if (-not (Test-Path $hookJsonPath)) {
    Write-Host "✗ Hook artifact not found at $hookJsonPath" -ForegroundColor Red
    exit 1
}

$hookJson = Get-Content $hookJsonPath | ConvertFrom-Json
$vaultJson = Get-Content $vaultJsonPath | ConvertFrom-Json
$oracleJson = Get-Content $oracleJsonPath | ConvertFrom-Json

$hookBytecode = $hookJson.bytecode.object
$vaultBytecode = $vaultJson.bytecode.object
$oracleBytecode = $oracleJson.bytecode.object

Write-Info "Hook bytecode: $(($hookBytecode.Length - 2) / 2) bytes"
Write-Info "Vault bytecode: $(($vaultBytecode.Length - 2) / 2) bytes"
Write-Info "Oracle bytecode: $(($oracleBytecode.Length - 2) / 2) bytes"

# ============================================================================

Write-Header "Deployment Plan"

Write-Info "1. Deploy bond token (ERC20)"
Write-Info "2. Deploy price feeds (Aggregators)"
Write-Info "3. Deploy SettlementOracle"
Write-Info "4. Deploy CuratorBondHook"
Write-Info "5. Initialize pool in PoolManager"
Write-Info "6. Deploy CuratorVault"

Write-Host ""
Write-Host "Note: Due to Forge script limitation with ephemeral addresses," -ForegroundColor Yellow
Write-Host "deploying via direct bytecode is recommended. See documentation." -ForegroundColor Yellow
Write-Host ""
Write-Host "To complete deployment, use cast commands to send the bytecode above." -ForegroundColor Cyan
Write-Host ""

# Save artifact info to file for reference
$deploymentInfo = @{
    "timestamp" = (Get-Date -Format "o")
    "rpc_url" = $RPC_URL
    "chain_id" = 31337
    "deployer" = $DEPLOYER
    "artifacts" = @{
        "hook" = @{
            "name" = "CuratorBondHook"
            "bytecode_size" = "$(($hookBytecode.Length - 2) / 2) bytes"
            "file" = $hookJsonPath
        }
        "vault" = @{
            "name" = "CuratorVault"
            "bytecode_size" = "$(($vaultBytecode.Length - 2) / 2) bytes"
            "file" = $vaultJsonPath
        }
        "oracle" = @{
            "name" = "SettlementOracle"
            "bytecode_size" = "$(($oracleBytecode.Length - 2) / 2) bytes"
            "file" = $oracleJsonPath
        }
    }
}

$deploymentInfo | ConvertTo-Json | Set-Content "deployment_info.json"
Write-Step "Deployment info saved to deployment_info.json"

Write-Header "Next Steps"
Write-Info "1. Use cast send to deploy contracts individually"
Write-Info "2. Update frontend/.env with deployed addresses"
Write-Info "3. Run: npm run dev (in frontend/)"
Write-Info "4. Connect wallet to test protocol"

Write-Host ""
Write-Host "Deployment script ready. See DEPLOYMENT_STATUS.md for detailed instructions." -ForegroundColor Cyan
Write-Host ""
