import { useCallback, useMemo, useState } from "react";
import { useAccount, useChainId } from "wagmi";
import {
  clearOverrides,
  hasOverrides,
  loadAddressesForChain,
  saveAddressesForChain,
  type ProtocolAddresses,
} from "../config/contracts";

export const SUPPORTED_CHAIN_IDS = [31337, 11155111] as const;

const EMPTY_ADDRESSES: ProtocolAddresses = {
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

export function isSupportedChain(chainId: number | undefined): boolean {
  return chainId === 31337 || chainId === 11155111;
}

/**
 * Single source of truth for "which chain / which addresses" in the UI.
 * - Connected: the wallet's actual chain.
 * - Disconnected: the app's default read chain.
 * Addresses and manual overrides are always scoped to that one chain, so
 * Anvil values can never be shown or used while on Sepolia (and vice versa).
 * Unsupported chains get empty addresses.
 */
export function useActiveNetwork() {
  const { isConnected, chainId: walletChainId } = useAccount();
  const configChainId = useChainId();
  const chainId = isConnected ? walletChainId : configChainId;
  const supported = isSupportedChain(chainId);

  const [version, setVersion] = useState(0);

  const addresses = useMemo<ProtocolAddresses>(() => {
    if (chainId === undefined || !supported) return EMPTY_ADDRESSES;
    return loadAddressesForChain(chainId);
    // `version` forces a reload after save/reset.
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [chainId, supported, version]);

  const save = useCallback(
    (next: ProtocolAddresses) => {
      if (chainId === undefined || !supported) return;
      saveAddressesForChain(chainId, next);
      setVersion((v) => v + 1);
    },
    [chainId, supported],
  );

  const reset = useCallback(() => {
    if (chainId === undefined || !supported) return;
    clearOverrides(chainId);
    setVersion((v) => v + 1);
  }, [chainId, supported]);

  const overridden = chainId !== undefined && supported ? hasOverrides(chainId) : false;

  return { chainId, supported, isConnected, addresses, save, reset, overridden };
}
