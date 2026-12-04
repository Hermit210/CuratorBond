import { useCallback, useState } from "react";
import type { Hex } from "viem";
import { useAccount, usePublicClient, useWriteContract } from "wagmi";
import { getNetworkConfig } from "../config/networks";
import { decodeProtocolError } from "../utils/errors";

export type TxPhase = "idle" | "simulating" | "awaiting_signature" | "pending" | "success" | "error";

export interface TxState {
  phase: TxPhase;
  label: string;
  hash?: Hex;
  error?: string;
}

export function useContractTx(onConfirmed?: () => Promise<void> | void) {
  const { address, chainId } = useAccount();
  const publicClient = usePublicClient();
  const { writeContractAsync } = useWriteContract();
  const [tx, setTx] = useState<TxState>({ phase: "idle", label: "" });

  const resetTx = useCallback(() => setTx({ phase: "idle", label: "" }), []);

  const execute = useCallback(
    async (label: string, request: Parameters<typeof writeContractAsync>[0]) => {
      if (!address) {
        setTx({ phase: "error", label, error: "Connect a wallet before submitting transactions." });
        return undefined;
      }
      
      // Verify chain is supported
      const supportedChain = getNetworkConfig(chainId);
      if (!supportedChain || (chainId !== 31337 && chainId !== 11155111)) {
        setTx({ phase: "error", label, error: `Switch network to Anvil (31337) or Sepolia (11155111). Current: ${chainId}` });
        return undefined;
      }
      
      if (!publicClient) {
        setTx({ phase: "error", label, error: "RPC public client is unavailable." });
        return undefined;
      }

      try {
        setTx({ phase: "simulating", label });
        await publicClient.simulateContract({
          account: address,
          address: request.address,
          abi: request.abi,
          functionName: request.functionName,
          args: request.args,
          value: request.value,
        } as Parameters<typeof publicClient.simulateContract>[0]);

        setTx({ phase: "awaiting_signature", label });
        const hash = await writeContractAsync(request);

        setTx({ phase: "pending", label, hash });
        const receipt = await publicClient.waitForTransactionReceipt({ hash });
        if (receipt.status !== "success") {
          setTx({ phase: "error", label, hash, error: "Transaction reverted on-chain." });
          return undefined;
        }

        setTx({ phase: "success", label, hash });
        try {
          if (onConfirmed) await onConfirmed();
        } catch {
          // Receipt is confirmed; a failed state refresh must not mask that. User can press Refresh.
        }
        return receipt;
      } catch (err) {
        setTx({ phase: "error", label, error: decodeProtocolError(err) });
        return undefined;
      }
    },
    [address, chainId, publicClient, writeContractAsync, onConfirmed],
  );

  return { tx, execute, resetTx };
}

