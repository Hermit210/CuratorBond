import { AlertTriangle, ChevronDown, LogOut, Wallet, X } from "lucide-react";
import { useEffect, useState } from "react";
import { useAccount, useConnect, useDisconnect, useSwitchChain } from "wagmi";
import { SUPPORTED_CHAINS } from "../config/wagmi";
import { useEip6963Wallets } from "../hooks/useEip6963Wallets";
import { getNetworkConfig } from "../config/networks";
import { shortAddr } from "../utils/format";
import "./WalletBar.css";

export function WalletBar() {
  const { address, isConnected, chainId } = useAccount();
  const { connect, connectors, isPending } = useConnect();
  const { disconnect } = useDisconnect();
  const { switchChain, isPending: isSwitching } = useSwitchChain();
  const { wallets: eip6963Wallets, isLoading: isDiscovering } = useEip6963Wallets();
  const [showWalletModal, setShowWalletModal] = useState(false);

  const isSupported = chainId === 31337 || chainId === 11155111;
  const networkConfig = getNetworkConfig(chainId);

  // Map EIP-6963 discovered wallets to available connectors
  const injectedConnector = connectors.find((c) => c.id === "injected");
  const walletConnectConnector = connectors.find((c) => c.id === "walletConnect");

  const handleWalletSelect = (walletUuid: string) => {
    // If it's a WalletConnect wallet, use walletConnect connector
    if (walletUuid === "walletConnect" && walletConnectConnector) {
      connect({ connector: walletConnectConnector });
    } else {
      // Otherwise use injected connector
      if (injectedConnector) {
        connect({ connector: injectedConnector });
      }
    }
    setShowWalletModal(false);
  };

  // Close modal when connection succeeds
  useEffect(() => {
    if (isConnected) {
      setShowWalletModal(false);
    }
  }, [isConnected]);

  return (
    <>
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
            disabled={isPending || isDiscovering}
            onClick={() => setShowWalletModal(true)}
          >
            <Wallet size={14} />
            {isPending ? "Connecting…" : isDiscovering ? "Discovering wallets…" : "Connect Wallet"}
          </button>
        )}
      </div>

      {/* Wallet Selection Modal */}
      {showWalletModal && (
        <div className="modal-overlay" onClick={() => setShowWalletModal(false)}>
          <div className="modal-content" onClick={(e) => e.stopPropagation()}>
            <div className="modal-header">
              <h3 className="modal-title">Select Wallet</h3>
              <button
                type="button"
                className="modal-close"
                onClick={() => setShowWalletModal(false)}
                aria-label="Close modal"
              >
                <X size={18} />
              </button>
            </div>

            <div className="wallet-list">
              {/* Show discovered EIP-6963 wallets */}
              {eip6963Wallets.length > 0 ? (
                eip6963Wallets.map((wallet) => (
                  <button
                    key={wallet.info.uuid}
                    type="button"
                    className="wallet-item"
                    onClick={() => handleWalletSelect(wallet.info.uuid)}
                    disabled={isPending}
                  >
                    <img
                      src={wallet.info.icon}
                      alt={wallet.info.name}
                      className="wallet-icon"
                      onError={(e) => {
                        // Fallback icon if image fails to load
                        e.currentTarget.style.display = "none";
                      }}
                    />
                    <div className="wallet-info">
                      <div className="wallet-name">{wallet.info.name}</div>
                      <div className="wallet-rdns">{wallet.info.rdns}</div>
                    </div>
                    <ChevronDown size={16} className="wallet-arrow" />
                  </button>
                ))
              ) : !isDiscovering ? (
                <div className="wallet-empty">
                  <Wallet size={32} />
                  <p>No wallets detected. Install MetaMask or another Web3 wallet.</p>
                </div>
              ) : (
                <div className="wallet-loading">
                  <div className="spinner" />
                  <p>Discovering wallets…</p>
                </div>
              )}

              {/* Show WalletConnect option if configured */}
              {walletConnectConnector && (
                <>
                  <div className="wallet-divider" />
                  <button
                    type="button"
                    className="wallet-item"
                    onClick={() => handleWalletSelect("walletConnect")}
                    disabled={isPending}
                  >
                    <div
                      className="wallet-icon"
                      style={{
                        background: "#3b99fc",
                        display: "flex",
                        alignItems: "center",
                        justifyContent: "center",
                        color: "white",
                        fontWeight: "bold",
                        fontSize: "12px",
                      }}
                    >
                      WC
                    </div>
                    <div className="wallet-info">
                      <div className="wallet-name">WalletConnect</div>
                      <div className="wallet-rdns">Mobile & Desktop Wallets</div>
                    </div>
                    <ChevronDown size={16} className="wallet-arrow" />
                  </button>
                </>
              )}
            </div>

            <div className="modal-footer">
              <p className="modal-hint">
                Don't see your wallet? Make sure it's installed and enabled in your browser.
              </p>
            </div>
          </div>
        </div>
      )}
    </>
  );
}
