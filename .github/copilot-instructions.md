# Repository instructions

## Project summary

**Current-state correction:** The paragraph below is historical. `src/CuratorBondHook.sol` implements registration, bond escrow, pool-specific authorization, range and epoch rebalance checks, and guarded token transfers. The full CuratorVault, unlock flow, twin strategy, valuation, settlement, rewards, and slashing remain unimplemented; use the current source, `README.md`, `ASSUMPTIONS.md`, and `DECISIONS.md` as authoritative.

This repository is a Foundry template for an Uniswap v4 hook. The current implementation is a `Counter` hook used to verify callback behavior and provide a test/deployment scaffold. `README.md` also contains the BondFlux hackathon build roadmap, which describes intended future curator-vault, twin, settlement, fee, slashing, and safety features. Do not treat roadmap-only designs as existing implementation.

## Build and test commands

- Install dependencies: `forge install`
- Build with contract sizes: `forge build --sizes`
- Full test suite: `forge test`
- Verbose test run matching CI: `forge test -vvv`
- CuratorBond hook tests: `forge test --match-path test/unit/CuratorBondHook.t.sol`
- Twin fee-growth tests: `forge test --match-path test/unit/TwinFeeGrowth.t.sol`
- Simulation tests: `cd sim; npm test`
- Format project Solidity only: `forge fmt src test script`
- Check project formatting: `forge fmt --check src test script`

The GitHub Actions workflow runs `forge build --sizes` and `forge test -vvv` with recursive submodules on manual dispatch.

This project uses Foundry stable; Nightly can have compatibility differences. The configured compiler is Solidity `0.8.30`, via the default profile in `foundry.toml`.

## Local scripts

`00_DeployHook.s.sol` mines and deploys `CuratorBondHook`. It requires `CURATOR_BOND_TOKEN`, `CURATOR_BASE_BOND`, `CURATOR_BOND_PER_RISK_UNIT`, and `CURATOR_EPOCH_LENGTH`. The generic pool, liquidity, and swap scripts remain template examples and do not call a registered CuratorBond vault.

Start an Anvil node before executing the deployment script:

```bash
anvil
forge script script/00_DeployHook.s.sol --rpc-url http://localhost:8545 --account <KEYSTORE_ACCOUNT> --broadcast
```

The scripts are not a complete CuratorBond vault or pool integration flow:

1. `00_DeployHook.s.sol` mines and deploys the CuratorBond hook address with its required permission flags.
2. `01_CreatePoolAndAddLiquidity.s.sol` initializes a pool and adds the initial range position.
3. `02_AddLiquidity.s.sol` adds a position to an existing pool.
4. `03_Swap.s.sol` executes an example swap.
5. `script/testing/00_DeployV4.s.sol` deploys local Uniswap v4 artifacts for chain ID `31337`.

For production or RPC deployments, use a Foundry keystore/account instead of placing a private key in `.env` or command history. Update network-specific addresses and amounts in `script/base/BaseScript.sol` and the pool/liquidity scripts when adding support for another network.

## Architecture

### Hook source

`src/CuratorBondHook.sol` extends OpenZeppelin's `BaseHook`. It enables `beforeAddLiquidity` and `beforeRemoveLiquidity`, and its deployed address must encode those exact permission bits. Bond deposits use `SafeERC20` and exact balance-delta checks; `register` and `topUpBond` use OpenZeppelin `ReentrancyGuard`. `src/Counter.sol` remains a separate template example.

Uniswap v4 calls the hook through `PoolManager`. The hook address itself encodes enabled permission flags, so source permissions and the deployed address must stay consistent.

### Test environment

`test/unit/CuratorBondHook.t.sol` directly invokes hook callbacks as the PoolManager and includes adversarial token tests; it is not an end-to-end unlock/vault integration test. `test/unit/TwinFeeGrowth.t.sol` covers initialized and uninitialized tick ranges. `test/Counter.t.sol` remains the inherited template integration test.

`test/utils/BaseTest.sol` and `test/utils/Deployers.sol` supply the shared local test stack: Permit2, PoolManager, PositionManager, swap router, mock ERC20 tokens, labels, and chain-specific artifact selection. On chain ID `31337`, they deploy local artifacts; on other chains, they resolve canonical deployments.

### Dependencies and imports

Use the project remappings in `remappings.txt`:

- `@uniswap/v4-core/` and `@uniswap/v4-periphery/` for Uniswap v4 core/periphery
- `@openzeppelin/uniswap-hooks/` for `BaseHook` and OpenZeppelin hook helpers
- `forge-std/`, `permit2/`, `solmate/`, and `hookmate/` for testing and deployment support

Do not edit vendored code under `lib/`; change project code and update dependencies with `forge install` or `forge update` as needed.

## Code conventions

- Hooks inherit `BaseHook` and implement internal `_before*` / `_after*` callbacks, not the external callback methods directly.
- `getHookPermissions()` must exactly describe callbacks enabled by the implementation. Hook addresses are mined or deployed against this permission mask.
- Keep hook state scoped to `PoolId` unless a value is intentionally global. Pool-specific state is a key design requirement in this template.
- Salt the hook address during tests with `0x4444 << 144` or use `HookMiner.find` for scripts. In scripts, the deployer is the CREATE2 factory proxy; in tests, the deployer/address must match `address(this)` used for mining.
- For hooks with callback return values, preserve the type-specific zero value and return the corresponding `BaseHook` callback selector.
- Reuse `PoolKey`, `PoolIdLibrary`, `Currency`, `StateLibrary`, and `LiquidityAmounts` from the v4 libraries instead of introducing parallel representations.
- Test setup should use `BaseTest.deployArtifactsAndLabel()` and `DeployCurrencyPair()` rather than manually reassembling the v4 stack.
- Position ranges must align with the pool `tickSpacing`; derive and truncate ticks with `TickMath` and the helpers in `script/base/LiquidityHelpers.sol`.
- Use `uint24`/`int24` spacing and `sqrtPriceX96` consistently with the v4 APIs. Slippage and deadline values should remain explicit at call sites.
- Keep network configuration in `BaseScript.sol`: token addresses, hook address, and deployer/wallet resolution are shared by all operational scripts.
