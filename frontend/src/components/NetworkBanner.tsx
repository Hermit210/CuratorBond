import { AlertTriangle, FlaskConical } from "lucide-react";
import type { ProtocolAddresses } from "../config/contracts";

interface NetworkBannerProps {
  chainId: number | undefined;
  addresses: ProtocolAddresses;
  isConnected: boolean;
}

/** Always-visible statement of which chain is active and what the deployment is. */
export function NetworkBanner({ chainId, addresses, isConnected }: NetworkBannerProps) {
  const configured = Boolean(addresses.hookAddress && addresses.vaultAddress);

  if (chainId === 11155111) {
    return (
      <div className="banner banner-warning" role="status">
        <FlaskConical size={16} />
        <span>
          <strong>Ethereum Sepolia TESTNET (11155111).</strong> Test tokens only, no real value. The vault is{" "}
          <strong>single-curator / single-depositor</strong>: only the vault&apos;s curator and depositor addresses can
          deposit, rebalance, withdraw or claim. Any wallet can read state and call <code>settleEpoch()</code> when an
          epoch has expired.
          {!configured && (
            <>
              {" "}
              <strong>No CuratorBond deployment is configured for Sepolia yet</strong>, so no protocol data is shown.
            </>
          )}
        </span>
      </div>
    );
  }

  if (chainId === 31337) {
    return (
      <div className="banner banner-warning" role="status">
        <FlaskConical size={16} />
        <span>
          <strong>LOCAL ANVIL (31337), not Sepolia.</strong> Development chain with mock tokens and mock price feeds.
          Requires a local Anvil node at the configured RPC. Single-curator / single-depositor vault.
        </span>
      </div>
    );
  }

  return (
    <div className="banner banner-danger" role="alert">
      <AlertTriangle size={16} />
      <span>
        {isConnected ? `Unsupported network (chain ${chainId ?? "unknown"}).` : "No network selected."} Protocol actions
        are disabled.
      </span>
    </div>
  );
}
