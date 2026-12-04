import { createConfig, http } from "wagmi";
import { anvil, sepolia } from "wagmi/chains";
import { injected, walletConnect } from "wagmi/connectors";

export const PUBLIC_SEPOLIA_RPC = "https://ethereum-sepolia-rpc.publicnode.com";

/** Chain shown/read when no wallet is connected. Public builds set VITE_DEFAULT_CHAIN_ID=11155111. */
export const DEFAULT_CHAIN_ID: 31337 | 11155111 =
  Number(import.meta.env.VITE_DEFAULT_CHAIN_ID) === 11155111 ? 11155111 : 31337;

// The first chain in the list is wagmi's default (used while disconnected).
export const SUPPORTED_CHAINS =
  DEFAULT_CHAIN_ID === 11155111 ? ([sepolia, anvil] as const) : ([anvil, sepolia] as const);

function getRpcUrl(chainId: number): string {
  if (chainId === 11155111) {
    return import.meta.env.VITE_SEPOLIA_RPC_URL || PUBLIC_SEPOLIA_RPC;
  }
  return import.meta.env.VITE_ANVIL_RPC_URL || "http://127.0.0.1:8545";
}

/**
 * Connectors:
 * - Every EIP-6963 wallet the browser announces gets its own connector automatically
 *   (wagmi `multiInjectedProviderDiscovery`, on by default). Connecting THAT connector
 *   connects THAT wallet's provider.
 * - `injected()` is the generic window.ethereum fallback for wallets without EIP-6963.
 * - WalletConnect is only added when a real project id is configured.
 */
function getConnectors() {
  const list = [injected()];
  const projectId = import.meta.env.VITE_WALLETCONNECT_PROJECT_ID;
  if (projectId && projectId !== "YOUR_PROJECT_ID") {
    list.push(walletConnect({ projectId }) as unknown as ReturnType<typeof injected>);
  }
  return list;
}

export const wagmiConfig = createConfig({
  chains: SUPPORTED_CHAINS,
  connectors: getConnectors(),
  multiInjectedProviderDiscovery: true,
  transports: {
    [anvil.id]: http(getRpcUrl(31337)),
    [sepolia.id]: http(getRpcUrl(11155111)),
  },
});
