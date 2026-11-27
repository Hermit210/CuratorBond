import type { Address, Hex } from "viem";
import { isAddress, isHex } from "viem";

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

const STORAGE_KEY = "curatorbond.local.addresses.v1";

export function loadInitialAddresses(): ProtocolAddresses {
  const fromEnv: ProtocolAddresses = {
    hookAddress: (import.meta.env.VITE_HOOK_ADDRESS as Address | undefined) || "",
    vaultAddress: (import.meta.env.VITE_VAULT_ADDRESS as Address | undefined) || "",
    oracleAddress: (import.meta.env.VITE_ORACLE_ADDRESS as Address | undefined) || "",
    bondTokenAddress: (import.meta.env.VITE_BOND_TOKEN_ADDRESS as Address | undefined) || "",
    token0Address: (import.meta.env.VITE_TOKEN0_ADDRESS as Address | undefined) || "",
    token1Address: (import.meta.env.VITE_TOKEN1_ADDRESS as Address | undefined) || "",
    poolId: (import.meta.env.VITE_POOL_ID as Hex | undefined) || "",
    poolFee: Number(import.meta.env.VITE_POOL_FEE || 3000),
    tickSpacing: Number(import.meta.env.VITE_TICK_SPACING || 60),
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
