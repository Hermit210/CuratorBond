import { Shield, Sliders } from "lucide-react";
import { useState } from "react";
import { useAccount } from "wagmi";
import { curatorBondHookAbi } from "../abis/CuratorBondHook";
import { curatorVaultAbi } from "../abis/CuratorVault";
import { erc20Abi } from "../abis/ERC20";
import type { ProtocolAddresses } from "../config/contracts";
import type { useContractTx } from "../hooks/useContractTx";
import type { useProtocolState } from "../hooks/useProtocolState";
import { formatToken, safeParseUnits } from "../utils/format";

interface CuratorPanelProps {
  addresses: ProtocolAddresses;
  state: ReturnType<typeof useProtocolState>;
  txRunner: ReturnType<typeof useContractTx>;
}

export function CuratorPanel({ addresses, state, txRunner }: CuratorPanelProps) {
  const { address: walletAddress } = useAccount();
  const isCuratorWallet =
    Boolean(walletAddress && state.vaultCurator) &&
    walletAddress!.toLowerCase() === state.vaultCurator!.toLowerCase();

  const [bondApproveAmt, setBondApproveAmt] = useState("1000");
  const [maxRangeWidth, setMaxRangeWidth] = useState("1200");
  const [maxRebalances, setMaxRebalances] = useState("10");
  const [feeBps, setFeeBps] = useState("1000");
  const [maxSlashBps, setMaxSlashBps] = useState("1000");
  const [topUpAmt, setTopUpAmt] = useState("100");

  const [tickLower, setTickLower] = useState("-600");
  const [tickUpper, setTickUpper] = useState("600");
  const [liquidityStr, setLiquidityStr] = useState("1");
  const [amount0MaxStr, setAmount0MaxStr] = useState("1");
  const [amount1MaxStr, setAmount1MaxStr] = useState("1");

  const frozen = Boolean(state.curatorState?.frozen);
  const closed = Boolean(state.vaultClosed);
  const busy =
    txRunner.tx.phase === "simulating" ||
    txRunner.tx.phase === "awaiting_signature" ||
    txRunner.tx.phase === "pending";

  const canModifyLiquidity = !busy && !frozen && !closed && isCuratorWallet;
  const hasClaimableFees =
    (state.claimableFees0 !== undefined && state.claimableFees0 > 0n) ||
    (state.claimableFees1 !== undefined && state.claimableFees1 > 0n);

  return (
    <div style={{ display: "flex", flexDirection: "column", gap: 16 }}>
      {!isCuratorWallet && state.vaultCurator && (
        <div className="banner banner-warning">
          <span>
            Connected wallet is not the vault&apos;s immutable curator (<code>{state.vaultCurator}</code>). Curator-only
            actions will revert on-chain.
          </span>
        </div>
      )}

      <div className="grid-2">
        <div className="card">
          <div className="card-header">
            <h3 className="card-title">
              <Shield size={16} />
              Bond &amp; Curator Registration
            </h3>
            <span className={`badge ${state.isVaultRegistered ? "badge-success" : "badge-neutral"}`}>
              {state.isVaultRegistered ? "Registered" : "Not Registered"}
            </span>
          </div>

          <div className="field-group">
            <label className="field-label">Approve {state.bondSymbol} for Hook</label>
            <div style={{ display: "flex", gap: 8 }}>
              <input className="input" value={bondApproveAmt} onChange={(e) => setBondApproveAmt(e.target.value)} />
              <button
                type="button"
                className="btn btn-secondary"
                disabled={busy || !state.effectiveBondToken || !state.hookAddr}
                onClick={() => {
                  const amt = safeParseUnits(bondApproveAmt, state.bondDecimals);
                  if (!amt || !state.effectiveBondToken || !state.hookAddr) return;
                  void txRunner.execute(`Approve ${state.bondSymbol}`, {
                    address: state.effectiveBondToken,
                    abi: erc20Abi,
                    functionName: "approve",
                    args: [state.hookAddr, amt],
                  });
                }}
              >
                Approve
              </button>
            </div>
          </div>

          <div className="grid-2">
            <div className="field-group">
              <label className="field-label">Max Range Width (ticks)</label>
              <input className="input" value={maxRangeWidth} onChange={(e) => setMaxRangeWidth(e.target.value)} />
            </div>
            <div className="field-group">
              <label className="field-label">Max Rebalances / Epoch</label>
              <input className="input" value={maxRebalances} onChange={(e) => setMaxRebalances(e.target.value)} />
            </div>
            <div className="field-group">
              <label className="field-label">Performance Fee (bps)</label>
              <input className="input" value={feeBps} onChange={(e) => setFeeBps(e.target.value)} />
            </div>
            <div className="field-group">
              <label className="field-label">Max Slash / Epoch (bps)</label>
              <input className="input" value={maxSlashBps} onChange={(e) => setMaxSlashBps(e.target.value)} />
            </div>
          </div>

          <button
            type="button"
            className="btn btn-primary"
            style={{ width: "100%", marginBottom: 14 }}
            disabled={busy || Boolean(state.isVaultRegistered) || !state.hookAddr || !state.vaultAddr || !state.poolId}
            onClick={() => {
              if (!state.hookAddr || !state.vaultAddr || !state.poolId) return;
              void txRunner.execute("Register Curator", {
                address: state.hookAddr,
                abi: curatorBondHookAbi,
                functionName: "register",
                args: [
                  state.vaultAddr,
                  state.poolId,
                  {
                    maxRangeWidthTicks: Number(maxRangeWidth),
                    maxRebalancesPerEpoch: Number(maxRebalances),
                    feeBps: Number(feeBps),
                    maxSlashBpsPerEpoch: Number(maxSlashBps),
                  },
                ],
              });
            }}
          >
            Register Curator &amp; Post Bond
          </button>

          <div className="field-group" style={{ marginBottom: 0 }}>
            <label className="field-label">Top Up Bond ({state.bondSymbol})</label>
            <div style={{ display: "flex", gap: 8 }}>
              <input className="input" value={topUpAmt} onChange={(e) => setTopUpAmt(e.target.value)} />
              <button
                type="button"
                className="btn btn-primary"
                disabled={busy || !state.hookAddr || !state.isVaultRegistered}
                onClick={() => {
                  const amt = safeParseUnits(topUpAmt, state.bondDecimals);
                  if (!amt || !state.hookAddr) return;
                  void txRunner.execute("Top Up Bond", {
                    address: state.hookAddr,
                    abi: curatorBondHookAbi,
                    functionName: "topUpBond",
                    args: [amt],
                  });
                }}
              >
                Top Up
              </button>
            </div>
          </div>
        </div>

        <div className="card">
          <div className="card-header">
            <h3 className="card-title">
              <Sliders size={16} />
              Liquidity &amp; Performance Fee Claims
            </h3>
          </div>

          <div className="grid-2">
            <div className="field-group">
              <label className="field-label">Tick Lower</label>
              <input className="input" value={tickLower} onChange={(e) => setTickLower(e.target.value)} />
            </div>
            <div className="field-group">
              <label className="field-label">Tick Upper</label>
              <input className="input" value={tickUpper} onChange={(e) => setTickUpper(e.target.value)} />
            </div>
          </div>

          <div className="field-group">
            <label className="field-label">Liquidity (1e18 units)</label>
            <input className="input" value={liquidityStr} onChange={(e) => setLiquidityStr(e.target.value)} />
          </div>

          <div className="grid-2">
            <div className="field-group">
              <label className="field-label">Max {state.token0Symbol}</label>
              <input className="input" value={amount0MaxStr} onChange={(e) => setAmount0MaxStr(e.target.value)} />
            </div>
            <div className="field-group">
              <label className="field-label">Max {state.token1Symbol}</label>
              <input className="input" value={amount1MaxStr} onChange={(e) => setAmount1MaxStr(e.target.value)} />
            </div>
          </div>

          <div style={{ display: "flex", gap: 10, marginBottom: 14 }}>
            <button
              type="button"
              className="btn btn-primary"
              style={{ flex: 1 }}
              disabled={
                !canModifyLiquidity || !state.vaultAddr || !state.hookAddr || !state.token0Addr || !state.token1Addr
              }
              onClick={() => {
                const liq = safeParseUnits(liquidityStr, 18);
                const max0 = safeParseUnits(amount0MaxStr, state.token0Decimals);
                const max1 = safeParseUnits(amount1MaxStr, state.token1Decimals);
                if (!liq || max0 === undefined || max1 === undefined || !state.vaultAddr || !state.hookAddr || !state.token0Addr || !state.token1Addr) {
                  return;
                }
                void txRunner.execute("Deposit & Add Liquidity", {
                  address: state.vaultAddr,
                  abi: curatorVaultAbi,
                  functionName: "depositAndAddLiquidity",
                  args: [
                    {
                      currency0: state.token0Addr,
                      currency1: state.token1Addr,
                      fee: addresses.poolFee,
                      tickSpacing: addresses.tickSpacing,
                      hooks: state.hookAddr,
                    },
                    Number(tickLower),
                    Number(tickUpper),
                    liq,
                    max0,
                    max1,
                  ],
                });
              }}
            >
              Deposit &amp; Add Liquidity
            </button>

            <button
              type="button"
              className="btn btn-secondary"
              style={{ flex: 1 }}
              disabled={!canModifyLiquidity || !state.vaultAddr || !state.positionLiquidity || state.positionLiquidity === 0n}
              onClick={() => {
                const liq = safeParseUnits(liquidityStr, 18);
                const max0 = safeParseUnits(amount0MaxStr, state.token0Decimals);
                const max1 = safeParseUnits(amount1MaxStr, state.token1Decimals);
                if (!liq || max0 === undefined || max1 === undefined || !state.vaultAddr) return;
                void txRunner.execute("Rebalance Liquidity", {
                  address: state.vaultAddr,
                  abi: curatorVaultAbi,
                  functionName: "rebalance",
                  args: [Number(tickLower), Number(tickUpper), liq, max0, max1],
                });
              }}
            >
              Rebalance
            </button>
          </div>

          <div className="metric-box" style={{ display: "flex", alignItems: "center", justifyContent: "space-between", gap: 12 }}>
            <div>
              <div className="metric-label">Claimable Curator Performance Fees</div>
              <div className="metric-value tabular" style={{ fontSize: 14 }}>
                {formatToken(state.claimableFees0, state.token0Decimals)} {state.token0Symbol} +{" "}
                {formatToken(state.claimableFees1, state.token1Decimals)} {state.token1Symbol}
              </div>
            </div>
            <button
              type="button"
              className="btn btn-primary"
              disabled={busy || !isCuratorWallet || !hasClaimableFees || !state.vaultAddr}
              onClick={() => {
                if (!state.vaultAddr) return;
                void txRunner.execute("Claim Performance Fees", {
                  address: state.vaultAddr,
                  abi: curatorVaultAbi,
                  functionName: "claimFees",
                });
              }}
            >
              Claim Fees
            </button>
          </div>
        </div>
      </div>
    </div>
  );
}
