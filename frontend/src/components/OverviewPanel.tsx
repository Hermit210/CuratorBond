import { Activity, AlertTriangle, Lock, RefreshCw, ShieldCheck } from "lucide-react";
import { useAccount } from "wagmi";
import type { useProtocolState } from "../hooks/useProtocolState";
import {
  formatSignedUsdWad,
  formatTimestamp,
  formatToken,
  formatUsdWad,
  shortAddr,
} from "../utils/format";

interface OverviewPanelProps {
  state: ReturnType<typeof useProtocolState>;
}

export function OverviewPanel({ state }: OverviewPanelProps) {
  const { address: walletAddress } = useAccount();

  if (!state.hookAddr && !state.vaultAddr) {
    return (
      <div className="card">
        <div className="banner banner-neutral">
          <span>Configure Hook and Vault addresses above to inspect live on-chain protocol state.</span>
        </div>
      </div>
    );
  }

  return (
    <div style={{ display: "flex", flexDirection: "column", gap: 16 }}>
      {state.hasError && (
        <div className="banner banner-danger">
          <span>RPC read error while fetching contract state. Check the RPC endpoint for the active network and that contracts exist at the configured addresses.</span>
        </div>
      )}

      {state.vaultClosed && (
        <div className="banner banner-danger">
          <div style={{ display: "flex", alignItems: "center", gap: 8 }}>
            <Lock size={16} />
            <span>
              <strong>Vault Permanently Closed (Exit-Only Mode):</strong> An unsettled withdrawal occurred. New deposits,
              rebalances, and settlements are disabled; withdrawals and fee/slashed-bond claims remain available.
            </span>
          </div>
        </div>
      )}

      {state.curatorState?.frozen && (
        <div className="banner banner-warning">
          <div style={{ display: "flex", alignItems: "center", gap: 8 }}>
            <AlertTriangle size={16} />
            <span>
              <strong>Curator Frozen:</strong> Recorded bond ({formatToken(state.curatorState.bond, state.bondDecimals)}{" "}
              {state.bondSymbol}) is below required bond ({formatToken(state.requiredBond, state.bondDecimals)}{" "}
              {state.bondSymbol}). Liquidity additions and rebalances are blocked until topped up; LP withdrawals remain
              open.
            </span>
          </div>
        </div>
      )}

      <div className="card">
        <div className="card-header">
          <h2 className="card-title">
            <ShieldCheck size={17} />
            Protocol &amp; Curator State
          </h2>
          <div style={{ display: "flex", alignItems: "center", gap: 8 }}>
            {state.blockNumber !== undefined && (
              <span className="badge badge-neutral tabular">Block #{state.blockNumber.toString()}</span>
            )}
            <button type="button" className="btn btn-secondary" onClick={() => void state.refetchAll()}>
              <RefreshCw size={13} />
              Refresh
            </button>
          </div>
        </div>

        <div className="grid-4">
          <div className="metric-box">
            <div className="metric-label">Escrowed Bond</div>
            <div className="metric-value tabular">
              {state.curatorState
                ? `${formatToken(state.curatorState.bond, state.bondDecimals)} ${state.bondSymbol}`
                : "Data unavailable"}
            </div>
            <div className="metric-sub tabular">
              Required: {state.requiredBond !== undefined ? `${formatToken(state.requiredBond, state.bondDecimals)} ${state.bondSymbol}` : "—"}
            </div>
          </div>

          <div className="metric-box">
            <div className="metric-label">Curator Status</div>
            <div className="metric-value">
              {state.curatorState ? (
                <span className={`badge ${state.curatorState.frozen ? "badge-danger" : "badge-success"}`}>
                  {state.curatorState.frozen ? "Frozen" : "Active"}
                </span>
              ) : (
                "Data unavailable"
              )}
            </div>
            <div className="metric-sub tabular">
              Registered Vault: {state.isVaultRegistered === undefined ? "—" : state.isVaultRegistered ? "Yes" : "No"}
            </div>
          </div>

          <div className="metric-box">
            <div className="metric-label">Cumulative Alpha</div>
            <div
              className="metric-value tabular"
              style={{
                color:
                  state.curatorState && state.curatorState.cumAlpha < 0n
                    ? "var(--accent-danger)"
                    : "var(--accent-primary)",
              }}
            >
              {state.curatorState ? formatSignedUsdWad(state.curatorState.cumAlpha) : "Data unavailable"}
            </div>
            <div className="metric-sub tabular">
              HWM: {state.curatorState ? formatSignedUsdWad(state.curatorState.hwm) : "—"}
            </div>
          </div>

          <div className="metric-box">
            <div className="metric-label">Epoch Rebalances</div>
            <div className="metric-value tabular">
              {state.curatorState
                ? `${state.curatorState.rebalancesThisEpoch} / ${state.curatorState.mandate.maxRebalancesPerEpoch}`
                : "Data unavailable"}
            </div>
            <div className="metric-sub">
              Epoch Start: {formatTimestamp(state.curatorState?.epochStart)}
            </div>
          </div>
        </div>
      </div>

      <div className="grid-2">
        <div className="card">
          <div className="card-header">
            <h3 className="card-title">
              <Activity size={16} />
              Vault Position &amp; Valuation
            </h3>
            <span className={`badge ${state.vaultClosed ? "badge-danger" : "badge-neutral"}`}>
              {state.vaultClosed ? "Exit-Only" : "Open"}
            </span>
          </div>
          <table className="table">
            <tbody>
              <tr>
                <td className="muted">Immutable Curator</td>
                <td className="tabular">{shortAddr(state.vaultCurator)}</td>
              </tr>
              <tr>
                <td className="muted">Immutable Depositor</td>
                <td className="tabular">{shortAddr(state.vaultDepositor)}</td>
              </tr>
              <tr>
                <td className="muted">Position Liquidity</td>
                <td className="tabular">
                  {state.positionLiquidity !== undefined ? state.positionLiquidity.toString() : "Data unavailable"}
                </td>
              </tr>
              <tr>
                <td className="muted">Tick Range</td>
                <td className="tabular">
                  {state.positionLiquidity && state.positionLiquidity > 0n
                    ? `[${state.positionTickLower}, ${state.positionTickUpper}]`
                    : "No active position"}
                </td>
              </tr>
              <tr>
                <td className="muted">Curator Gross Valuation</td>
                <td className="tabular">
                  {state.currentValuation ? formatUsdWad(state.currentValuation.curatorGrossValueUsdWad) : "Data unavailable"}
                </td>
              </tr>
              <tr>
                <td className="muted">Passive Twin Valuation</td>
                <td className="tabular">
                  {state.currentValuation ? formatUsdWad(state.currentValuation.twinGrossValueUsdWad) : "Data unavailable"}
                </td>
              </tr>
            </tbody>
          </table>
        </div>

        <div className="card">
          <div className="card-header">
            <h3 className="card-title">Fees, Slashing &amp; Wallet Balances</h3>
          </div>
          <table className="table">
            <tbody>
              <tr>
                <td className="muted">Claimable Curator Fees ({state.token0Symbol})</td>
                <td className="tabular">{formatToken(state.claimableFees0, state.token0Decimals)}</td>
              </tr>
              <tr>
                <td className="muted">Claimable Curator Fees ({state.token1Symbol})</td>
                <td className="tabular">{formatToken(state.claimableFees1, state.token1Decimals)}</td>
              </tr>
              <tr>
                <td className="muted">Accrued Unfunded Fee Liability</td>
                <td className="tabular">
                  {state.accruedFeeLiability0 !== undefined && state.claimableFees0 !== undefined
                    ? `${formatToken(state.accruedFeeLiability0 - state.claimableFees0, state.token0Decimals)} ${state.token0Symbol} / ${formatToken((state.accruedFeeLiability1 ?? 0n) - (state.claimableFees1 ?? 0n), state.token1Decimals)} ${state.token1Symbol}`
                    : "Data unavailable"}
                </td>
              </tr>
              <tr>
                <td className="muted">Claimable Slashed Bond ({state.bondSymbol})</td>
                <td className="tabular">{formatToken(state.claimableSlashedBond, state.bondDecimals)}</td>
              </tr>
              <tr>
                <td className="muted">Wallet {state.bondSymbol} Balance</td>
                <td className="tabular">
                  {walletAddress ? formatToken(state.walletBondBalance, state.bondDecimals) : "Connect wallet"}
                </td>
              </tr>
              <tr>
                <td className="muted">Wallet {state.token0Symbol} / {state.token1Symbol}</td>
                <td className="tabular">
                  {walletAddress
                    ? `${formatToken(state.walletToken0Balance, state.token0Decimals)} / ${formatToken(state.walletToken1Balance, state.token1Decimals)}`
                    : "Connect wallet"}
                </td>
              </tr>
            </tbody>
          </table>
        </div>
      </div>
    </div>
  );
}

