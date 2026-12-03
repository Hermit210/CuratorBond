import type { Address, Hex } from "viem";
import { isAddress, isHex } from "viem";
import { getNetworkAddresses } from "./networks";

export interface ProtocolAddresses {
  hookAddress: Address | "";
  vaultAddress: Address | "";
  oracleAddress: Address | "";
  bondTokenAddress: Address | "";
  token0Address: Address | "";
  token1Address: Address | "";
  poolId: Hex | "";
  poolFee: number;
  tickSpacing: number;
}

const STORAGE_KEY = "curatorbond.addresses.v1";

export function loadInitialAddresses(): ProtocolAddresses {
  // First, try to get from network-specific env vars
  const chainId = parseInt(import.meta.env.VITE_CHAIN_ID || "31337");
  const networkAddresses = getNetworkAddresses(chainId);

  const fromEnv: ProtocolAddresses = {
    hookAddress: networkAddresses.hookAddress,
    vaultAddress: networkAddresses.vaultAddress,
    oracleAddress: networkAddresses.oracleAddress,
    bondTokenAddress: networkAddresses.bondTokenAddress,
    token0Address: networkAddresses.token0Address,
    token1Address: networkAddresses.token1Address,
    poolId: networkAddresses.poolId as Hex,
    poolFee: networkAddresses.poolFee,
    tickSpacing: networkAddresses.tickSpacing,
  };

  try {
    const raw = localStorage.getItem(STORAGE_KEY);
    if (!raw) return fromEnv;
    const saved = JSON.parse(raw) as Partial<ProtocolAddresses>;
    return { ...fromEnv, ...saved };
  } catch {
    return fromEnv;
  }
}

export function saveAddresses(next: ProtocolAddresses): void {
  try {
    localStorage.setItem(STORAGE_KEY, JSON.stringify(next));
  } catch {
    // ignore storage errors
  }
}

export function asValidAddress(value: string): Address | undefined {
  return isAddress(value) ? (value as Address) : undefined;
}

export function asValidBytes32(value: string): Hex | undefined {
  return isHex(value) && value.length === 66 ? (value as Hex) : undefined;
}
