import { AlertCircle, CheckCircle2, Loader2, X } from "lucide-react";
import type { TxState } from "../hooks/useContractTx";

interface TxStatusBannerProps {
  tx: TxState;
  onDismiss: () => void;
}

export function TxStatusBanner({ tx, onDismiss }: TxStatusBannerProps) {
  if (tx.phase === "idle") return null;

  const isWorking = tx.phase === "simulating" || tx.phase === "awaiting_signature" || tx.phase === "pending";
  const bannerClass =
    tx.phase === "error"
      ? "banner banner-danger"
      : tx.phase === "success"
        ? "banner banner-success"
        : "banner banner-warning";

  const statusText =
    tx.phase === "simulating"
      ? `Simulating ${tx.label}…`
      : tx.phase === "awaiting_signature"
        ? `Confirm ${tx.label} in wallet…`
        : tx.phase === "pending"
          ? `Waiting for receipt (${tx.label})…`
          : tx.phase === "success"
            ? `Confirmed: ${tx.label}`
            : `Failed (${tx.label}): ${tx.error}`;

  return (
    <div className={bannerClass} role="status">
      <div style={{ display: "flex", alignItems: "flex-start", gap: 10 }}>
        {isWorking ? (
          <Loader2 size={16} style={{ marginTop: 2 }} />
        ) : tx.phase === "success" ? (
          <CheckCircle2 size={16} style={{ marginTop: 2 }} />
        ) : (
          <AlertCircle size={16} style={{ marginTop: 2 }} />
        )}
        <div>
          <div style={{ fontWeight: 600 }}>{statusText}</div>
          {tx.hash && (
            <div className="tabular" style={{ fontSize: 12, marginTop: 3 }}>
              Tx Hash: {tx.hash}
            </div>
          )}
        </div>
      </div>
      {!isWorking && (
        <button
          type="button"
          className="btn btn-secondary"
          style={{ padding: "4px 8px" }}
          onClick={onDismiss}
          aria-label="Dismiss status"
        >
          <X size={14} />
        </button>
      )}
    </div>
  );
}
