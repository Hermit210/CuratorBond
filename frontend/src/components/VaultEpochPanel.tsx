import { AlertTriangle, CheckSquare, Coins } from "lucide-react";
import { useState } from "react";
import { useAccount } from "wagmi";
import { curatorVaultAbi } from "../abis/CuratorVault";
import { erc20Abi } from "../abis/ERC20";
import type { useContractTx } from "../hooks/useContractTx";
import type { useProtocolState } from "../hooks/useProtocolState";
import {
  formatSignedUsdWad,
  formatTimestamp,
  formatToken,
  formatUsdWad,
  safeParseUnits,
} from "../utils/format";

interface VaultEpochPanelProps {
  state: ReturnType<typeof useProtocolState>;
  txRunner: ReturnType<typeof useContractTx>;
}

export function VaultEpochPanel({ state, txRunner }: VaultEpochPanelProps) {
  const { address: walletAddress } = useAccount();
  const isDepositorWallet =
    Boolean(walletAddress && state.vaultDepositor) &&
    walletAddress!.toLowerCase() === state.vaultDepositor!.toLowerCase();

  const [approve0Str, setApprove0Str] = useState("100");
  const [approve1Str, setApprove1Str] = useState("100");

  const busy =
    txRunner.tx.phase === "simulating" ||
    txRunner.tx.phase === "awaiting_signature" ||
    txRunner.tx.phase === "pending";

  const hasPosition = state.positionLiquidity !== undefined && state.positionLiquidity > 0n;
  const hasSlashedBond = state.claimableSlashedBond !== undefined && state.claimableSlashedBond > 0n;
  const unsettled = hasPosition && !state.currentSettlement?.settled;

  return (
    <div style={{ display: "flex", flexDirection: "column", gap: 16 }}>
      <div className="grid-2">
        <div className="card">
          <div className="card-header">
            <h3 className="card-title">
              <CheckSquare size={16} />
              Epoch Settlement &amp; Outcome
            </h3>
            <span className={`badge ${state.currentSettlement?.settled ? "badge-success" : "badge-neutral"}`}>
              {state.currentSettlement?.settled ? "Settled" : "Pending"}
            </span>
          </div>

          <table className="table" style={{ marginBottom: 14 }}>
            <tbody>
              <tr>
                <td className="muted">Current Epoch Start</td>
                <td className="tabular">{formatTimestamp(state.currentTwinEpochStart)}</td>
              </tr>
              <tr>
                <td className="muted">Epoch Length</td>
                <td className="tabular">
                  {state.epochLength !== undefined ? `${state.epochLength.toString()} s` : "Data unavailable"}
                </td>
              </tr>
              <tr>
                <td className="muted">Settled Alpha</td>
                <td className="tabular">
                  {state.currentSettlement?.settled
                    ? formatSignedUsdWad(state.currentSettlement.alphaUsdWad)
                    : "Not settled"}
                </td>
              </tr>
              <tr>
                <td className="muted">Performance Fee Accrued</td>
                <td className="tabular">
                  {state.currentSettlement?.settled ? formatUsdWad(state.currentSettlement.feeUsdWad) : "—"}
                </td>
              </tr>
              <tr>
                <td className="muted">Slashed Bond</td>
                <td className="tabular">
                  {state.currentSettlement?.settled
                    ? `${formatToken(state.currentSettlement.slashAmount, state.bondDecimals)} ${state.bondSymbol} (${formatUsdWad(state.currentSettlement.slashUsdWad)})`
                    : "—"}
                </td>
              </tr>
            </tbody>
          </table>

          <button
            type="button"
            className="btn btn-primary"
            style={{ width: "100%" }}
            disabled={busy || !state.vaultAddr || Boolean(state.vaultClosed) || Boolean(state.currentSettlement?.settled)}
            onClick={() => {
              if (!state.vaultAddr) return;
              void txRunner.execute("Settle Epoch", {
                address: state.vaultAddr,
                abi: curatorVaultAbi,
                functionName: "settleEpoch",
              });
            }}
          >
            Settle Epoch (Permissionless)
          </button>
        </div>

        <div className="card">
          <div className="card-header">
            <h3 className="card-title">
              <Coins size={16} />
              Depositor Funding, Withdrawal &amp; Slashed Bond Claim
            </h3>
          </div>

          <div className="grid-2">
            <div className="field-group">
              <label className="field-label">Approve {state.token0Symbol} for Vault</label>
              <div style={{ display: "flex", gap: 6 }}>
                <input className="input" value={approve0Str} onChange={(e) => setApprove0Str(e.target.value)} />
                <button
                  type="button"
                  className="btn btn-secondary"
                  disabled={busy || !state.token0Addr || !state.vaultAddr}
                  onClick={() => {
                    const amt = safeParseUnits(approve0Str, state.token0Decimals);
                    if (!amt || !state.token0Addr || !state.vaultAddr) return;
                    void txRunner.execute(`Approve ${state.token0Symbol}`, {
                      address: state.token0Addr,
                      abi: erc20Abi,
                      functionName: "approve",
                      args: [state.vaultAddr, amt],
                    });
                  }}
                >
                  Approve
                </button>
              </div>
            </div>

            <div className="field-group">
              <label className="field-label">Approve {state.token1Symbol} for Vault</label>
              <div style={{ display: "flex", gap: 6 }}>
                <input className="input" value={approve1Str} onChange={(e) => setApprove1Str(e.target.value)} />
                <button
                  type="button"
                  className="btn btn-secondary"
                  disabled={busy || !state.token1Addr || !state.vaultAddr}
                  onClick={() => {
                    const amt = safeParseUnits(approve1Str, state.token1Decimals);
                    if (!amt || !state.token1Addr || !state.vaultAddr) return;
                    void txRunner.execute(`Approve ${state.token1Symbol}`, {
                      address: state.token1Addr,
                      abi: erc20Abi,
                      functionName: "approve",
                      args: [state.vaultAddr, amt],
                    });
                  }}
                >
                  Approve
                </button>
              </div>
            </div>
          </div>

          {unsettled && (
            <div className="banner banner-warning" style={{ marginBottom: 12 }}>
              <div style={{ display: "flex", alignItems: "center", gap: 8 }}>
                <AlertTriangle size={15} />
                <span>
                  Current epoch is unsettled. Calling <code>withdrawAll()</code> now will permanently place the vault in
                  exit-only mode (<code>vaultClosed = true</code>).
                </span>
              </div>
            </div>
          )}

          <button
            type="button"
            className="btn btn-danger"
            style={{ width: "100%", marginBottom: 14 }}
            disabled={busy || !isDepositorWallet || !hasPosition || !state.vaultAddr}
            onClick={() => {
              if (!state.vaultAddr) return;
              void txRunner.execute("Withdraw All LP Assets", {
                address: state.vaultAddr,
                abi: curatorVaultAbi,
                functionName: "withdrawAll",
              });
            }}
          >
            Withdraw All LP Assets
          </button>

          <div className="metric-box" style={{ display: "flex", alignItems: "center", justifyContent: "space-between", gap: 12 }}>
            <div>
              <div className="metric-label">Claimable Slashed Bond</div>
              <div className="metric-value tabular" style={{ fontSize: 15 }}>
                {formatToken(state.claimableSlashedBond, state.bondDecimals)} {state.bondSymbol}
              </div>
            </div>
            <button
              type="button"
              className="btn btn-primary"
              disabled={busy || !isDepositorWallet || !hasSlashedBond || !state.vaultAddr}
              onClick={() => {
                if (!state.vaultAddr) return;
                void txRunner.execute("Claim Slashed Bond", {
                  address: state.vaultAddr,
                  abi: curatorVaultAbi,
                  functionName: "claimSlashedBond",
                });
              }}
            >
              Claim Slashed Bond
            </button>
          </div>
        </div>
      </div>
    </div>
  );
}
