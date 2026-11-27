import assert from "node:assert/strict";
import fs from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";
import {
  createPublicClient,
  createTestClient,
  createWalletClient,
  http,
  maxUint256,
  parseEther,
} from "viem";
import { privateKeyToAccount } from "viem/accounts";
import { anvil } from "viem/chains";
import { curatorBondHookAbi } from "../src/abis/CuratorBondHook.ts";
import { curatorVaultAbi } from "../src/abis/CuratorVault.ts";
import { erc20Abi } from "../src/abis/ERC20.ts";

// Note: Run after DeployLocalDemo.s.sol on local Anvil (http://127.0.0.1:8545)
// Usage: node --experimental-strip-types scripts/verify-anvil-e2e.mjs <broadcast-json-or-env>

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const repoRoot = path.resolve(__dirname, "../..");

const rpcUrl = process.env.RPC_URL || "http://127.0.0.1:8545";
const publicClient = createPublicClient({ chain: anvil, transport: http(rpcUrl) });
const testClient = createTestClient({ chain: anvil, mode: "anvil", transport: http(rpcUrl) });

// Standard Anvil test accounts (never used on mainnet)
const deployer = privateKeyToAccount("0xac0974bec39a17e36ba4a6b4d238ff944bacb478cbed5efcae784d7bf4f2ff80");
const curator = privateKeyToAccount("0x59c6995e998f97a5a0044966f0945389dc9e86dae88c7a8412f4603b6b78690d");
const depositor = privateKeyToAccount("0x5de4111afa1a4b94908f83103eb1f1706367c2e68ca870fc3fb9a804cdab365a");

const deployerWallet = createWalletClient({ account: deployer, chain: anvil, transport: http(rpcUrl) });
const curatorWallet = createWalletClient({ account: curator, chain: anvil, transport: http(rpcUrl) });
const depositorWallet = createWalletClient({ account: depositor, chain: anvil, transport: http(rpcUrl) });

const env = process.env;
const hookAddr = env.HOOK;
const vaultAddr = env.VAULT;
const bondTokenAddr = env.BOND_TOKEN;
const token0Addr = env.TOKEN0;
const token1Addr = env.TOKEN1;
const poolId = env.POOL_ID;
const swapRouterAddr = env.SWAP_ROUTER;
const oracleAddr = env.ORACLE;
const feed0Addr = env.FEED0;
const feed1Addr = env.FEED1;
const bondFeedAddr = env.BOND_FEED;

if (!hookAddr || !vaultAddr || !bondTokenAddr || !token0Addr || !token1Addr || !poolId) {
  throw new Error("Missing deployed contract env vars (HOOK, VAULT, BOND_TOKEN, TOKEN0, TOKEN1, POOL_ID)");
}

const swapRouterAbi = JSON.parse(
  fs.readFileSync(path.join(repoRoot, "out/PoolSwapTest.sol/PoolSwapTest.json"), "utf8"),
).abi;
const mockFeedAbi = JSON.parse(
  fs.readFileSync(path.join(repoRoot, "out/MockAggregatorV3.sol/MockAggregatorV3.json"), "utf8"),
).abi;
const oracleAbi = JSON.parse(
  fs.readFileSync(path.join(repoRoot, "out/SettlementOracle.sol/SettlementOracle.json"), "utf8"),
).abi;
const poolManagerAbi = JSON.parse(
  fs.readFileSync(path.join(repoRoot, "out/PoolManager.sol/PoolManager.json"), "utf8"),
).abi;
const poolManagerAddr = env.POOL_MANAGER;

async function sendAndConfirm(wallet, req) {
  const hash = await wallet.writeContract(req);
  const receipt = await publicClient.waitForTransactionReceipt({ hash });
  assert.equal(receipt.status, "success", `Tx failed: ${hash}`);
  return hash;
}

let roundId = 1n;
async function syncOracle() {
  const block = await publicClient.getBlock();
  // Read slot0 via extsload not needed if swap is small (< 1% deviation), just refresh timestamps
  roundId += 1n;
  await sendAndConfirm(deployerWallet, {
    address: feed0Addr,
    abi: mockFeedAbi,
    functionName: "setRound",
    args: [roundId, 100000000n, block.timestamp, block.timestamp, roundId],
  });
  await sendAndConfirm(deployerWallet, {
    address: feed1Addr,
    abi: mockFeedAbi,
    functionName: "setRound",
    args: [roundId, 100000000n, block.timestamp, block.timestamp, roundId],
  });
  await sendAndConfirm(deployerWallet, {
    address: bondFeedAddr,
    abi: mockFeedAbi,
    functionName: "setRound",
    args: [roundId, 100000000n, block.timestamp, block.timestamp, roundId],
  });
}

// 1. Approve & register curator
const mandate = { maxRangeWidthTicks: 1200, maxRebalancesPerEpoch: 10, feeBps: 1000, maxSlashBpsPerEpoch: 1000 };
const requiredBond = await publicClient.readContract({
  address: hookAddr,
  abi: curatorBondHookAbi,
  functionName: "requiredBond",
  args: [mandate],
});
const txApproveBond = await sendAndConfirm(curatorWallet, {
  address: bondTokenAddr,
  abi: erc20Abi,
  functionName: "approve",
  args: [hookAddr, requiredBond],
});
const txRegister = await sendAndConfirm(curatorWallet, {
  address: hookAddr,
  abi: curatorBondHookAbi,
  functionName: "register",
  args: [vaultAddr, poolId, mandate],
});
console.log("1. Registered curator:", txRegister, "requiredBond:", requiredBond.toString());

// 2. Depositor approves token0 & token1, curator deposits & adds liquidity [-600, 600]
await sendAndConfirm(depositorWallet, {
  address: token0Addr,
  abi: erc20Abi,
  functionName: "approve",
  args: [vaultAddr, maxUint256],
});
await sendAndConfirm(depositorWallet, {
  address: token1Addr,
  abi: erc20Abi,
  functionName: "approve",
  args: [vaultAddr, maxUint256],
});

const poolKey = {
  currency0: token0Addr,
  currency1: token1Addr,
  fee: 3000,
  tickSpacing: 60,
  hooks: hookAddr,
};

const txDeposit = await sendAndConfirm(curatorWallet, {
  address: vaultAddr,
  abi: curatorVaultAbi,
  functionName: "depositAndAddLiquidity",
  args: [poolKey, -600, 600, parseEther("1"), parseEther("0.1"), parseEther("0.1")],
});
console.log("2. Deposit & Add Liquidity:", txDeposit);

const epoch1 = await publicClient.readContract({
  address: vaultAddr,
  abi: curatorVaultAbi,
  functionName: "currentTwinEpochStart",
});

// 3. Rebalance into [-120, 120] with 2x liquidity + small swaps -> positive alpha
const txRebal1 = await sendAndConfirm(curatorWallet, {
  address: vaultAddr,
  abi: curatorVaultAbi,
  functionName: "rebalance",
  args: [-120, 120, parseEther("2"), parseEther("0.1"), parseEther("0.1")],
});
console.log("3. Rebalance 1:", txRebal1);

const swapSettings = { takeClaims: false, settleUsingBurn: false };
const MIN_SQRT_PRICE_LIMIT = 4295128740n;
const MAX_SQRT_PRICE_LIMIT = 1461446703485210103287273052203988822378723970341n;
await sendAndConfirm(deployerWallet, {
  address: swapRouterAddr,
  abi: swapRouterAbi,
  functionName: "swap",
  args: [poolKey, { zeroForOne: true, amountSpecified: -parseEther("0.002"), sqrtPriceLimitX96: MIN_SQRT_PRICE_LIMIT }, swapSettings, "0x"],
});
await sendAndConfirm(deployerWallet, {
  address: swapRouterAddr,
  abi: swapRouterAbi,
  functionName: "swap",
  args: [poolKey, { zeroForOne: false, amountSpecified: -parseEther("0.002"), sqrtPriceLimitX96: MAX_SQRT_PRICE_LIMIT }, swapSettings, "0x"],
});

// 4. Warp past epoch1 & settle
await testClient.increaseTime({ seconds: 7 * 24 * 3600 + 10 });
await testClient.mine({ blocks: 1 });
await syncOracle();

const txSettle1 = await sendAndConfirm(deployerWallet, {
  address: vaultAddr,
  abi: curatorVaultAbi,
  functionName: "settleEpoch",
});
const s1 = await publicClient.readContract({
  address: vaultAddr,
  abi: curatorVaultAbi,
  functionName: "getEpochSettlement",
  args: [epoch1],
});
assert.ok(s1.settled && s1.alphaUsdWad > 0n && s1.feeUsdWad > 0n, "Expected positive alpha & fee in Epoch 1");
console.log("4. Settled Epoch 1 (alpha > 0):", txSettle1, "alpha:", s1.alphaUsdWad.toString(), "fee:", s1.feeUsdWad.toString());

// 5. Roll into Epoch 2 on [-600, 600], claim funded fees, then rebalance out-of-range [1200, 1800]
await sendAndConfirm(curatorWallet, {
  address: vaultAddr,
  abi: curatorVaultAbi,
  functionName: "rebalance",
  args: [-600, 600, parseEther("1"), parseEther("0.1"), parseEther("0.1")],
});
const epoch2 = await publicClient.readContract({
  address: vaultAddr,
  abi: curatorVaultAbi,
  functionName: "currentTwinEpochStart",
});

const claimable0 = await publicClient.readContract({ address: vaultAddr, abi: curatorVaultAbi, functionName: "claimableFees0" });
const claimable1 = await publicClient.readContract({ address: vaultAddr, abi: curatorVaultAbi, functionName: "claimableFees1" });
if (claimable0 > 0n || claimable1 > 0n) {
  const txClaimFees = await sendAndConfirm(curatorWallet, {
    address: vaultAddr,
    abi: curatorVaultAbi,
    functionName: "claimFees",
  });
  console.log("5. Claimed performance fees:", txClaimFees);
}

await sendAndConfirm(curatorWallet, {
  address: vaultAddr,
  abi: curatorVaultAbi,
  functionName: "rebalance",
  args: [1200, 1800, parseEther("1"), parseEther("0.1"), parseEther("0.1")],
});
await sendAndConfirm(deployerWallet, {
  address: swapRouterAddr,
  abi: swapRouterAbi,
  functionName: "swap",
  args: [poolKey, { zeroForOne: true, amountSpecified: -parseEther("0.002"), sqrtPriceLimitX96: MIN_SQRT_PRICE_LIMIT }, swapSettings, "0x"],
});
await sendAndConfirm(deployerWallet, {
  address: swapRouterAddr,
  abi: swapRouterAbi,
  functionName: "swap",
  args: [poolKey, { zeroForOne: false, amountSpecified: -parseEther("0.002"), sqrtPriceLimitX96: MAX_SQRT_PRICE_LIMIT }, swapSettings, "0x"],
});

// 6. Warp past epoch2 & settle negative alpha -> bond slash & frozen
await testClient.increaseTime({ seconds: 7 * 24 * 3600 + 10 });
await testClient.mine({ blocks: 1 });
await syncOracle();

const txSettle2 = await sendAndConfirm(deployerWallet, {
  address: vaultAddr,
  abi: curatorVaultAbi,
  functionName: "settleEpoch",
});
const s2 = await publicClient.readContract({
  address: vaultAddr,
  abi: curatorVaultAbi,
  functionName: "getEpochSettlement",
  args: [epoch2],
});
assert.ok(s2.settled && s2.alphaUsdWad < 0n && s2.slashAmount > 0n, "Expected negative alpha & bond slash in Epoch 2");
const curatorStateAfter = await publicClient.readContract({
  address: hookAddr,
  abi: curatorBondHookAbi,
  functionName: "curators",
  args: [curator.address],
});
assert.equal(curatorStateAfter[6], true, "Curator should be frozen after bond slash");
console.log("6. Settled Epoch 2 (slash + freeze):", txSettle2, "slashAmount:", s2.slashAmount.toString());

// 7. Depositor claims slashed bond and verifies balance increase
const depBondBefore = await publicClient.readContract({
  address: bondTokenAddr,
  abi: erc20Abi,
  functionName: "balanceOf",
  args: [depositor.address],
});
const txClaimSlash = await sendAndConfirm(depositorWallet, {
  address: vaultAddr,
  abi: curatorVaultAbi,
  functionName: "claimSlashedBond",
});
const depBondAfter = await publicClient.readContract({
  address: bondTokenAddr,
  abi: erc20Abi,
  functionName: "balanceOf",
  args: [depositor.address],
});
assert.equal(depBondAfter - depBondBefore, s2.slashAmount, "Depositor must receive exact slashed bond");
console.log("7. Depositor claimed slashed bond:", txClaimSlash, "received:", (depBondAfter - depBondBefore).toString());

// 8. Depositor withdraws all LP assets even while curator is frozen
const txWithdraw = await sendAndConfirm(depositorWallet, {
  address: vaultAddr,
  abi: curatorVaultAbi,
  functionName: "withdrawAll",
});
const posLiqAfter = await publicClient.readContract({
  address: vaultAddr,
  abi: curatorVaultAbi,
  functionName: "positionLiquidity",
});
assert.equal(posLiqAfter, 0n, "Vault position liquidity should be 0 after withdrawAll");
console.log("8. Depositor withdrew all while curator frozen:", txWithdraw);
console.log("ALL ANVIL E2E ACCEPTANCE CHECKS PASSED!");
