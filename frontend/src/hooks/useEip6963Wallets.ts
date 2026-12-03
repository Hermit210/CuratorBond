import { useEffect, useState } from "react";

/**
 * EIP-6963 Wallet Provider interface.
 * See: https://eips.ethereum.org/EIPS/eip-6963
 */
interface EIP6963ProviderDetail {
  info: {
    uuid: string;
    name: string;
    icon: string;
    rdns: string;
  };
  provider: any; // EIP-1193 provider
}

interface EIP6963AnnounceProviderEvent extends Event {
  detail: EIP6963ProviderDetail;
}

/**
 * Hook to discover installed wallets via EIP-6963 and legacy window.ethereum.
 * Returns a list of available wallet providers sorted by discovery order.
 */
export function useEip6963Wallets() {
  const [wallets, setWallets] = useState<EIP6963ProviderDetail[]>([]);
  const [isLoading, setIsLoading] = useState(true);

  useEffect(() => {
    const discoveredWallets = new Map<string, EIP6963ProviderDetail>();

    // Handler for EIP-6963 announce event
    const handleAnnounceProvider = (event: Event) => {
      const typedEvent = event as EIP6963AnnounceProviderEvent;
      const { info, provider } = typedEvent.detail;
      if (info && provider) {
        discoveredWallets.set(info.uuid, { info, provider });
      }
    };

    // Start discovery by requesting providers
    window.addEventListener("eip6963:announceProvider", handleAnnounceProvider);
    window.dispatchEvent(new Event("eip6963:requestProvider"));

    // Also check for legacy window.ethereum (injected provider without EIP-6963)
    // This handles wallets that only implement window.ethereum
    const checkLegacyProvider = () => {
      if (window.ethereum && !discoveredWallets.has("window.ethereum")) {
        // Try to get wallet name from window.ethereum.isMetaMask, etc.
        let walletName = "Browser Wallet";
        let icon = "data:image/svg+xml,<svg xmlns='http://www.w3.org/2000/svg' viewBox='0 0 100 100'><circle cx='50' cy='50' r='40' fill='%23627EEA'/></svg>";

        if (window.ethereum.isMetaMask) {
          walletName = "MetaMask";
          icon = "data:image/svg+xml,<svg xmlns='http://www.w3.org/2000/svg' viewBox='0 0 100 100'><rect fill='%23F6851B' width='100' height='100'/><text x='50' y='60' font-size='40' fill='white' text-anchor='middle' font-weight='bold'>M</text></svg>";
        } else if (window.ethereum.isPhantom) {
          walletName = "Phantom";
          icon = "data:image/svg+xml,<svg xmlns='http://www.w3.org/2000/svg' viewBox='0 0 100 100'><circle cx='50' cy='50' r='40' fill='%23AB9FF2'/></svg>";
        } else if (window.ethereum.isCoinbaseWallet) {
          walletName = "Coinbase Wallet";
          icon = "data:image/svg+xml,<svg xmlns='http://www.w3.org/2000/svg' viewBox='0 0 100 100'><rect fill='%231652F0' width='100' height='100'/><text x='50' y='60' font-size='50' fill='white' text-anchor='middle' font-weight='bold'>C</text></svg>";
        } else if (window.ethereum.isOkxWallet) {
          walletName = "OKX Wallet";
          icon = "data:image/svg+xml,<svg xmlns='http://www.w3.org/2000/svg' viewBox='0 0 100 100'><rect fill='%23000' width='100' height='100'/><text x='50' y='60' font-size='40' fill='white' text-anchor='middle' font-weight='bold'>OKX</text></svg>";
        }

        discoveredWallets.set("window.ethereum", {
          info: {
            uuid: "window.ethereum",
            name: walletName,
            icon,
            rdns: "ethereum",
          },
          provider: window.ethereum,
        });
      }
    };

    // Give EIP-6963 event listeners time to respond
    const timeoutId = setTimeout(() => {
      checkLegacyProvider();
      setWallets(Array.from(discoveredWallets.values()));
      setIsLoading(false);
    }, 500);

    return () => {
      clearTimeout(timeoutId);
      window.removeEventListener("eip6963:announceProvider", handleAnnounceProvider);
    };
  }, []);

  return { wallets, isLoading };
}
