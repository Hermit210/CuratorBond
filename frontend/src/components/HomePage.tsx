import { ArrowRight, TrendingUp, Shield, Zap, Lock, Gauge } from "lucide-react";
import { useEffect, useState } from "react";

export function HomePage() {
  const [isVisible, setIsVisible] = useState(false);

  useEffect(() => {
    setIsVisible(true);
  }, []);

  const features = [
    {
      icon: <Shield size={28} />,
      title: "Bond-Backed Accountability",
      description: "Curators post escrowed bonds as collateral for their actions, ensuring skin in the game.",
      color: "text-teal-400",
    },
    {
      icon: <TrendingUp size={28} />,
      title: "Performance-Based Fees",
      description: "Only pay fees when curators beat the passive twin benchmark, with 10% performance fee.",
      color: "text-emerald-400",
    },
    {
      icon: <Zap size={28} />,
      title: "Automatic Slashing",
      description: "On negative alpha, curator bonds are automatically slashed proportional to underperformance.",
      color: "text-amber-400",
    },
    {
      icon: <Gauge size={28} />,
      title: "Mandate Enforcement",
      description: "On-chain hook enforces position range, rebalance frequency, and other curator rules.",
      color: "text-blue-400",
    },
    {
      icon: <Lock size={28} />,
      title: "Frozen Curator Protection",
      description: "Insufficient bond freezes curator, preventing new positions while LPs can withdraw.",
      color: "text-red-400",
    },
    {
      icon: <Gauge size={28} />,
      title: "Multi-Epoch Settlement",
      description: "Permissionless epoch settlements compare curator performance against fixed passive twin.",
      color: "text-purple-400",
    },
  ];

  const stats = [
    { value: "100%", label: "On-Chain Enforcement" },
    { value: "10%", label: "Performance Fee" },
    { value: "Real-Time", label: "Bond Escrow" },
    { value: "Unlimited", label: "Epochs" },
  ];

  return (
    <div className="home-page" style={{ opacity: isVisible ? 1 : 0, transition: "opacity 0.6s ease-out" }}>
      {/* Hero Section */}
      <section className="hero-section">
        <div className="hero-content">
          <div className="hero-badge" style={{ animationDelay: "0.1s" }}>
            <span className="badge-dot"></span>
            Uniswap v4 Hook • DeFi • Curated Liquidity
          </div>

          <h1 className="hero-title">
            Align Curator Incentives with <span className="text-gradient">Performance</span>
          </h1>

          <p className="hero-subtitle">
            CuratorBond is a Uniswap v4 hook that enforces accountability for curators through bond-backed collateral,
            performance fees, and automatic slashing. LPs get curated liquidity with real incentive alignment.
          </p>

          <div className="hero-cta">
            <button className="btn btn-primary btn-large">
              Launch Dashboard
              <ArrowRight size={18} />
            </button>
            <button className="btn btn-secondary btn-large">
              Learn More
            </button>
          </div>

          <div className="stats-row">
            {stats.map((stat, i) => (
              <div key={i} className="stat-item" style={{ animationDelay: `${0.2 + i * 0.1}s` }}>
                <div className="stat-value">{stat.value}</div>
                <div className="stat-label">{stat.label}</div>
              </div>
            ))}
          </div>
        </div>

        <div className="hero-visual">
          <div className="hero-glow"></div>
          <div className="hero-chart">
            <div className="chart-bar" style={{ height: "60%" }}></div>
            <div className="chart-bar" style={{ height: "80%" }}></div>
            <div className="chart-bar" style={{ height: "50%" }}></div>
            <div className="chart-bar" style={{ height: "90%" }}></div>
            <div className="chart-bar" style={{ height: "70%" }}></div>
          </div>
        </div>
      </section>

      {/* Features Section */}
      <section className="features-section">
        <div className="section-header">
          <h2>How It Works</h2>
          <p>CuratorBond combines on-chain hook enforcement with real financial incentives</p>
        </div>

        <div className="features-grid">
          {features.map((feature, i) => (
            <div key={i} className="feature-card" style={{ animationDelay: `${0.1 + i * 0.08}s` }}>
              <div className={`feature-icon ${feature.color}`}>{feature.icon}</div>
              <h3>{feature.title}</h3>
              <p>{feature.description}</p>
              <div className="feature-badge">Feature</div>
            </div>
          ))}
        </div>
      </section>

      {/* How It Works Flow */}
      <section className="flow-section">
        <div className="section-header">
          <h2>Curator Lifecycle</h2>
          <p>From registration to settlement in one epoch</p>
        </div>

        <div className="flow-timeline">
          {[
            { step: "1", title: "Register", desc: "Post bond & mandate" },
            { step: "2", title: "Deposit", desc: "LP funds + twin" },
            { step: "3", title: "Manage", desc: "Rebalance position" },
            { step: "4", title: "Settle", desc: "Calculate alpha" },
            { step: "5", title: "Collect", desc: "Fees or slash" },
          ].map((item, i) => (
            <div key={i} className="flow-item">
              <div className="flow-number">{item.step}</div>
              <div className="flow-content">
                <h4>{item.title}</h4>
                <p>{item.desc}</p>
              </div>
              {i < 4 && <div className="flow-arrow">→</div>}
            </div>
          ))}
        </div>
      </section>

      {/* CTA Section */}
      <section className="cta-section">
        <div className="cta-content">
          <h2>Ready to Deploy Your First Curator?</h2>
          <p>Connect your wallet and start managing curated liquidity on Uniswap v4</p>
          <button className="btn btn-primary btn-large" style={{ marginTop: "24px" }}>
            Connect & Get Started
            <ArrowRight size={18} />
          </button>
        </div>
      </section>

      <style>{`
        .home-page {
          display: flex;
          flex-direction: column;
          gap: 60px;
          animation: fadeIn 0.3s ease-out;
        }

        /* Hero Section */
        .hero-section {
          display: grid;
          grid-template-columns: 1fr 1fr;
          gap: 60px;
          align-items: center;
          margin-bottom: 20px;
        }

        .hero-badge {
          display: inline-flex;
          align-items: center;
          gap: 10px;
          padding: 10px 16px;
          background: rgba(20, 184, 166, 0.08);
          border: 1px solid rgba(20, 184, 166, 0.3);
          border-radius: 20px;
          font-size: 12px;
          font-weight: 700;
          color: var(--accent-primary);
          text-transform: uppercase;
          letter-spacing: 0.05em;
          width: fit-content;
          animation: slideInDown 0.3s ease-out;
        }

        .badge-dot {
          width: 8px;
          height: 8px;
          background: var(--accent-primary);
          border-radius: 50%;
        }

        .hero-title {
          font-family: var(--font-serif);
          font-size: 56px;
          font-weight: 700;
          line-height: 1.2;
          margin: 24px 0 20px;
          color: var(--text-primary);
          animation: slideInUp 0.4s ease-out;
        }

        .text-gradient {
          color: var(--accent-primary);
          font-weight: 700;
        }

        .hero-subtitle {
          font-size: 16px;
          line-height: 1.8;
          color: var(--text-secondary);
          margin-bottom: 32px;
          animation: slideInUp 0.4s ease-out;
        }

        .hero-cta {
          display: flex;
          gap: 16px;
          margin-bottom: 48px;
          animation: slideInUp 0.4s ease-out;
        }

        .btn-large {
          padding: 14px 28px;
          font-size: 15px;
          border-radius: 10px;
        }

        .stats-row {
          display: grid;
          grid-template-columns: repeat(4, 1fr);
          gap: 16px;
        }

        .stat-item {
          padding: 16px;
          background: var(--bg-surface);
          border: 1px solid var(--border-warm);
          border-radius: 12px;
          animation: slideInUp 0.4s ease-out;
        }

        .stat-value {
          font-size: 24px;
          font-weight: 700;
          color: var(--accent-primary);
          margin-bottom: 6px;
        }

        .stat-label {
          font-size: 12px;
          color: var(--text-secondary);
          text-transform: uppercase;
          letter-spacing: 0.03em;
          font-weight: 700;
        }

        .hero-visual {
          position: relative;
          height: 400px;
          display: flex;
          align-items: flex-end;
          justify-content: center;
          gap: 12px;
          animation: slideInUp 0.4s ease-out;
        }

        .hero-glow {
          position: absolute;
          width: 300px;
          height: 300px;
          background: transparent;
          border-radius: 50%;
          top: 50%;
          left: 50%;
          transform: translate(-50%, -50%);
          filter: none;
        }

        .hero-chart {
          display: flex;
          align-items: flex-end;
          gap: 10px;
          height: 100%;
          position: relative;
          z-index: 1;
        }

        .chart-bar {
          width: 24px;
          background: var(--accent-primary);
          border-radius: 6px 6px 0 0;
          transition: all 0.3s ease;
          cursor: pointer;
          animation: slideInUp 0.4s ease-out backwards;
        }

        .chart-bar:nth-child(1) { animation-delay: 0.1s; }
        .chart-bar:nth-child(2) { animation-delay: 0.15s; }
        .chart-bar:nth-child(3) { animation-delay: 0.2s; }
        .chart-bar:nth-child(4) { animation-delay: 0.25s; }
        .chart-bar:nth-child(5) { animation-delay: 0.3s; }

        .chart-bar:hover {
          transform: scaleY(1.1);
        }

        /* Features Section */
        .features-section {
          padding: 60px 0;
          border-top: 1px solid var(--border-warm);
          border-bottom: 1px solid var(--border-warm);
        }

        .section-header {
          text-align: center;
          margin-bottom: 48px;
        }

        .section-header h2 {
          font-family: var(--font-serif);
          font-size: 44px;
          font-weight: 700;
          margin: 0 0 12px;
          color: var(--text-primary);
        }

        .section-header p {
          font-size: 16px;
          color: var(--text-secondary);
          margin: 0;
          font-weight: 600;
        }

        .features-grid {
          display: grid;
          grid-template-columns: repeat(3, 1fr);
          gap: 24px;
        }

        .feature-card {
          padding: 28px;
          background: var(--bg-surface);
          border: 1px solid var(--border-warm);
          border-radius: var(--radius-lg);
          transition: all 0.3s ease;
          animation: slideInUp 0.4s ease-out;
          position: relative;
          overflow: hidden;
        }

        .feature-card::before {
          content: '';
          position: absolute;
          top: -50%;
          right: -50%;
          width: 200px;
          height: 200px;
          background: transparent;
          border-radius: 50%;
          transition: all 0.3s ease;
        }

        .feature-card:hover {
          border-color: var(--accent-primary);
          background: var(--bg-hover);
          transform: translateY(-4px);
          box-shadow: var(--shadow-hover);
        }

        .feature-card:hover::before {
          right: 0;
          top: 0;
        }

        .feature-icon {
          font-size: 32px;
          margin-bottom: 16px;
          display: flex;
          width: 56px;
          height: 56px;
          background: rgba(20, 184, 166, 0.08);
          border-radius: 12px;
          align-items: center;
          justify-content: center;
          position: relative;
          z-index: 1;
          color: var(--accent-primary);
        }

        .feature-card h3 {
          font-size: 18px;
          font-weight: 700;
          margin: 0 0 12px;
          color: var(--text-primary);
          position: relative;
          z-index: 1;
        }

        .feature-card p {
          font-size: 14px;
          color: var(--text-secondary);
          line-height: 1.6;
          margin: 0 0 16px;
          position: relative;
          z-index: 1;
          font-weight: 600;
        }

        .feature-badge {
          display: inline-block;
          padding: 6px 12px;
          background: rgba(20, 184, 166, 0.08);
          border: 1px solid rgba(20, 184, 166, 0.3);
          border-radius: 20px;
          font-size: 11px;
          font-weight: 700;
          color: var(--accent-primary);
          text-transform: uppercase;
          letter-spacing: 0.03em;
          position: relative;
          z-index: 1;
        }

        /* Flow Timeline */
        .flow-section {
          padding: 60px 0;
        }

        .flow-timeline {
          display: flex;
          align-items: center;
          gap: 20px;
          margin-top: 48px;
          flex-wrap: wrap;
          justify-content: space-between;
        }

        .flow-item {
          display: flex;
          align-items: center;
          gap: 16px;
          flex: 1;
          min-width: 200px;
          animation: slideInUp 0.4s ease-out;
        }

        .flow-number {
          display: flex;
          align-items: center;
          justify-content: center;
          width: 48px;
          height: 48px;
          background: var(--accent-primary);
          border-radius: 50%;
          font-size: 20px;
          font-weight: 700;
          color: white;
          flex-shrink: 0;
          box-shadow: var(--shadow-card);
        }

        .flow-content h4 {
          font-size: 16px;
          font-weight: 700;
          margin: 0 0 4px;
          color: var(--text-primary);
        }

        .flow-content p {
          font-size: 13px;
          color: var(--text-secondary);
          margin: 0;
          font-weight: 600;
        }

        .flow-arrow {
          font-size: 24px;
          color: var(--accent-primary);
          font-weight: 700;
        }

        /* CTA Section */
        .cta-section {
          padding: 48px;
          background: rgba(20, 184, 166, 0.05);
          border: 1px solid rgba(20, 184, 166, 0.2);
          border-radius: var(--radius-lg);
          text-align: center;
          animation: slideInUp 0.4s ease-out;
        }

        .cta-content h2 {
          font-family: var(--font-serif);
          font-size: 36px;
          font-weight: 700;
          margin: 0 0 12px;
          color: var(--text-primary);
        }

        .cta-content p {
          font-size: 16px;
          color: var(--text-secondary);
          margin: 0;
          max-width: 500px;
          margin: 0 auto;
          font-weight: 600;
        }

        @media (max-width: 1024px) {
          .hero-section {
            grid-template-columns: 1fr;
          }

          .hero-title {
            font-size: 44px;
          }

          .features-grid {
            grid-template-columns: repeat(2, 1fr);
          }

          .stats-row {
            grid-template-columns: repeat(2, 1fr);
          }
        }

        @media (max-width: 768px) {
          .home-page {
            gap: 40px;
          }

          .hero-title {
            font-size: 32px;
          }

          .hero-cta {
            flex-direction: column;
          }

          .features-grid {
            grid-template-columns: 1fr;
          }

          .flow-timeline {
            flex-direction: column;
          }

          .flow-arrow {
            transform: rotate(90deg);
          }

          .stats-row {
            grid-template-columns: repeat(2, 1fr);
            gap: 12px;
          }

          .stat-item {
            padding: 12px;
          }

          .stat-value {
            font-size: 20px;
          }

          .stat-label {
            font-size: 11px;
          }
        }
      `}</style>
    </div>
  );
}
