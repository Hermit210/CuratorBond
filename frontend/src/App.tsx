import { LayoutDashboard, Shield, Vault } from "lucide-react";
import { useState } from "react";
import { HomePage } from "./components/HomePage";
import { NavBar } from "./components/NavBar";
import { NetworkGuard } from "./components/NetworkGuard";
import { ContractConfigPanel } from "./components/ContractConfigPanel";
import { CuratorPanel } from "./components/CuratorPanel";
import { OverviewPanel } from "./components/OverviewPanel";
import { TxStatusBanner } from "./components/TxStatusBanner";
import { VaultEpochPanel } from "./components/VaultEpochPanel";
import { saveAddresses, type ProtocolAddresses } from "./config/contracts";
import { useContractTx } from "./hooks/useContractTx";
import { useProtocolState } from "./hooks/useProtocolState";
import { useNetworkAddresses } from "./hooks/useNetworkAddresses";

type TabId = "overview" | "curator" | "vault";
type Page = "home" | "dashboard";

function AppContent() {
  const [page, setPage] = useState<Page>("home");
  const [tab, setTab] = useState<TabId>("overview");
  
  // Get addresses from currently connected chain at runtime
  const networkAddresses = useNetworkAddresses();
  // Allow manual override via local storage
  const [addresses, setAddresses] = useState<ProtocolAddresses>(() => {
    const stored = localStorage.getItem("curatorbond.addresses.v1");
    if (stored) {
      try {
        return JSON.parse(stored) as ProtocolAddresses;
      } catch {
        return networkAddresses;
      }
    }
    return networkAddresses;
  });

  const state = useProtocolState(addresses);
  const txRunner = useContractTx(state.refetchAll);

  const handleSaveAddresses = (next: ProtocolAddresses) => {
    setAddresses(next);
    saveAddresses(next);
  };

  const handleNavigate = (newPage: Page) => {
    setPage(newPage);
    if (newPage === "home") {
      window.scrollTo({ top: 0, behavior: "smooth" });
    }
  };

  return (
    <div className="app-shell">
      <NavBar onNavigate={handleNavigate} currentPage={page} />

      {page === "home" ? (
        <main className="main-content">
          <HomePage />
        </main>
      ) : (
        <>
          <header className="topbar-secondary">
            <div className="brand">
              <h1 className="brand-title">CuratorBond Dashboard</h1>
              <span className="brand-sub">Manage Your Curator & Vault</span>
            </div>
          </header>

          <main className="main-content">
            <ContractConfigPanel addresses={addresses} onSave={handleSaveAddresses} />

            <TxStatusBanner tx={txRunner.tx} onDismiss={txRunner.resetTx} />

            <nav className="nav-tabs" aria-label="Protocol Sections">
              <button
                type="button"
                className={`nav-tab ${tab === "overview" ? "active" : ""}`}
                onClick={() => setTab("overview")}
              >
                <LayoutDashboard size={15} />
                Overview &amp; Accounting
              </button>
              <button
                type="button"
                className={`nav-tab ${tab === "curator" ? "active" : ""}`}
                onClick={() => setTab("curator")}
              >
                <Shield size={15} />
                Curator &amp; Bond
              </button>
              <button
                type="button"
                className={`nav-tab ${tab === "vault" ? "active" : ""}`}
                onClick={() => setTab("vault")}
              >
                <Vault size={15} />
                LP Vault, Epoch &amp; Slashing
              </button>
            </nav>

            {tab === "overview" && <OverviewPanel state={state} />}
            {tab === "curator" && <CuratorPanel addresses={addresses} state={state} txRunner={txRunner} />}
            {tab === "vault" && <VaultEpochPanel state={state} txRunner={txRunner} />}
          </main>
        </>
      )}

      <style>{`
        .topbar-secondary {
          background: rgba(30, 41, 59, 0.8);
          backdrop-filter: blur(10px);
          border-bottom: 1px solid var(--border-warm);
          padding: 16px 32px;
          display: flex;
          align-items: center;
          gap: 20px;
          animation: slideInDown 0.5s ease-out 0.1s backwards;
          box-shadow: 0 4px 20px rgba(0, 0, 0, 0.3);
        }

        .topbar-secondary .brand {
          display: flex;
          align-items: baseline;
          gap: 12px;
        }

        .topbar-secondary .brand-title {
          font-family: var(--font-serif);
          font-size: 24px;
          font-weight: 700;
          color: var(--text-primary);
          margin: 0;
          letter-spacing: -0.01em;
        }

        .topbar-secondary .brand-sub {
          font-size: 11px;
          color: var(--text-muted);
          text-transform: uppercase;
          letter-spacing: 0.08em;
          font-weight: 600;
        }
      `}</style>
    </div>
  );
}

export function App() {
  return (
    <NetworkGuard>
      <AppContent />
    </NetworkGuard>
  );
}

export default App;
