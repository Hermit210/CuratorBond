import fs from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const repoRoot = path.resolve(__dirname, "../..");
const outDir = path.join(repoRoot, "out");
const abiDir = path.resolve(__dirname, "../src/abis");

const TARGETS = [
  { name: "curatorBondHookAbi", artifact: "CuratorBondHook.sol/CuratorBondHook.json", file: "CuratorBondHook.ts" },
  { name: "curatorVaultAbi", artifact: "CuratorVault.sol/CuratorVault.json", file: "CuratorVault.ts" },
  { name: "settlementOracleAbi", artifact: "SettlementOracle.sol/SettlementOracle.json", file: "SettlementOracle.ts" },
  { name: "erc20Abi", artifact: "IERC20Metadata.sol/IERC20Metadata.json", file: "ERC20.ts" }
];

fs.mkdirSync(abiDir, { recursive: true });

for (const target of TARGETS) {
  const artifactPath = path.join(outDir, target.artifact);
  if (!fs.existsSync(artifactPath)) {
    throw new Error(`Missing Foundry artifact: ${artifactPath}. Run "forge build" from repo root first.`);
  }
  const parsed = JSON.parse(fs.readFileSync(artifactPath, "utf8"));
  const tsContent =
    `// Auto-generated from out/${target.artifact} via scripts/export-abis.mjs\n` +
    `export const ${target.name} = ${JSON.stringify(parsed.abi, null, 2)} as const;\n`;
  fs.writeFileSync(path.join(abiDir, target.file), tsContent);
  console.log(`Exported ${target.file} (${parsed.abi.length} ABI entries)`);
}
