import { Menu, X, ChevronDown, ExternalLink } from "lucide-react";
import { useState } from "react";
import { useAccount, useConnect, useDisconnect } from "wagmi";

interface NavBarProps {
  onNavigate: (page: "home" | "dashboard") => void;
  currentPage: "home" | "dashboard";
}

export function NavBar({ onNavigate, currentPage }: NavBarProps) {
  const [isMobileOpen, setIsMobileOpen] = useState(false);
  const [showDropdown, setShowDropdown] = useState(false);
  const { address, isConnected } = useAccount();
  const { connect, connectors } = useConnect();
  const { disconnect } = useDisconnect();

  const navItems = [
    { label: "Home", id: "home", href: "#" },
    { label: "Dashboard", id: "dashboard", href: "#" },
    { label: "Docs", href: "https://github.com/Hermit210/CuratorBond", external: true },
    { label: "GitHub", href: "https://github.com/Hermit210/CuratorBond", external: true },
  ];

  const formatAddress = (addr: string) => `${addr.slice(0, 6)}...${addr.slice(-4)}`;

  return (
    <>
      <nav className="navbar">
        <div className="navbar-container">
          {/* Logo */}
          <div className="navbar-brand" onClick={() => onNavigate("home")}>
            <span className="navbar-icon">🪝</span>
            <span className="navbar-title">CuratorBond</span>
          </div>

          {/* Desktop Navigation */}
          <div className="navbar-menu desktop">
            {navItems.map((item) =>
              item.external ? (
                <a key={item.label} href={item.href} target="_blank" rel="noopener noreferrer" className="nav-item">
                  {item.label}
                  <ExternalLink size={14} />
                </a>
              ) : (
                <button
                  key={item.id}
                  onClick={() => onNavigate(item.id as "home" | "dashboard")}
                  className={`nav-item ${currentPage === item.id ? "active" : ""}`}
                >
                  {item.label}
                </button>
              ),
            )}
          </div>

          {/* Right Section */}
          <div className="navbar-right">
            {/* Wallet */}
            <div className="wallet-section">
              {isConnected && address ? (
                <div className="wallet-dropdown">
                  <button className="wallet-button" onClick={() => setShowDropdown(!showDropdown)}>
                    <span className="wallet-dot"></span>
                    {formatAddress(address)}
                    <ChevronDown size={16} />
                  </button>
                  {showDropdown && (
                    <div className="dropdown-menu">
                      <div className="dropdown-item">
                        <span className="dropdown-label">Connected Wallet</span>
                        <span className="dropdown-value" style={{ fontFamily: "var(--font-mono)" }}>
                          {formatAddress(address)}
                        </span>
                      </div>
                      <div className="dropdown-divider"></div>
                      <button className="dropdown-item text-danger" onClick={() => disconnect()}>
                        Disconnect
                      </button>
                    </div>
                  )}
                </div>
              ) : (
                <button className="btn btn-primary btn-sm" onClick={() => connect({ connector: connectors[0] })}>
                  Connect Wallet
                </button>
              )}
            </div>

            {/* Mobile Menu Button */}
            <button className="mobile-toggle" onClick={() => setIsMobileOpen(!isMobileOpen)}>
              {isMobileOpen ? <X size={20} /> : <Menu size={20} />}
            </button>
          </div>
        </div>

        {/* Mobile Navigation */}
        {isMobileOpen && (
          <div className="navbar-mobile">
            {navItems.map((item) =>
              item.external ? (
                <a key={item.label} href={item.href} target="_blank" rel="noopener noreferrer" className="mobile-nav-item">
                  {item.label}
                </a>
              ) : (
                <button
                  key={item.id}
                  onClick={() => {
                    onNavigate(item.id as "home" | "dashboard");
                    setIsMobileOpen(false);
                  }}
                  className={`mobile-nav-item ${currentPage === item.id ? "active" : ""}`}
                >
                  {item.label}
                </button>
              ),
            )}
          </div>
        )}
      </nav>

      <style>{`
        .navbar {
          background: rgba(30, 41, 59, 0.8);
          backdrop-filter: blur(10px);
          border-bottom: 1px solid var(--border-warm);
          position: sticky;
          top: 0;
          z-index: 100;
          animation: slideInDown 0.5s ease-out;
          box-shadow: 0 4px 20px rgba(0, 0, 0, 0.3);
        }

        .navbar-container {
          max-width: 1300px;
          margin: 0 auto;
          padding: 0 32px;
          display: flex;
          align-items: center;
          justify-content: space-between;
          height: 70px;
          gap: 20px;
        }

        .navbar-brand {
          display: flex;
          align-items: center;
          gap: 10px;
          cursor: pointer;
          transition: all 0.3s ease;
          white-space: nowrap;
        }

        .navbar-brand:hover {
          transform: translateY(-2px);
        }

        .navbar-icon {
          font-size: 28px;
          animation: float 3s ease-in-out infinite;
        }

        .navbar-title {
          font-family: var(--font-serif);
          font-size: 20px;
          font-weight: 700;
          background: linear-gradient(135deg, #2dd4bf 0%, #14b8a6 100%);
          -webkit-background-clip: text;
          -webkit-text-fill-color: transparent;
          background-clip: text;
          letter-spacing: -0.01em;
        }

        .navbar-menu {
          display: flex;
          gap: 24px;
          align-items: center;
          flex: 1;
          margin-left: 40px;
        }

        .navbar-menu.desktop {
          display: flex;
        }

        .nav-item {
          background: none;
          border: none;
          color: var(--text-secondary);
          font-size: 14px;
          font-weight: 600;
          cursor: pointer;
          transition: all 0.3s ease;
          display: flex;
          align-items: center;
          gap: 6px;
          text-decoration: none;
          white-space: nowrap;
        }

        .nav-item:hover {
          color: var(--accent-primary);
          transform: translateY(-2px);
        }

        .nav-item.active {
          color: var(--accent-primary);
          position: relative;
        }

        .nav-item.active::after {
          content: '';
          position: absolute;
          bottom: -8px;
          left: 0;
          right: 0;
          height: 2px;
          background: var(--accent-primary);
          border-radius: 1px;
        }

        .navbar-right {
          display: flex;
          align-items: center;
          gap: 16px;
          margin-left: auto;
        }

        .wallet-section {
          display: flex;
          align-items: center;
        }

        .wallet-dropdown {
          position: relative;
        }

        .wallet-button {
          background: rgba(20, 184, 166, 0.1);
          border: 1px solid rgba(20, 184, 166, 0.3);
          padding: 8px 14px;
          border-radius: 8px;
          color: var(--text-primary);
          font-size: 13px;
          font-weight: 600;
          font-family: var(--font-mono);
          cursor: pointer;
          display: flex;
          align-items: center;
          gap: 8px;
          transition: all 0.3s ease;
        }

        .wallet-button:hover {
          background: rgba(20, 184, 166, 0.2);
          border-color: var(--accent-primary);
          transform: translateY(-2px);
          box-shadow: 0 4px 12px rgba(20, 184, 166, 0.2);
        }

        .wallet-dot {
          display: inline-block;
          width: 8px;
          height: 8px;
          background: #10b981;
          border-radius: 50%;
          animation: pulse 2s ease-in-out infinite;
        }

        .dropdown-menu {
          position: absolute;
          top: 100%;
          right: 0;
          margin-top: 8px;
          background: rgba(30, 41, 59, 0.95);
          border: 1px solid var(--border-warm);
          border-radius: 10px;
          overflow: hidden;
          box-shadow: 0 10px 30px rgba(0, 0, 0, 0.5);
          animation: slideInUp 0.3s ease-out;
          min-width: 240px;
        }

        .dropdown-item {
          padding: 12px 16px;
          display: flex;
          flex-direction: column;
          gap: 4px;
          cursor: pointer;
          background: none;
          border: none;
          color: var(--text-primary);
          font-size: 13px;
          transition: all 0.2s ease;
          width: 100%;
          text-align: left;
        }

        .dropdown-item:hover {
          background: rgba(20, 184, 166, 0.1);
          color: var(--accent-primary);
        }

        .dropdown-item.text-danger:hover {
          background: rgba(239, 68, 68, 0.1);
          color: #ef4444;
        }

        .dropdown-label {
          font-size: 11px;
          color: var(--text-muted);
          text-transform: uppercase;
          letter-spacing: 0.03em;
          font-weight: 600;
        }

        .dropdown-value {
          color: var(--accent-primary);
          font-weight: 600;
          word-break: break-all;
        }

        .dropdown-divider {
          height: 1px;
          background: rgba(100, 116, 139, 0.2);
        }

        .btn-sm {
          padding: 8px 16px;
          font-size: 13px;
        }

        .mobile-toggle {
          display: none;
          background: none;
          border: none;
          color: var(--text-primary);
          cursor: pointer;
          padding: 8px;
          transition: all 0.3s ease;
        }

        .mobile-toggle:hover {
          color: var(--accent-primary);
        }

        .navbar-mobile {
          display: none;
          background: rgba(30, 41, 59, 0.95);
          border-top: 1px solid var(--border-warm);
          flex-direction: column;
          gap: 0;
          animation: slideInDown 0.3s ease-out;
        }

        .mobile-nav-item {
          padding: 12px 32px;
          background: none;
          border: none;
          color: var(--text-secondary);
          font-size: 14px;
          font-weight: 600;
          cursor: pointer;
          transition: all 0.2s ease;
          text-align: left;
          text-decoration: none;
          border-bottom: 1px solid rgba(100, 116, 139, 0.1);
        }

        .mobile-nav-item:hover,
        .mobile-nav-item.active {
          background: rgba(20, 184, 166, 0.1);
          color: var(--accent-primary);
          border-left: 3px solid var(--accent-primary);
          padding-left: 29px;
        }

        @media (max-width: 768px) {
          .navbar-container {
            padding: 0 16px;
          }

          .navbar-menu.desktop {
            display: none;
          }

          .mobile-toggle {
            display: flex;
          }

          .navbar-mobile {
            display: flex;
          }

          .navbar-right {
            margin-left: 0;
            gap: 8px;
          }

          .navbar-menu {
            margin-left: 0;
          }
        }
      `}</style>
    </>
  );
}
