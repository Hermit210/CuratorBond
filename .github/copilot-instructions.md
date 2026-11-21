# CuratorBond: repository instructions

## What this is
A Uniswap v4 hook for the UHI11 Hookathon (theme: Curated Liquidity). Curators post a bond and run a vault under a mandate that the hook enforces. Each epoch the vault is compared with a passive twin: curators earn a fee only on returns above the twin and lose bond when they underperform it. Final submission is due Dec 3, 2026, 11:59 PM PST.

## Current state (authoritative: src/, README.md, DECISIONS.md, ASSUMPTIONS.md)
- Implemented: src/CuratorBondHook.sol (registration, bond escrow, pool-specific authorization, range and epoch rebalance checks, guarded transfers), a minimal CuratorVault using real PoolManager unlock callbacks, passive twin snapshots and anchor checkpoints, the related tests, and the simulation scaffold in sim/. Last verified: forge test 48 passed, 0 failed, 0 skipped.
- Hook unit tests directly call callbacks as the PoolManager; CuratorVault integration tests exercise the real unlock/callback flow. Neither is a full production vault or settlement integration.
- Not implemented yet: twin valuation, settlement, performance fee, slashing, vesting, circuit breaker, and frontend.
- Key finding: an uninitialized twin range reports wrong fee growth once the price crosses its boundary. The vault creates a permanent 1-liquidity anchor at [-600, 600] and one persistent anchor per distinct twin range, reusing the fixed anchor when ranges coincide. Twin fee growth is measured as per-epoch DELTAS of StateLibrary.getFeeGrowthInside. See DECISIONS.md.
- The template Counter example was removed. Do not reintroduce it.
- Do not treat roadmap-only designs as existing implementation.

## Hard rules
1. Never invent function names, addresses, numbers or links. If something cannot be verified in the source under lib/, write UNVERIFIED.
2. Never commit, push, create remotes or change repository visibility unless the user says so. Ask before every commit.
3. Never commit secrets. If you find any, stop and tell the user.
4. Never weaken, delete or skip tests. Never edit anything under lib/.
5. All figures must come from real data or real test runs. Simulated curators are always labeled 'real prices, simulated curators'.
6. Keep output short: redirect long output to %TEMP% files and report only the last 15 lines plus exact passed, failed and skipped counts. Do one task at a time.

## Commands
- Install dependencies: forge install
- Build: forge build --sizes
- Full tests: forge test (CI uses forge test -vvv)
- Hook tests: forge test --match-path test/unit/CuratorBondHook.t.sol
- Twin fee-growth tests: forge test --match-path test/unit/TwinFeeGrowth.t.sol
- Simulation tests: cd sim; npm test
- Format project Solidity only: forge fmt src test script
- Format check: forge fmt --check src test script
- Use Foundry stable (nightly can differ). Solidity 0.8.30 via foundry.toml.
- If git status errors on nested submodules: git config --local diff.ignoreSubmodules all

## Scripts
- 00_DeployHook.s.sol mines and deploys CuratorBondHook. Needs CURATOR_BOND_TOKEN, CURATOR_BASE_BOND, CURATOR_BOND_PER_RISK_UNIT and CURATOR_EPOCH_LENGTH. Use a Foundry keystore account, never a private key in .env or command history.
- 01_CreatePoolAndAddLiquidity.s.sol, 02_AddLiquidity.s.sol and 03_Swap.s.sol are template examples and do not call a registered vault. script/testing/00_DeployV4.s.sol deploys local v4 artifacts for chain ID 31337.
- Network addresses live in script/base/BaseScript.sol.
- CI (.github/workflows/test.yml) runs only on manual dispatch.

## Architecture
- src/CuratorBondHook.sol extends OpenZeppelin's BaseHook (@openzeppelin/uniswap-hooks/). Enabled callbacks: beforeAddLiquidity and beforeRemoveLiquidity. The deployed address must encode exactly those permission bits, so getHookPermissions() and the mined address must stay consistent. Adding afterSwap means changing the flags and re-mining the address.
- Bond deposits use SafeERC20 with exact balance-delta checks. register and topUpBond use ReentrancyGuard.
- Tests: test/unit/CuratorBondHook.t.sol (direct callbacks, adversarial tokens), test/unit/CuratorVault.t.sol (real unlock flow, passive twin and anchors), and test/unit/TwinFeeGrowth.t.sol (initialized and uninitialized ranges, boundary crossings). Shared stack in test/utils/BaseTest.sol and Deployers.sol (Permit2, PoolManager, PositionManager, router, mock tokens). On chain ID 31337 they deploy local artifacts.
- Imports use remappings.txt: @uniswap/v4-core/, @uniswap/v4-periphery/, @openzeppelin/uniswap-hooks/, forge-std/, permit2/, solmate/, hookmate/. Do not edit vendored code under lib/.

## Code conventions
- Hooks implement internal _before* / _after* callbacks, not the external callback methods.
- Keep hook state scoped to PoolId unless a value is intentionally global.
- In tests, salt the hook address with 0x4444 << 144 or use HookMiner.find; in scripts the deployer is the CREATE2 factory proxy.
- Preserve type-specific zero values and return the BaseHook callback selector.
- Reuse PoolKey, PoolIdLibrary, Currency, StateLibrary and LiquidityAmounts from the v4 libraries.
- Test setup uses BaseTest.deployArtifactsAndLabel() and DeployCurrencyPair().
- Position ranges must align with pool tickSpacing; use TickMath and script/base/LiquidityHelpers.sol.
- Keep slippage and deadline values explicit at call sites.
