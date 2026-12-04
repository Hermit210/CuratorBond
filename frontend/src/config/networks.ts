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
    rpcUrl: import.meta.env.VITE_SEPOLIA_RPC_URL || "https://ethereum-sepolia-rpc.publicnode.com",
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
      (import.meta.env.VITE_HOOK_ADDRESS as Address | undefined) || "0x92704b3cba25cbb096550ef0b7303dde6e740a00",
    vaultAddress:
      (import.meta.env.VITE_VAULT_ADDRESS as Address | undefined) || "0x3aa5ebb10dc797cac828524e59a333d0a371443c",
    oracleAddress:
      (import.meta.env.VITE_ORACLE_ADDRESS as Address | undefined) || "0x959922be3caee4b8cd9a407cc3ac1c251c2007b1",
    bondTokenAddress:
      (import.meta.env.VITE_BOND_TOKEN_ADDRESS as Address | undefined) || "0x2279b7a0a67db372996a5fab50d91eaa73d2ebe6",
    token0Address:
      (import.meta.env.VITE_TOKEN0_ADDRESS as Address | undefined) || "0x5FC8d32690cc91D4c39d9d3abcBD16989F875707",
    token1Address:
      (import.meta.env.VITE_TOKEN1_ADDRESS as Address | undefined) || "0xDc64a140Aa3E981100a9becA4E685f962f0cF6C9",
    poolId:
      (import.meta.env.VITE_POOL_ID as `0x${string}` | undefined) ||
      "0x55623e5164165d3826defff1461f3bc85363a0412a749e70dba7337ba1a92c4b",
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

