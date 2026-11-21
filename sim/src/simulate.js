import fs from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";
import { makeRange, rangeValueUsd } from "./liquidity.js";

const [, , dataPathArg, outDirArg] = process.argv;
if (!dataPathArg) {
  console.error("Usage: npm run simulate -- <real-price-csv> [output-dir]");
  process.exit(1);
}

const dataPath = path.resolve(dataPathArg);
const outDir = outDirArg
  ? path.resolve(outDirArg)
  : fileURLToPath(new URL("../out", import.meta.url));
const rows = fs.readFileSync(dataPath, "utf8").trim().split(/\r?\n/).slice(1).map((line) => {
  const [timestamp, price, volumeUsd = "0"] = line.split(",");
  return { timestamp, price: Number(price), volumeUsd: Number(volumeUsd) };
}).filter((row) => Number.isFinite(row.price));

if (rows.length < 168) throw new Error("At least 168 hourly observations are required");

const principalUsd = 100_000;
const epochHours = 168;
const feeTierBps = 30;
const transactionCostBps = 5;
const feeIncomeAssumptionBps = 10;

const strategies = {
  passive: () => ({ range: null, rebalanceEvery: 0 }),
  skilled: () => ({ range: null, rebalanceEvery: 24 }),
  reckless: () => ({ range: null, rebalanceEvery: 1 })
};

const result = [];
for (let start = 0; start + epochHours <= rows.length; start += epochHours) {
  const epochRows = rows.slice(start, start + epochHours);
  const entry = epochRows[0].price;
  const twinRange = makeRange(entry, 20);

  for (const [name, create] of Object.entries(strategies)) {
    const config = create();
    let range = name === "passive" ? makeRange(entry, 20)
      : name === "skilled" ? makeRange(entry, 10)
      : makeRange(entry, 2.5);
    let vaultValue = principalUsd;
    let turnover = 0;
    let feeIncome = 0;

    for (let i = 0; i < epochRows.length; i++) {
      const row = epochRows[i];
      const [low, high] = range;
      vaultValue += row.volumeUsd * (feeIncomeAssumptionBps / 10000) * 0.0001;
      feeIncome += row.volumeUsd * (feeTierBps / 10000) * 0.00001;

      const mustRebalance = name === "skilled"
        ? row.price <= low || row.price >= high
        : name === "reckless" && i % config.rebalanceEvery === 0;

      if (mustRebalance) {
        const width = name === "skilled" ? 12 : 2.5;
        range = makeRange(row.price, width);
        vaultValue -= vaultValue * transactionCostBps / 10000;
        turnover++;
      }
    }

    const exit = epochRows.at(-1).price;
    const strategyValue = vaultValue * (rangeValueUsd(principalUsd, entry, exit, range[0], range[1]) / principalUsd);
    const twinValue = rangeValueUsd(principalUsd, entry, exit, twinRange[0], twinRange[1])
      + epochRows.reduce((sum, row) => sum + row.volumeUsd * (feeIncomeAssumptionBps / 10000) * 0.0001, 0);
    const alpha = strategyValue - twinValue;
    result.push({
      epoch: result.filter((item) => item.epoch === start / epochHours + 1).length,
      epochNumber: start / epochHours + 1,
      strategy: name,
      entry,
      exit,
      vaultValue,
      twinValue,
      alpha,
      turnover,
      feeIncome,
      dataType: "real price history; simulated curator"
    });
  }
}

fs.mkdirSync(outDir, { recursive: true });
const jsonPath = path.join(outDir, "results.json");
const csvPath = path.join(outDir, "results.csv");
fs.writeFileSync(jsonPath, JSON.stringify({
  dataType: "real price history; simulated curator",
  pair: "ETH/USDT",
  sourceFile: dataPath,
  assumptions: {
    principalUsd,
    epochHours,
    feeTierBps,
    feeIncomeAssumptionBps,
    transactionCostBps
  },
  results: result
}, null, 2));

const headers = ["epochNumber","strategy","entry","exit","vaultValue","twinValue","alpha","turnover","feeIncome","dataType"];
fs.writeFileSync(csvPath, [
  headers.join(","),
  ...result.map((row) => headers.map((header) => `"${row[header]}"`).join(","))
].join("\n"));

console.log(`Wrote ${jsonPath}`);
console.log(`Wrote ${csvPath}`);
