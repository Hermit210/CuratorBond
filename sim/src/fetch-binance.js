import fs from "node:fs";
import { fileURLToPath } from "node:url";

const endMs = Date.now();
const startMs = endMs - 90 * 24 * 60 * 60 * 1000;
const outPath = fileURLToPath(new URL("../data/ethusdt-1h.csv", import.meta.url));
fs.mkdirSync(new URL("../data/", import.meta.url), { recursive: true });

const rows = [];
let cursor = startMs;
while (cursor < endMs) {
  const url = new URL("https://api.binance.com/api/v3/klines");
  url.searchParams.set("symbol", "ETHUSDT");
  url.searchParams.set("interval", "1h");
  url.searchParams.set("startTime", String(cursor));
  url.searchParams.set("endTime", String(endMs));
  url.searchParams.set("limit", "1000");

  const response = await fetch(url);
  if (!response.ok) throw new Error(`Binance returned ${response.status}`);
  const batch = await response.json();
  if (!batch.length) break;

  for (const candle of batch) {
    const timestamp = candle[0];
    const close = Number(candle[4]);
    const quoteVolume = Number(candle[7]);
    if (!rows.some((row) => row[0] === timestamp)) rows.push([timestamp, close, quoteVolume]);
  }

  cursor = batch.at(-1)[0] + 60 * 60 * 1000;
  if (batch.length < 1000) break;
}

rows.sort((a, b) => a[0] - b[0]);
fs.writeFileSync(outPath, [
  "timestamp,price,volumeUsd",
  ...rows.map(([timestamp, price, volume]) => `${timestamp},${price},${volume}`)
].join("\n"));

console.log(`Wrote ${rows.length} hourly rows to ${outPath}`);
