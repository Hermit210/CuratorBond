import { AlertTriangle, LogOut, Wallet, X } from "lucide-react";
import { useEffect, useState } from "react";
import { useAccount, useConnect, useDisconnect, useSwitchChain } from "wagmi";
import { getNetworkConfig } from "../config/networks";
import { DEFAULT_CHAIN_ID } from "../config/wagmi";
import { isSupportedChain } from "../hooks/useNetworkAddresses";
import { shortAddr } from "../utils/format";
import "./WalletBar.css";

function describeConnectError(error: Error | null): string | undefined {
  if (!error) return undefined;
  const msg = error.message ?? "";
  if (/user rejected|rejected the request|denied/i.test(msg) || (error as { code?: number }).code === 4001) {
    return "Connection request was rejected in the wallet.";
  }
  return msg.split("\n")[0] || "Wallet connection failed.";
}

export function WalletBar() {
  const { address, isConnected, chainId, connector: activeConnector } = useAccount();
  const { connect, connectors, isPending, error: connectError, reset: resetConnect, variables } = useConnect();
  const { disconnect } = useDisconnect();
  const { switchChain, isPending: isSwitching, error: switchError } = useSwitchChain();
  const [showWalletModal, setShowWalletModal] = useState(false);

  const isSupported = isSupportedChain(chainId);
  const networkConfig = getNetworkConfig(chainId);
  const defaultNetwork = getNetworkConfig(DEFAULT_CHAIN_ID);

  // Wallets announced via EIP-6963 each have their own connector (id = wallet rdns).
  const announcedWallets = connectors.filter((c) => c.type === "injected" && c.id !== "injected");
  const genericInjected = connectors.find((c) => c.id === "injected");
  const walletConnectConnector = connectors.find((c) => c.id === "walletConnect");
  const hasLegacyProvider = typeof window !== "undefined" && Boolean((window as { ethereum?: unknown }).ethereum);

  useEffect(() => {
    if (isConnected) setShowWalletModal(false);
  }, [isConnected]);

  const openModal = () => {
    resetConnect();
    setShowWalletModal(true);
  };

  return (
    <>
      <div className="wallet-bar">
        {isConnected ? (
          <>
            {!isSupported ? (
              <button
                type="button"
                className="btn btn-danger"
                onClick={() => switchChain({ chainId: DEFAULT_CHAIN_ID })}
                disabled={isSwitching}
              >
                <AlertTriangle size={14} />
                {isSwitching ? "Switching…" : `Switch to ${defaultNetwork?.name ?? "supported network"}`}
              </button>
            ) : (
              <span className={`badge ${chainId === 31337 ? "badge-warning" : "badge-success"}`}>
                {chainId === 31337 ? "LOCAL " : "TESTNET "}
                {networkConfig?.name} ({chainId})
              </span>
            )}
            {activeConnector?.name && <span className="badge badge-neutral">{activeConnector.name}</span>}
            <span className="badge badge-neutral tabular">{shortAddr(address)}</span>
            <button type="button" className="btn btn-secondary" onClick={() => disconnect()}>
              <LogOut size={14} />
              Disconnect
            </button>
            {switchError && <span className="muted">Network switch failed: {switchError.message.split("\n")[0]}</span>}
          </>
        ) : (
          <button type="button" className="btn btn-primary" disabled={isPending} onClick={openModal}>
            <Wallet size={14} />
            {isPending ? "Connecting…" : "Connect Wallet"}
          </button>
        )}
      </div>

      {showWalletModal && !isConnected && (
        <div className="modal-overlay" onClick={() => setShowWalletModal(false)}>
          <div className="modal-content" onClick={(e) => e.stopPropagation()}>
            <div className="modal-header">
              <h3 className="modal-title">Select Wallet</h3>
              <button
                type="button"
                className="modal-close"
                onClick={() => setShowWalletModal(false)}
                aria-label="Close"
              >
                <X size={18} />
              </button>
            </div>

            <div className="wallet-list">
              {announcedWallets.map((c) => (
                <button
                  key={c.uid}
                  type="button"
                  className="wallet-item"
                  disabled={isPending}
                  onClick={() => connect({ connector: c })}
                >
                  {c.icon ? <img src={c.icon} alt="" className="wallet-icon" /> : <div className="wallet-icon" />}
                  <div className="wallet-info">
                    <div className="wallet-name">{c.name}</div>
                    <div className="wallet-rdns">{c.id}</div>
                  </div>
                  {isPending && variables?.connector === c && <span className="muted">Check wallet…</span>}
                </button>
              ))}

              {announcedWallets.length === 0 && genericInjected && hasLegacyProvider && (
                <button
                  type="button"
                  className="wallet-item"
                  disabled={isPending}
                  onClick={() => connect({ connector: genericInjected })}
                >
                  <div className="wallet-icon" />
                  <div className="wallet-info">
                    <div className="wallet-name">Browser wallet</div>
                    <div className="wallet-rdns">window.ethereum (no EIP-6963 name available)</div>
                  </div>
                </button>
              )}

              {announcedWallets.length === 0 && !hasLegacyProvider && (
                <div className="wallet-empty">
                  <Wallet size={32} />
                  <p>No browser wallet detected. Install an EVM wallet extension such as MetaMask or Rabby, then reload.</p>
                </div>
              )}

              {walletConnectConnector && (
                <>
                  <div className="wallet-divider" />
                  <button
                    type="button"
                    className="wallet-item"
                    disabled={isPending}
                    onClick={() => connect({ connector: walletConnectConnector })}
                  >
                    <div className="wallet-icon" />
                    <div className="wallet-info">
                      <div className="wallet-name">WalletConnect</div>
                      <div className="wallet-rdns">Scan a QR code with a mobile wallet</div>
                    </div>
                  </button>
                </>
              )}
            </div>

            {connectError && (
              <div className="modal-footer">
                <p className="modal-hint" style={{ color: "#b91c1c" }}>
                  {describeConnectError(connectError)}
                </p>
              </div>
            )}
          </div>
        </div>
      )}
    </>
  );
}
