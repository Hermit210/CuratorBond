import { createConfig, http } from "wagmi";
import { anvil, sepolia } from "wagmi/chains";
import { injected } from "wagmi/connectors";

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

export const wagmiConfig = createConfig({
  chains: [...SUPPORTED_CHAINS],
  connectors: [injected()],
  transports: {
    [anvil.id]: http(getRpcUrl(31337)),
    [sepolia.id]: http(getRpcUrl(11155111)),
  },
});
