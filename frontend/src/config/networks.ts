import type { Address } from "viem";

export interface NetworkConfig {
  chainId: number;
  name: string;
  rpcUrl: string;
  blockExplorer: string;
  blockExplorerName: string;
  nativeCurrency: {
    name: string;
    symbol: string;
    decimals: number;
  };
}

export interface NetworkAddresses {
  hookAddress: Address | "";
  vaultAddress: Address | "";
  oracleAddress: Address | "";
  bondTokenAddress: Address | "";
  token0Address: Address | "";
  token1Address: Address | "";
  poolId: `0x${string}` | "";
  poolFee: number;
  tickSpacing: number;
}

// Network configurations
export const NETWORKS: Record<number, NetworkConfig> = {
  31337: {
    chainId: 31337,
    name: "Anvil (Local)",
    rpcUrl: import.meta.env.VITE_ANVIL_RPC_URL || "http://127.0.0.1:8545",
    blockExplorer: "http://localhost:3000",
    blockExplorerName: "Local",
    nativeCurrency: {
      name: "Ether",
      symbol: "ETH",
      decimals: 18,
    },
  },
  11155111: {
    chainId: 11155111,
    name: "Sepolia",
    rpcUrl: import.meta.env.VITE_SEPOLIA_RPC_URL || "https://sepolia.infura.io/v3/YOUR_INFURA_KEY",
    blockExplorer: "https://sepolia.etherscan.io",
    blockExplorerName: "Etherscan",
    nativeCurrency: {
      name: "Sepolia Ether",
      symbol: "SepoliaETH",
      decimals: 18,
    },
  },
};

// Contract addresses per network
export const NETWORK_ADDRESSES: Record<number, NetworkAddresses> = {
  31337: {
    // Anvil - from local deployment
    hookAddress:
      (import.meta.env.VITE_HOOK_ADDRESS as Address | undefined) || "0xA79529CA425E3c075b7460BF5b90beC83c640A00",
    vaultAddress:
      (import.meta.env.VITE_VAULT_ADDRESS as Address | undefined) || "0xc6e7DF5E7b4f2A278906862b61205850344D4e7d",
    oracleAddress:
      (import.meta.env.VITE_ORACLE_ADDRESS as Address | undefined) || "0x9A9f2CCfdE556A7E9Ff0848998Aa4a0CFD8863AE",
    bondTokenAddress:
      (import.meta.env.VITE_BOND_TOKEN_ADDRESS as Address | undefined) || "0x8A791620dd6260079BF849Dc5567aDC3F2FdC318",
    token0Address:
      (import.meta.env.VITE_TOKEN0_ADDRESS as Address | undefined) || "0x0165878A594ca255338adfa4d48449f69242Eb8F",
    token1Address:
      (import.meta.env.VITE_TOKEN1_ADDRESS as Address | undefined) || "0x5FC8d32690cc91D4c39d9d3abcBD16989F875707",
    poolId:
      (import.meta.env.VITE_POOL_ID as `0x${string}` | undefined) ||
      "0xcf7f346c3e0b09131fb1050d1d6117968da36961be1ac8544ed2b28fd015e7a3",
    poolFee: 3000,
    tickSpacing: 60,
  },
  11155111: {
    // Sepolia - populated from deployment
    hookAddress: (import.meta.env.VITE_SEPOLIA_HOOK_ADDRESS as Address | undefined) || "",
    vaultAddress: (import.meta.env.VITE_SEPOLIA_VAULT_ADDRESS as Address | undefined) || "",
    oracleAddress: (import.meta.env.VITE_SEPOLIA_ORACLE_ADDRESS as Address | undefined) || "",
    bondTokenAddress: (import.meta.env.VITE_SEPOLIA_BOND_TOKEN_ADDRESS as Address | undefined) || "",
    token0Address: (import.meta.env.VITE_SEPOLIA_TOKEN0_ADDRESS as Address | undefined) || "",
    token1Address: (import.meta.env.VITE_SEPOLIA_TOKEN1_ADDRESS as Address | undefined) || "",
    poolId: (import.meta.env.VITE_SEPOLIA_POOL_ID as `0x${string}` | undefined) || "",
    poolFee: 3000,
    tickSpacing: 60,
  },
};

export function getNetworkConfig(chainId: number | undefined): NetworkConfig | null {
  if (!chainId) return NETWORKS[31337];
  return NETWORKS[chainId] || null;
}

export function getNetworkAddresses(chainId: number | undefined): NetworkAddresses {
  if (!chainId) return NETWORK_ADDRESSES[31337];
  // Do NOT fallback to Anvil for other chains - return empty addresses instead
  return NETWORK_ADDRESSES[chainId] || {
    hookAddress: "",
    vaultAddress: "",
    oracleAddress: "",
    bondTokenAddress: "",
    token0Address: "",
    token1Address: "",
    poolId: "",
    poolFee: 3000,
    tickSpacing: 60,
  };
}

export function getBlockExplorerUrl(chainId: number, type: "address" | "tx" | "block", value: string): string {
  const network = getNetworkConfig(chainId);
  if (!network) return "";

  if (chainId === 31337) {
    // Local network - return placeholder
    return `${network.blockExplorer}/${type}/${value}`;
  }

  if (chainId === 11155111) {
    // Sepolia Etherscan
    if (type === "address") return `${network.blockExplorer}/address/${value}`;
    if (type === "tx") return `${network.blockExplorer}/tx/${value}`;
    if (type === "block") return `${network.blockExplorer}/block/${value}`;
  }

  return "";
}
