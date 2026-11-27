import { BaseError, ContractFunctionRevertedError } from "viem";

const KNOWN_ERRORS: Record<string, string> = {
  InvalidMandate: "Invalid mandate parameters (width, rebalance limit, fee bps, or slash bps).",
  InsufficientBond: "Insufficient bond token balance or allowance for registration.",
  VaultNotRegistered: "This vault/pool pair is not registered with CuratorBondHook.",
  CuratorFrozen: "Curator is frozen because bond fell below required minimum. Top up bond to unfreeze.",
  MandateRangeExceeded: "Tick range exceeds the curator mandate's maxRangeWidthTicks.",
  RebalanceLimitExceeded: "Per-epoch rebalance limit exceeded.",
  TopUpRequired: "Top-up amount must be greater than zero.",
  InvalidVault: "Invalid vault or caller is not the vault's immutable curator.",
  InsufficientBondReceived: "Inexact bond token transfer (fee-on-transfer tokens are rejected).",
  EpochNotExpired: "Current epoch has not expired yet; settlement is only allowed after epochLength.",
  EpochAlreadySettled: "This epoch has already been settled.",
  EpochStateMismatch: "Hook and Vault epoch state do not match.",
  UnauthorizedCurator: "Connected wallet is not the vault's immutable curator.",
  UnauthorizedDepositor: "Connected wallet is not the vault's immutable depositor.",
  DepositDuringActiveEpoch: "Additional deposits are blocked during an active epoch.",
  SettlementRequired: "Previous epoch expired and must be settled before depositing or rebalancing.",
  VaultClosed: "Vault is permanently closed (exit-only mode) after an unsettled early withdrawal.",
  NoClaimableFees: "No funded curator performance fees are currently available to claim.",
  NoClaimableSlashedBond: "No slashed bond tokens are currently available to claim.",
  EpochNotComparable: "Epoch is non-comparable (untracked balance change or exit-only state).",
  StalePrice: "Oracle price feed is stale (> 1 hour old).",
  PoolPriceDeviationExceeded: "Pool price deviates > 1% from oracle reference price.",
  InexactTokenTransfer: "Inexact ERC20 token transfer detected.",
};

export function decodeProtocolError(err: unknown): string {
  if (err instanceof BaseError) {
    const revertErr = err.walk((e) => e instanceof ContractFunctionRevertedError);
    if (revertErr instanceof ContractFunctionRevertedError) {
      const errorName = revertErr.data?.errorName;
      if (errorName && KNOWN_ERRORS[errorName]) {
        return `${errorName}: ${KNOWN_ERRORS[errorName]}`;
      }
      if (errorName) return `Contract reverted: ${errorName}`;
    }
    if (err.shortMessage) return err.shortMessage;
  }
  if (err instanceof Error) return err.message;
  return "Transaction failed with an unknown error.";
}
