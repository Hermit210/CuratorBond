import { useEffect, useState } from "react";
import { useAccount, useChainId } from "wagmi";
import { getNetworkAddresses } from "../config/networks";
import type { ProtocolAddresses } from "../config/contracts";

/**
 * Runtime hook that returns addresses for the currently connected chain.
 * Reloads addresses when wallet switches chains or disconnects.
 * Returns empty addresses if network is unsupported.
 */
export function useNetworkAddresses(): ProtocolAddresses {
  const chainId = useChainId();
  const { isConnected } = useAccount();
  const [addresses, setAddresses] = useState<ProtocolAddresses>(() => getNetworkAddresses(chainId));

  useEffect(() => {
    // Update addresses when chain changes
    setAddresses(getNetworkAddresses(chainId));
  }, [chainId]);

  // Safety check: if connected to unsupported chain, return empty addresses
  if (isConnected && ![31337, 11155111].includes(chainId)) {
    return {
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

  return addresses;
}
