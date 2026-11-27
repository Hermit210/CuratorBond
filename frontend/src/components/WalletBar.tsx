import { AlertTriangle, LogOut, Wallet } from "lucide-react";
import { useAccount, useConnect, useDisconnect, useSwitchChain } from "wagmi";
import { SUPPORTED_CHAIN } from "../config/wagmi";
import { shortAddr } from "../utils/format";

export function WalletBar() {
  const { address, isConnected, chainId } = useAccount();
  const { connect, connectors, isPending } = useConnect();
  const { disconnect } = useDisconnect();
  const { switchChain, isPending: isSwitching } = useSwitchChain();

  const wrongNetwork = isConnected && chainId !== SUPPORTED_CHAIN.id;

  return (
    <div className="wallet-bar">
      {isConnected ? (
        <>
          {wrongNetwork ? (
            <button
              type="button"
              className="btn btn-danger"
              onClick={() => switchChain({ chainId: SUPPORTED_CHAIN.id })}
              disabled={isSwitching}
            >
              <AlertTriangle size={14} />
              {isSwitching ? "Switching…" : `Switch to ${SUPPORTED_CHAIN.name} (${SUPPORTED_CHAIN.id})`}
            </button>
          ) : (
            <span className="badge badge-success">
              {SUPPORTED_CHAIN.name} ({SUPPORTED_CHAIN.id})
            </span>
          )}
          <span className="badge badge-neutral tabular">{shortAddr(address)}</span>
          <button type="button" className="btn btn-secondary" onClick={() => disconnect()}>
            <LogOut size={14} />
            Disconnect
          </button>
        </>
      ) : (
        <button
          type="button"
          className="btn btn-primary"
          disabled={isPending || connectors.length === 0}
          onClick={() => connect({ connector: connectors[0] })}
        >
          <Wallet size={14} />
          {isPending ? "Connecting…" : "Connect Wallet"}
        </button>
      )}
    </div>
  );
}
