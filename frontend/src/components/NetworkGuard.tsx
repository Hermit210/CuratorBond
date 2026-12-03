import { AlertTriangle } from "lucide-react";
import { useAccount, useChainId } from "wagmi";

interface NetworkGuardProps {
  children: React.ReactNode;
}

/**
 * Network Guard: Displays warning if wallet is connected to unsupported chain.
 * Prevents protocol interactions on unsupported networks.
 */
export function NetworkGuard({ children }: NetworkGuardProps) {
  const { isConnected } = useAccount();
  const chainId = useChainId();

  const isSupported = chainId === 31337 || chainId === 11155111;

  if (isConnected && !isSupported) {
    return (
      <div className="network-guard-error">
        <div className="network-guard-content">
          <AlertTriangle size={32} className="warning-icon" />
          <h2>Unsupported Network</h2>
          <p>CuratorBond is only available on:</p>
          <ul className="supported-chains">
            <li>• Anvil (Local Testnet)</li>
            <li>• Ethereum Sepolia</li>
          </ul>
          <p className="current-chain">
            You are currently connected to chain ID: <strong>{chainId}</strong>
          </p>
          <p className="instruction">Please switch your wallet to a supported network.</p>
        </div>
        <style>{`
          .network-guard-error {
            display: flex;
            align-items: center;
            justify-content: center;
            min-height: 100vh;
            background: linear-gradient(135deg, rgba(15, 23, 42, 0.95) 0%, rgba(30, 41, 59, 0.95) 100%);
            padding: 20px;
          }

          .network-guard-content {
            background: rgba(30, 41, 59, 0.9);
            border: 2px solid rgba(239, 68, 68, 0.5);
            border-radius: 12px;
            padding: 40px;
            max-width: 500px;
            text-align: center;
            box-shadow: 0 20px 60px rgba(0, 0, 0, 0.5);
          }

          .warning-icon {
            color: #ef4444;
            margin-bottom: 20px;
          }

          .network-guard-content h2 {
            color: #ef4444;
            font-size: 24px;
            margin-bottom: 15px;
            font-weight: 700;
          }

          .network-guard-content p {
            color: #cbd5e1;
            margin-bottom: 15px;
            line-height: 1.6;
          }

          .supported-chains {
            list-style: none;
            padding: 15px 0;
            color: #94a3b8;
            font-size: 14px;
          }

          .current-chain {
            background: rgba(0, 0, 0, 0.3);
            padding: 12px;
            border-radius: 8px;
            border-left: 3px solid #ef4444;
            margin: 20px 0;
          }

          .instruction {
            color: #60a5fa;
            font-weight: 500;
          }
        `}</style>
      </div>
    );
  }

  return <>{children}</>;
}
