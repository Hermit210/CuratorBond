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

/**
 * Manual address overrides are stored PER CHAIN. The legacy un-namespaced key
 * (v1) could leak Anvil addresses into Sepolia, so it is never read and is
 * removed on first load.
 */
const LEGACY_STORAGE_KEY = "curatorbond.addresses.v1";
const storageKey = (chainId: number) => `curatorbond.addresses.v2.${chainId}`;

const OVERRIDABLE_KEYS = [
  "hookAddress",
  "vaultAddress",
  "oracleAddress",
  "bondTokenAddress",
  "token0Address",
  "token1Address",
  "poolId",
] as const;

function removeLegacyKey(): void {
  try {
    localStorage.removeItem(LEGACY_STORAGE_KEY);
  } catch {
    // ignore storage errors
  }
}

export function loadOverrides(chainId: number): Partial<ProtocolAddresses> {
  removeLegacyKey();
  try {
    const raw = localStorage.getItem(storageKey(chainId));
    if (!raw) return {};
    const parsed = JSON.parse(raw) as Record<string, unknown>;
    const out: Partial<ProtocolAddresses> = {};
    for (const key of OVERRIDABLE_KEYS) {
      const value = parsed[key];
      if (typeof value !== "string") continue;
      if (key === "poolId") {
        if (value === "" || asValidBytes32(value)) out.poolId = value as Hex | "";
      } else if (value === "" || isAddress(value)) {
        (out as Record<string, unknown>)[key] = value;
      }
    }
    return out;
  } catch {
    return {};
  }
}

/** Addresses for exactly one chain: that chain's env/default config plus that chain's own overrides. */
export function loadAddressesForChain(chainId: number): ProtocolAddresses {
  return { ...getNetworkAddresses(chainId), ...loadOverrides(chainId) } as ProtocolAddresses;
}

export function hasOverrides(chainId: number): boolean {
  try {
    return localStorage.getItem(storageKey(chainId)) !== null;
  } catch {
    return false;
  }
}

export function saveAddressesForChain(chainId: number, next: ProtocolAddresses): void {
  try {
    localStorage.setItem(storageKey(chainId), JSON.stringify(next));
  } catch {
    // ignore storage errors
  }
}

export function clearOverrides(chainId: number): void {
  try {
    localStorage.removeItem(storageKey(chainId));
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
