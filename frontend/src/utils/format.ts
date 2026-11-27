import { formatUnits, parseUnits } from "viem";

export function shortAddr(addr?: string): string {
  if (!addr) return "—";
  return `${addr.slice(0, 6)}…${addr.slice(-4)}`;
}

export function formatToken(amount: bigint | undefined, decimals = 18, precision = 4): string {
  if (amount === undefined) return "Data unavailable";
  const str = formatUnits(amount, decimals);
  const [whole, frac = ""] = str.split(".");
  if (!frac || precision === 0) return whole;
  const trimmed = frac.slice(0, precision).replace(/0+$/, "");
  return trimmed ? `${whole}.${trimmed}` : whole;
}

export function formatSignedUsdWad(value: bigint | undefined, precision = 2): string {
  if (value === undefined) return "Data unavailable";
  const sign = value < 0n ? "-" : value > 0n ? "+" : "";
  const abs = value < 0n ? -value : value;
  return `${sign}$${formatToken(abs, 18, precision)}`;
}

export function formatUsdWad(value: bigint | undefined, precision = 2): string {
  if (value === undefined) return "Data unavailable";
  return `$${formatToken(value, 18, precision)}`;
}

export function formatTimestamp(ts: bigint | number | undefined): string {
  if (ts === undefined || ts === 0n || ts === 0) return "—";
  const num = typeof ts === "bigint" ? Number(ts) : ts;
  return new Date(num * 1000).toLocaleString();
}

export function safeParseUnits(value: string, decimals = 18): bigint | undefined {
  try {
    const trimmed = value.trim();
    if (!trimmed) return undefined;
    return parseUnits(trimmed, decimals);
  } catch {
    return undefined;
  }
}
