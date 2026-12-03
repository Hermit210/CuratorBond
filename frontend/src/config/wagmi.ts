import { createConfig, http } from "wagmi";
import { anvil, sepolia } from "wagmi/chains";
import { injected, walletConnect } from "wagmi/connectors";

export const SUPPORTED_CHAINS = [anvil, sepolia] as const;

// Get RPC URL based on chain - use separate env vars for each network
function getRpcUrl(chainId: number): string {
  if (chainId === 31337) {
    return import.meta.env.VITE_ANVIL_RPC_URL || "http://127.0.0.1:8545";
  }
  if (chainId === 11155111) {
    return import.meta.env.VITE_SEPOLIA_RPC_URL || "https://sepolia.infura.io/v3/YOUR_INFURA_KEY";
  }
  return "http://127.0.0.1:8545";
}

// Build connectors list - EIP-6963 discovery first, then WalletConnect if configured
function getConnectors() {
  const connectors: ReturnType<typeof injected | typeof walletConnect>[] = [];
  
  // Always include injected (EIP-6963 + legacy window.ethereum)
  connectors.push(injected());
  
  // Add WalletConnect if project ID is configured
  const projectId = import.meta.env.VITE_WALLETCONNECT_PROJECT_ID;
  if (projectId && projectId !== "YOUR_PROJECT_ID" && projectId.length > 0) {
    connectors.push(
      walletConnect({
        projectId,
      })
    );
  }
  
  return connectors;
}

export const wagmiConfig = createConfig({
  chains: [...SUPPORTED_CHAINS],
  connectors: getConnectors(),
  transports: {
    [anvil.id]: http(getRpcUrl(31337)),
    [sepolia.id]: http(getRpcUrl(11155111)),
  },
});
