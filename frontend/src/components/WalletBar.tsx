import { AlertTriangle, LogOut, Wallet } from "lucide-react";
import { useAccount, useConnect, useDisconnect, useSwitchChain } from "wagmi";
import { SUPPORTED_CHAINS } from "../config/wagmi";
import { getNetworkConfig } from "../config/networks";
import { shortAddr } from "../utils/format";

export function WalletBar() {
  const { address, isConnected, chainId } = useAccount();
  const { connect, connectors, isPending } = useConnect();
  const { disconnect } = useDisconnect();
  const { switchChain, isPending: isSwitching } = useSwitchChain();

  const isSupported = chainId === 31337 || chainId === 11155111;
  const networkConfig = getNetworkConfig(chainId);

  return (
    <div className="wallet-bar">
      {isConnected ? (
        <>
          {!isSupported ? (
            <button
              type="button"
              className="btn btn-danger"
              onClick={() => switchChain({ chainId: SUPPORTED_CHAINS[0].id })}
              disabled={isSwitching}
            >
              <AlertTriangle size={14} />
              {isSwitching ? "Switching…" : `Switch to Supported Network`}
            </button>
          ) : (
            <span className="badge badge-success">
              {networkConfig?.name} ({chainId})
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
