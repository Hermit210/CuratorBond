import { Settings2 } from "lucide-react";
import { useState } from "react";
import type { ProtocolAddresses } from "../config/contracts";

interface ContractConfigPanelProps {
  chainId: number;
  addresses: ProtocolAddresses;
  overridden: boolean;
  onSave: (next: ProtocolAddresses) => void;
  onReset: () => void;
}

export function ContractConfigPanel({ chainId, addresses, overridden, onSave, onReset }: ContractConfigPanelProps) {
  const [draft, setDraft] = useState<ProtocolAddresses>(addresses);
  const [open, setOpen] = useState(!addresses.hookAddress || !addresses.vaultAddress);

  const missingCore = !addresses.hookAddress || !addresses.vaultAddress;

  return (
    <div className="card">
      <div className="card-header">
        <h2 className="card-title">
          <Settings2 size={17} />
          {chainId === 11155111 ? "Sepolia" : "Local Anvil"} Contract Addresses
        </h2>
        <div style={{ display: "flex", alignItems: "center", gap: 8 }}>
          <span className={`badge ${missingCore ? "badge-warning" : "badge-success"}`}>
            {missingCore ? "Addresses Not Configured" : "Addresses Configured"}
          </span>
          {overridden && (
            <button type="button" className="btn btn-secondary" onClick={onReset}>
              Reset to build defaults
            </button>
          )}
          <button type="button" className="btn btn-secondary" onClick={() => setOpen((v) => !v)}>
            {open ? "Hide" : "Edit Addresses"}
          </button>
        </div>
      </div>

      {missingCore && (
        <div className="banner banner-warning" style={{ marginBottom: open ? 14 : 0 }}>
          <span>
            No contract addresses are configured for chain {chainId}. Set the matching <code>VITE_*</code> variables at build time, or paste addresses below (stored only in this browser, only for this chain).
          </span>
        </div>
      )}

      {open && (
        <form
          onSubmit={(e) => {
            e.preventDefault();
            onSave(draft);
            setOpen(false);
          }}
        >
          <div className="grid-3">
            <div className="field-group">
              <label className="field-label">CuratorBondHook Address</label>
              <input
                className="input"
                placeholder="0x..."
                value={draft.hookAddress}
                onChange={(e) => setDraft({ ...draft, hookAddress: e.target.value as `0x${string}` | "" })}
              />
            </div>
            <div className="field-group">
              <label className="field-label">CuratorVault Address</label>
              <input
                className="input"
                placeholder="0x..."
                value={draft.vaultAddress}
                onChange={(e) => setDraft({ ...draft, vaultAddress: e.target.value as `0x${string}` | "" })}
              />
            </div>
            <div className="field-group">
              <label className="field-label">PoolId (bytes32)</label>
              <input
                className="input"
                placeholder="0x..."
                value={draft.poolId}
                onChange={(e) => setDraft({ ...draft, poolId: e.target.value as `0x${string}` | "" })}
              />
            </div>
            <div className="field-group">
              <label className="field-label">Bond Token Address</label>
              <input
                className="input"
                placeholder="0x..."
                value={draft.bondTokenAddress}
                onChange={(e) => setDraft({ ...draft, bondTokenAddress: e.target.value as `0x${string}` | "" })}
              />
            </div>
            <div className="field-group">
              <label className="field-label">Token0 Address</label>
              <input
                className="input"
                placeholder="0x..."
                value={draft.token0Address}
                onChange={(e) => setDraft({ ...draft, token0Address: e.target.value as `0x${string}` | "" })}
              />
            </div>
            <div className="field-group">
              <label className="field-label">Token1 Address</label>
              <input
                className="input"
                placeholder="0x..."
                value={draft.token1Address}
                onChange={(e) => setDraft({ ...draft, token1Address: e.target.value as `0x${string}` | "" })}
              />
            </div>
          </div>
          <div style={{ display: "flex", gap: 10, justifyContent: "flex-end" }}>
            <button type="submit" className="btn btn-primary">
              Save &amp; Connect Reads
            </button>
          </div>
        </form>
      )}
    </div>
  );
}



