import { useCallback } from "react";
import type { Address } from "viem";
import { useAccount, useBlockNumber, useReadContract, useReadContracts } from "wagmi";
import { curatorBondHookAbi } from "../abis/CuratorBondHook";
import { curatorVaultAbi } from "../abis/CuratorVault";
import { erc20Abi } from "../abis/ERC20";
import { asValidAddress, asValidBytes32, type ProtocolAddresses } from "../config/contracts";

const ZERO_ADDR: Address = "0x0000000000000000000000000000000000000000";

export function useProtocolState(addresses: ProtocolAddresses) {
  const { address: walletAddress } = useAccount();
  const hookAddr = asValidAddress(addresses.hookAddress);
  const vaultAddr = asValidAddress(addresses.vaultAddress);
  const bondAddr = asValidAddress(addresses.bondTokenAddress);
  const token0Addr = asValidAddress(addresses.token0Address);
  const token1Addr = asValidAddress(addresses.token1Address);
  const poolId = asValidBytes32(addresses.poolId);

  const { data: blockNumber } = useBlockNumber({ watch: true });

  const v = vaultAddr ?? ZERO_ADDR;
  const vaultReads = useReadContracts({
    contracts: [
      { address: v, abi: curatorVaultAbi, functionName: "curator" },
      { address: v, abi: curatorVaultAbi, functionName: "depositor" },
      { address: v, abi: curatorVaultAbi, functionName: "positionLiquidity" },
      { address: v, abi: curatorVaultAbi, functionName: "positionTickLower" },
      { address: v, abi: curatorVaultAbi, functionName: "positionTickUpper" },
      { address: v, abi: curatorVaultAbi, functionName: "totalShares" },
      { address: v, abi: curatorVaultAbi, functionName: "vaultClosed" },
      { address: v, abi: curatorVaultAbi, functionName: "currentTwinEpochStart" },
      { address: v, abi: curatorVaultAbi, functionName: "accruedFeeLiability0" },
      { address: v, abi: curatorVaultAbi, functionName: "accruedFeeLiability1" },
      { address: v, abi: curatorVaultAbi, functionName: "claimableFees0" },
      { address: v, abi: curatorVaultAbi, functionName: "claimableFees1" },
      { address: v, abi: curatorVaultAbi, functionName: "claimableSlashedBond" },
    ],
    query: { enabled: Boolean(vaultAddr) },
  });

  const h = hookAddr ?? ZERO_ADDR;
  const hookReads = useReadContracts({
    contracts: [
      { address: h, abi: curatorBondHookAbi, functionName: "epochLength" },
      { address: h, abi: curatorBondHookAbi, functionName: "bondToken" },
    ],
    query: { enabled: Boolean(hookAddr) },
  });

  const vaultCurator = vaultAddr ? (vaultReads.data?.[0]?.result as Address | undefined) : undefined;
  const vaultDepositor = vaultAddr ? (vaultReads.data?.[1]?.result as Address | undefined) : undefined;
  const positionLiquidity = vaultAddr ? (vaultReads.data?.[2]?.result as bigint | undefined) : undefined;
  const positionTickLower = vaultAddr ? (vaultReads.data?.[3]?.result as number | undefined) : undefined;
  const positionTickUpper = vaultAddr ? (vaultReads.data?.[4]?.result as number | undefined) : undefined;
  const totalShares = vaultAddr ? (vaultReads.data?.[5]?.result as bigint | undefined) : undefined;
  const vaultClosed = vaultAddr ? (vaultReads.data?.[6]?.result as boolean | undefined) : undefined;
  const currentTwinEpochStart = vaultAddr ? (vaultReads.data?.[7]?.result as bigint | undefined) : undefined;
  const accruedFeeLiability0 = vaultAddr ? (vaultReads.data?.[8]?.result as bigint | undefined) : undefined;
  const accruedFeeLiability1 = vaultAddr ? (vaultReads.data?.[9]?.result as bigint | undefined) : undefined;
  const claimableFees0 = vaultAddr ? (vaultReads.data?.[10]?.result as bigint | undefined) : undefined;
  const claimableFees1 = vaultAddr ? (vaultReads.data?.[11]?.result as bigint | undefined) : undefined;
  const claimableSlashedBond = vaultAddr ? (vaultReads.data?.[12]?.result as bigint | undefined) : undefined;

  const epochLength = hookAddr ? (hookReads.data?.[0]?.result as bigint | undefined) : undefined;
  const hookBondToken = hookAddr ? (hookReads.data?.[1]?.result as Address | undefined) : undefined;
  const effectiveBondToken = bondAddr || hookBondToken;

  const curatorRead = useReadContract({
    address: h,
    abi: curatorBondHookAbi,
    functionName: "curators",
    args: [vaultCurator ?? ZERO_ADDR],
    query: { enabled: Boolean(hookAddr && vaultCurator) },
  });

  const registeredVaultRead = useReadContract({
    address: h,
    abi: curatorBondHookAbi,
    functionName: "registeredVault",
    args: [v],
    query: { enabled: Boolean(hookAddr && vaultAddr) },
  });

  const valuationRead = useReadContract({
    address: v,
    abi: curatorVaultAbi,
    functionName: "getCurrentValuation",
    query: { enabled: Boolean(vaultAddr && positionLiquidity !== undefined && positionLiquidity > 0n) },
  });

  const settlementRead = useReadContract({
    address: v,
    abi: curatorVaultAbi,
    functionName: "getEpochSettlement",
    args: [currentTwinEpochStart ?? 0n],
    query: { enabled: Boolean(vaultAddr && currentTwinEpochStart !== undefined && currentTwinEpochStart > 0n) },
  });

  const bToken = effectiveBondToken ?? ZERO_ADDR;
  const t0 = token0Addr ?? ZERO_ADDR;
  const t1 = token1Addr ?? ZERO_ADDR;
  const w = walletAddress ?? ZERO_ADDR;

  const tokenMetaReads = useReadContracts({
    contracts: [
      { address: bToken, abi: erc20Abi, functionName: "symbol" },
      { address: bToken, abi: erc20Abi, functionName: "decimals" },
      { address: t0, abi: erc20Abi, functionName: "symbol" },
      { address: t0, abi: erc20Abi, functionName: "decimals" },
      { address: t1, abi: erc20Abi, functionName: "symbol" },
      { address: t1, abi: erc20Abi, functionName: "decimals" },
    ],
    query: { enabled: Boolean(effectiveBondToken && token0Addr && token1Addr) },
  });

  const walletBalReads = useReadContracts({
    contracts: [
      { address: bToken, abi: erc20Abi, functionName: "balanceOf", args: [w] },
      { address: t0, abi: erc20Abi, functionName: "balanceOf", args: [w] },
      { address: t1, abi: erc20Abi, functionName: "balanceOf", args: [w] },
    ],
    query: { enabled: Boolean(walletAddress && effectiveBondToken && token0Addr && token1Addr) },
  });

  const curatorTuple = curatorRead.data;
  const mandate = curatorTuple?.[0];

  const requiredBondRead = useReadContract({
    address: h,
    abi: curatorBondHookAbi,
    functionName: "requiredBond",
    args: [mandate ?? { maxRangeWidthTicks: 1, maxRebalancesPerEpoch: 1, feeBps: 0, maxSlashBpsPerEpoch: 0 }],
    query: { enabled: Boolean(hookAddr && mandate && mandate.maxRangeWidthTicks > 0) },
  });

  const refetchAll = useCallback(async () => {
    await Promise.all([
      vaultReads.refetch(),
      hookReads.refetch(),
      curatorRead.refetch(),
      registeredVaultRead.refetch(),
      valuationRead.refetch(),
      settlementRead.refetch(),
      tokenMetaReads.refetch(),
      walletBalReads.refetch(),
      requiredBondRead.refetch(),
    ]);
  }, [
    vaultReads,
    hookReads,
    curatorRead,
    registeredVaultRead,
    valuationRead,
    settlementRead,
    tokenMetaReads,
    walletBalReads,
    requiredBondRead,
  ]);

  return {
    blockNumber,
    isLoading: vaultReads.isLoading || hookReads.isLoading,
    hasError: vaultReads.isError || hookReads.isError,
    hookAddr,
    vaultAddr,
    poolId,
    effectiveBondToken,
    token0Addr,
    token1Addr,
    vaultCurator,
    vaultDepositor,
    positionLiquidity,
    positionTickLower,
    positionTickUpper,
    totalShares,
    vaultClosed,
    currentTwinEpochStart,
    accruedFeeLiability0,
    accruedFeeLiability1,
    claimableFees0,
    claimableFees1,
    claimableSlashedBond,
    epochLength,
    curatorState: curatorTuple
      ? {
          mandate: curatorTuple[0],
          bond: curatorTuple[1],
          cumAlpha: curatorTuple[2],
          hwm: curatorTuple[3],
          rebalancesThisEpoch: curatorTuple[4],
          epochStart: curatorTuple[5],
          frozen: curatorTuple[6],
        }
      : undefined,
    requiredBond: requiredBondRead.data,
    isVaultRegistered: registeredVaultRead.data,
    currentValuation: valuationRead.data,
    currentSettlement: settlementRead.data,
    bondSymbol: (tokenMetaReads.data?.[0]?.result as string | undefined) ?? "BOND",
    bondDecimals: (tokenMetaReads.data?.[1]?.result as number | undefined) ?? 18,
    token0Symbol: (tokenMetaReads.data?.[2]?.result as string | undefined) ?? "TOKEN0",
    token0Decimals: (tokenMetaReads.data?.[3]?.result as number | undefined) ?? 18,
    token1Symbol: (tokenMetaReads.data?.[4]?.result as string | undefined) ?? "TOKEN1",
    token1Decimals: (tokenMetaReads.data?.[5]?.result as number | undefined) ?? 18,
    walletBondBalance: walletBalReads.data?.[0]?.result as bigint | undefined,
    walletToken0Balance: walletBalReads.data?.[1]?.result as bigint | undefined,
    walletToken1Balance: walletBalReads.data?.[2]?.result as bigint | undefined,
    refetchAll,
  };
}
