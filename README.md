# CuratorBond

CuratorBond is a Uniswap v4 curated-liquidity protocol prototype that aligns liquidity curators with LPs through escrowed collateral bonds, passive-twin benchmarking, high-water-mark (HWM) alpha-only performance fees, and automatic negative-alpha bond slashing.

## Problem & Architecture

Traditional LP vaults either charge flat management/fee cuts regardless of benchmark performance or expose LPs to unchecked active-management losses. CuratorBond enforces on-chain accountability across four core contracts:

- **`CuratorBondHook` (`src/CuratorBondHook.sol`):** Uniswap v4 hook (`beforeAddLiquidity`, `beforeRemoveLiquidity`) that registers a 1:1 `(curator, vault, poolId)` pair, escrows ERC20 `bondToken`, enforces range-width and per-epoch rebalance limits, tracks authoritative `cumAlpha` and `hwm`, and executes bond slashing on negative alpha.
- **`CuratorVault` (`src/CuratorVault.sol`):** Single-depositor / single-curator prototype vault that manages Uniswap v4 liquidity via `PoolManager.unlock`, maintains the passive twin benchmark and persistent boundary anchors, settles epochs permissionlessly (`settleEpoch()`), isolates curator fees (`claimFees()`) and slashed bond collateral (`claimSlashedBond()`) from LP assets, and enforces permanent exit-only mode (`vaultClosed`) on unsettled early withdrawal.
- **`PortfolioValuation` (`src/libraries/PortfolioValuation.sol`):** Pure fixed-point math (`FullMath.mulDiv`) for USD WAD valuation, relative alpha, HWM fee calculation (`calculateHwmAndFee`), 50/50 in-kind fee conversion (`feeAmountsInKind`), and conservative bond-slash calculation (`calculateSlash`).
- **`SettlementOracle` (`src/oracle/SettlementOracle.sol`):** Chainlink-compatible `IAggregatorV3` adapter validating round completeness, non-zero positive answers, `MAX_STALENESS = 1 hours`, 1% pool-to-oracle price deviation, and `bondToken` pricing.

## Epoch Lifecycle, Alpha Fees & Bond Slashing

1. **Registration & Deposit:** Curator posts `requiredBond(mandate)` in `bondToken` to `CuratorBondHook.register()`. `CuratorVault.depositAndAddLiquidity()` deploys LP capital and snapshots the passive twin benchmark + persistent boundary anchors.
2. **Active Epoch:** Curator rebalances within mandate width and rebalance caps.
3. **Permissionless Settlement (`settleEpoch()`):** After `epochStart + epochLength`, anyone can settle:
   - Vault computes `alphaUsdWad = curatorDeltaUsdWad - twinDeltaUsdWad` and fetches live `bondPriceUsdWad` and `bondToken` decimals from `SettlementOracle`.
   - Vault calls `hook.recordEpochAlpha(...)` with exact balance-delta checks on both sides.
   - **Positive alpha above HWM:** Updates `cumAlpha` and `hwm`; accrues `feeUsdWad = (newCumAlpha - priorHwm) * feeBps / 10_000`, converted 50/50 into `token0`/`token1` liabilities (`claimFees()`).
   - **Negative alpha (Bond Slashing):** `PortfolioValuation.calculateSlash()` converts `|epochAlpha|` to raw `bondToken` units (rounded down), caps by `maxSlashBpsPerEpoch` and remaining `bond`, and computes `slashUsdWad` from the actual `slashAmount`. Hook deducts `curatorState.bond`, freezes the curator (`frozen = true`) if `bond < requiredBond` (blocking new liquidity/rebalances until `topUpBond()` restores it, while keeping LP `withdrawAll()` open), and transfers `slashAmount` to the Vault. Vault verifies its exact `bondToken` balance increase and credits `claimableSlashedBond` for `depositor` to claim via `claimSlashedBond()`.

## Build, Test & Demo

```bash
# Build & verify EIP-170 runtime sizes (requires optimizer + via_ir in foundry.toml)
forge build --sizes

# Run full Foundry unit & integration suite (130 tests)
forge test

# Run the end-to-end prototype demo
forge test --match-path test/integration/CuratorBondE2EDemo.t.sol -vvv

# Verify Solidity formatting
forge fmt --check src test script

# Run historical simulation (real ETH/USDT prices, simulated strategies)
cd sim
npm test
npm run simulate -- data/ethusdt-1h.csv
```

## Deployment Configuration

Copy `.env.example` to `.env` (never commit `.env` or private keys) and configure `RPC_URL`, `PRIVATE_KEY`, and `CURATOR_*` parameters for `script/00_DeployHook.s.sol` (which mines a CREATE2 salt matching `getHookPermissions()`).

## Limitations, Simulation & Security Status

- **Prototype scope:** `CuratorVault` supports one immutable `depositor`, one immutable `curator`, and one active pool position. Multi-depositor shares, share transfers, and partial withdrawals are not implemented.
- **Simulated vs. real:** `sim/` uses historical Binance ETH/USDT 1h klines with rule-based simulated strategies and an assumed CEX volume share; simulated results are not live on-chain performance.
- **Security & deployment status:** **No independent security audit has been performed**, and **no live mainnet or testnet deployment has been broadcast**. Do not deploy to mainnet without an external audit and multi-depositor hardening.

## Inherited Foundry template reference

# Uniswap v4 Hook Template

**A template for writing Uniswap v4 Hooks 🦄**

### Get Started

This template provides a starting point for writing Uniswap v4 Hooks, including a simple example and preconfigured test environment. Start by creating a new repository using the "Use this template" button at the top right of this page. Alternatively you can also click this link:

[![Use this Template](https://img.shields.io/badge/Use%20this%20Template-101010?style=for-the-badge&logo=github)](https://github.com/uniswapfoundation/v4-template/generate)

1. The example hook [Counter.sol](src/Counter.sol) demonstrates the `beforeSwap()` and `afterSwap()` hooks
2. The test template [Counter.t.sol](test/Counter.t.sol) preconfigures the v4 pool manager, test tokens, and test liquidity.

<details>
<summary>Updating to v4-template:latest</summary>

This template is actively maintained -- you can update the v4 dependencies, scripts, and helpers:

```bash
git remote add template https://github.com/uniswapfoundation/v4-template
git fetch template
git merge template/main <BRANCH> --allow-unrelated-histories
```

</details>

### Requirements

This template is designed to work with Foundry (stable). If you are using Foundry Nightly, you may encounter compatibility issues. You can update your Foundry installation to the latest stable version by running:

```
foundryup
```

To set up the project, run the following commands in your terminal to install dependencies and run the tests:

```
forge install
forge test
```

### Local Development

Other than writing unit tests (recommended!), you can only deploy & test hooks on [anvil](https://book.getfoundry.sh/anvil/) locally. Scripts are available in the `script/` directory, which can be used to deploy hooks, create pools, provide liquidity and swap tokens. The scripts support both local `anvil` environment as well as running them directly on a production network.

The generic pool, liquidity, and swap scripts are inherited template examples. They do not implement CuratorBond vault authorization or an end-to-end CuratorBond deployment.

### Executing locally with using **Anvil**:

1. Start Anvil (or fork a specific chain using anvil):

```bash
anvil
```

or

```bash
anvil --fork-url <YOUR_RPC_URL>
```

2. Execute scripts:

```bash
forge script script/00_DeployHook.s.sol \
    --rpc-url http://localhost:8545 \
    --private-key <PRIVATE_KEY> \
    --broadcast
```

### Using **RPC URLs** (actual transactions):

:::info
It is best to not store your private key even in .env or enter it directly in the command line. Instead use the `--account` flag to select your private key from your keystore.
:::

### Follow these steps if you have not stored your private key in the keystore:

<details>

1. Add your private key to the keystore:

```bash
cast wallet import <SET_A_NAME_FOR_KEY> --interactive
```

2. You will prompted to enter your private key and set a password, fill and press enter:

```
Enter private key: <YOUR_PRIVATE_KEY>
Enter keystore password: <SET_NEW_PASSWORD>
```

You should see this:

```
`<YOUR_WALLET_PRIVATE_KEY_NAME>` keystore was saved successfully. Address: <YOUR_WALLET_ADDRESS>
```

::: warning
Use `history -c` to clear your command history.
:::

</details>

1. Execute scripts:

```bash
forge script script/00_DeployHook.s.sol \
    --rpc-url <YOUR_RPC_URL> \
    --account <YOUR_WALLET_PRIVATE_KEY_NAME> \
    --sender <YOUR_WALLET_ADDRESS> \
    --broadcast
```

You will prompted to enter your wallet password, fill and press enter:

```
Enter keystore password: <YOUR_PASSWORD>
```

### Key Modifications to note:

1. Update the `token0` and `token1` addresses in the `BaseScript.sol` file to match the tokens you want to use in the network of your choice for sepolia and mainnet deployments.
2. Update the `token0Amount` and `token1Amount` in the `CreatePoolAndAddLiquidity.s.sol` file to match the amount of tokens you want to provide liquidity with.
3. Update the `token0Amount` and `token1Amount` in the `AddLiquidity.s.sol` file to match the amount of tokens you want to provide liquidity with.
4. Update the `amountIn` and `amountOutMin` in the `Swap.s.sol` file to match the amount of tokens you want to swap.

### Verifying the hook contract

```bash
forge verify-contract \
  --rpc-url <URL> \
  --chain <CHAIN_NAME_OR_ID> \
  # Generally etherscan
  --verifier <Verification_Provider> \
  # Use --etherscan-api-key <ETHERSCAN_API_KEY> if you are using etherscan
  --verifier-api-key <Verification_Provider_API_KEY> \
  --constructor-args <ABI_ENCODED_ARGS> \
  --num-of-optimizations <OPTIMIZER_RUNS> \
  <Contract_Address> \
  <path/to/Contract.sol:ContractName>
  --watch
```

### Troubleshooting

<details>

#### Permission Denied

When installing dependencies with `forge install`, Github may throw a `Permission Denied` error

Typically caused by missing Github SSH keys, and can be resolved by following the steps [here](https://docs.github.com/en/github/authenticating-to-github/connecting-to-github-with-ssh)

Or [adding the keys to your ssh-agent](https://docs.github.com/en/authentication/connecting-to-github-with-ssh/generating-a-new-ssh-key-and-adding-it-to-the-ssh-agent#adding-your-ssh-key-to-the-ssh-agent), if you have already uploaded SSH keys

#### Anvil fork test failures

Some versions of Foundry may limit contract code size to ~25kb, which could prevent local tests to fail. You can resolve this by setting the `code-size-limit` flag

```
anvil --code-size-limit 40000
```

#### Hook deployment failures

Hook deployment failures are caused by incorrect flags or incorrect salt mining

1. Verify the flags are in agreement:
   - `getHookCalls()` returns the correct flags
   - `flags` provided to `HookMiner.find(...)`
2. Verify salt mining is correct:
   - In **forge test**: the _deployer_ for: `new Hook{salt: salt}(...)` and `HookMiner.find(deployer, ...)` are the same. This will be `address(this)`. If using `vm.prank`, the deployer will be the pranking address
   - In **forge script**: the deployer must be the CREATE2 Proxy: `0x4e59b44847b379578588920cA78FbF26c0B4956C`
     - If anvil does not have the CREATE2 deployer, your foundry may be out of date. You can update it with `foundryup`

</details>

### Additional Resources

- [Uniswap v4 docs](https://docs.uniswap.org/contracts/v4/overview)
- [v4-periphery](https://github.com/uniswap/v4-periphery)
- [v4-core](https://github.com/uniswap/v4-core)
- [v4-by-example](https://v4-by-example.org)
## Historical build roadmap (design intent, not implementation evidence)

The roadmap below records intended future work. Features listed as planned here are not implemented unless explicitly listed under “Implemented today” above. Dates and event-specific instructions may be stale.

<p align="center">
  <img src="./assets/bondflux-logo.svg" alt="BondFlux" width="480">
</p>

# CuratorBond / BondFlux: Historical Build Roadmap

Prepared for Saloni, UHI11 Hookathon. Theme: Curated Liquidity.

**How to read this.** This section is a roadmap, not a status report. Follow-up plans and example pseudocode here do not imply that the functionality has been implemented or verified.

## 0. Timeline reality check

- Final submission is due **Dec 3, 2026, 11:59 PM PST**. That is **Dec 4, about 1:29 PM IST**. Aim to submit by the evening of **Dec 3 IST** to leave a full buffer.
- If you start on Nov 17, you have **16 days**, not three full weeks as I said earlier. The plan below is sized for 16 days at about 10 hours a week of program time plus extra build time.
- Progress Update 1 is due about one week in (around Nov 24) and Progress Update 2 about two weeks in (around Dec 1). Use your Project ID from the idea-form email.
- If you started earlier than Nov 17, you have more room. Move the schedule forward.

**Pass/fail items (from the guidelines):** public GitHub repo on the right branch, demo video of 5 minutes or less with no AI voice, a valid v4 hook, code written during the Hookathon, README that lists partner integrations (or says none), original work, and either tests or a frontend. Miss one and you are not judged.

**Scoring:** Original Idea 30%, Unique Execution 25%, Impact 20%, Functionality 15%, Presentation 10%.

## 1. Links to open first

**Seen in your own documents or verified by search**

- Program LMS: https://learn.atrium.academy
- Hookathon guidelines and judging: https://learn.atrium.academy/course/4b6c25df-f4c8-4b92-ab38-a930284d237e/hookathon/guidelines-and-process
- Hookathon background and incentives: https://learn.atrium.academy/course/4b6c25df-f4c8-4b92-ab38-a930284d237e/hookathon/background-and-incentives
- Hooks Directory (past hooks): https://hooks.atrium.academy
- Request for Hooks (Uniswap, Unichain, Chainlink, Brevis ideas): https://rfh.atrium.academy/
- Final submission form: https://tally.so/r/mVNEAE
- Project update form: https://tally.so/r/m6lP9e
- Uniswap Foundation v4 hook template (Foundry): https://github.com/uniswapfoundation/v4-template
- StateLibrary reference (position and fee-growth getters): https://docs.uniswap.org/contracts/v4/reference/core/libraries/StateLibrary
- Calculate LP fees guide: https://docs.uniswap.org/contracts/v4/guides/calculate-lp-fees
- DualPool deep dive (vault-managed hook design to study): https://blog.uniswap.org/dualpool-hook-is-now-live
- Arrakis docs (how an existing curator vault is structured): https://docs.arrakis.finance/print.html
- Hook security deep dive (Cyfrin): https://www.cyfrin.io/blog/uniswap-v4-hooks-security-deep-dive
- Hook attack patterns (Zealynx): https://www.zealynx.io/research/protocol-deep-dives/uniswap-v4-hook-attacks
- Awesome Uniswap Hooks: https://github.com/fewwwww/awesome-uniswap-hooks

**From memory, [unverified], confirm they open**

- Foundry book: https://book.getfoundry.sh
- Solidity by Example: https://solidity-by-example.org
- The Uniswap V3 Book: https://uniswapv3book.com
- Uniswap v4-core: https://github.com/Uniswap/v4-core
- Uniswap v4-periphery: https://github.com/Uniswap/v4-periphery
- OpenZeppelin Uniswap hooks library: https://github.com/OpenZeppelin/uniswap-hooks
- Chainlink Data Feeds docs: https://docs.chain.link/data-feeds
- Dune (historical on-chain data): https://dune.com

## 2. Phase 0: Setup (Nov 17 to 18)

1. Submit the idea form (due Nov 16, 11:59 PM PST, which is Nov 17 about 1:29 PM IST). Save the **Project ID** from the email in two places.
2. Install Foundry: follow the Foundry book, then run `foundryup`. The v4 template says to use **stable** Foundry, not nightly.
3. Create your repo from the template: open the v4-template link, click "Use this template", name it `BondFlux`, make it **public** from day one.
4. Run `forge install` then `forge test`. Done when the template's Counter tests pass on your machine.
5. Post your idea in the Discord #hook-ideas channel and ask for feedback. Also look at #form-a-team if you want a Solidity-strong teammate.
6. Open the Hooks Directory GitHub export (the link is in the directory page intro), search for "curator", "bond", "slash", "benchmark", "performance fee", and note anything close. This is your originality check.

## 3. Phase 1: Learn the minimum (Nov 17 to 20, alongside Phase 0)

You do not need everything. You need exactly these:

1. Solidity basics: structs, mappings, modifiers, events, errors. Use Solidity by Example. If you come from Rust or Anchor, the main differences are storage, `msg.sender`, and no ownership model.
2. The hook lifecycle: which callbacks exist and how the hook address encodes them. Read the Cyfrin security deep dive and the template's `Counter.sol`.
3. Concentrated liquidity basics: ticks, `sqrtPriceX96`, liquidity, fee growth. Use the V3 Book chapters on ticks and fees.
4. How fees are tracked per position in v4: read the Calculate LP fees guide and the StateLibrary reference. You will use `getFeeGrowthInside` and `getPositionInfo`.
5. The LMS workshops (Tuesdays and Thursdays, 11:00 AM ET, about 9:30 PM IST). Attend or watch the recordings. They are the closest thing to the judges' expectations.

**Done when:** you can explain, in your own words, how a position's fees are computed from fee-growth values.

## 4. Scope: what to build first, what to cut

**Tier 1, must ship (this is your submission):**

- A curator registry with a posted bond.
- A mandate the hook enforces on liquidity changes.
- A passive twin recorded when a position is opened.
- An epoch settlement that compares the curator's result to the twin.
- Alpha-only fee accounting with a high-water mark.
- Bond slashing on underperformance.
- Foundry tests for every rule above.

**Tier 2, add if Tier 1 is solid by Dec 1:**

- Fee vesting with clawback.
- Circuit breaker that freezes a failing curator.
- Chainlink price feed valuation (mock feed in tests).

**Tier 3, only if you somehow have time:**

- A small frontend.
- Scoring real historical LPs from on-chain events.
- A Brevis integration. I have not read Brevis's docs and it adds real risk.

**Cut order if you fall behind:** circuit breaker first, then vesting, then Chainlink (use a time-weighted pool price instead), then the frontend. Never cut tests, the README, or the video.

## 5. Phase 2: Core hook (Nov 19 to 25)

### Design decisions to make on day one of this phase

**Who owns positions.** If users add liquidity through Uniswap's PositionManager, the position owner seen by the pool is the PositionManager and the position is identified by a salt (the token id). That makes it hard for your hook to know who the real LP is. The simpler design for a hackathon: build a small **CuratorVault** contract that adds and removes liquidity on the PoolManager itself, issues simple shares to depositors, and is the only address the hook accepts for managed positions. Confirm this choice with the Discord or office hours before you commit.

**What the twin is.** When a deposit opens, the hook records a twin: the same capital, placed in a fixed default range around the entry price, never rebalanced. The twin is bookkeeping only, not a real position.

**Technical risk number one: twin fees.** The plan is to compute the twin's fees from `getFeeGrowthInside(poolId, tickLower, tickUpper)` at the start and end of the epoch. That reads tick data. If nobody has ever had liquidity at those ticks, the stored values may not be meaningful, and the result could be wrong. Test this on day one of the phase. If it fails, options are (a) pick the twin range from ticks that already have liquidity, or (b) open a tiny real anchor position at the twin range to initialize the ticks. Ask in Discord which they would pick.

### Steps

1. **Data structures.** Sketch these (not compiled):

```solidity
struct Mandate { int24 maxRangeWidthTicks; uint8 maxRebalancesPerEpoch; uint256 bondBps; }
struct Curator { uint256 bond; uint256 hwm; uint32 rebalancesThisEpoch; bool frozen; }
struct Twin { int24 tickLower; int24 tickUpper; uint128 liquidity; uint256 feeGrowth0Start; uint256 feeGrowth1Start; uint256 valueAtStart; }
struct Epoch { uint64 start; uint64 end; bool settled; }
```

2. **Curator registration.** A function that takes a bond and a mandate. Bond required scales with risk: wider allowed ranges and more rebalances need a bigger bond. Start with a simple formula such as `base + k * maxRebalances * rangeWidth`. Tune it later. Tests: cannot register without the bond, cannot register a mandate that is too loose.
3. **Hook permission flags.** You will need at least before and after add liquidity and before and after remove liquidity. Use the template's `HookMiner` to find a valid hook address. A mismatch between declared flags and the mined address is the most common deployment failure listed in the template troubleshooting.
4. **beforeAddLiquidity and beforeRemoveLiquidity.** The current hook checks the registered vault, pool, range width, and rebalance cap. A remove and add are one logical rebalance only when they use the same position salt; remove-only and add-only operations consume the limit.
5. **afterAddLiquidity.** Create the twin record: range, liquidity from the deposit, fee-growth start values, and starting value.
6. **Tests for this phase.** Happy path, each revert case, and a test that a non-registered address cannot manage the pool.

**Done when:** you can open a managed position, see the twin recorded, and every mandate violation reverts.

## 6. Phase 3: Settlement and fees (Nov 26 to Dec 1)

1. **Epochs.** Fixed length in seconds. A public `settle()` that anyone can call after the epoch ends. Deposits and withdrawals only count at epoch boundaries, so nobody can join right before settlement to grab a fee.
2. **Valuing both sides in one unit.** Convert token amounts to token1 (or one chosen unit). For the vault, read its current liquidity and range. For the twin, convert its liquidity to amounts at the current price. Use the helper in v4-periphery that maps liquidity and price to amounts **[unverified, check the exact name]**.
3. **Which price to use.** Do not use the instantaneous pool price alone, because it can be pushed within one block. Preferred: a Chainlink feed. Fallback: the hook records its own time-weighted price in `afterSwap` and settlement uses that.
4. **Alpha.** `alpha = vaultValue - twinValue`. Both include fees earned. Because the twin is a normal LP position, impermanent loss counts against both, so the curator is measured against the right baseline.
5. **Fee with high-water mark.** If alpha is above the stored high-water mark, the curator earns a fee on the increase only. Then update the mark. Cap the fee at a sensible percentage.
6. **Slashing.** If alpha is negative, slash a fraction of the bond, capped at the shortfall and at a fixed share of the bond per epoch. Pay it to depositors pro rata.
7. **Tests.** Skilled curator earns a fee. Reckless curator gets slashed. Passive curator earns and loses nothing. Fee is not paid twice for the same gain. Depositor joining at the last second gets no benefit.

**Done when:** a scripted three-curator scenario produces the right fee and slash amounts in a Foundry test.

## 7. Phase 4: Safety layer (Dec 1 to 3, only if Tier 1 is green)

1. **Price-manipulation test.** Write a test where an attacker moves the pool price just before `settle()`. Show the settlement result does not change materially because it uses the feed or the time-weighted price. This test is worth showing in the video.
2. **Fee vesting.** Earned fees go into a queue that releases over several epochs and can be reduced by later underperformance. Lock the bond until the vesting window ends.
3. **Circuit breaker.** If the vault is more than a set percentage below its twin at a rebalance, set `frozen = true` and block further rebalancing.
4. **Read the security material** from section 1 and check your hook against the known patterns: reentrancy, rounding errors, unhandled reverts, and permission checks on every external function. Rounding is how Bunni was attacked, so write rounding-edge tests.

## 8. Phase 5: Evidence, README, video (Dec 1 to 3)

**Evidence.** The winners showed numbers from real data. Do the honest version:

1. Download a real historical price and volume series for one pair (a CSV from a data source such as Dune **[unverified]**).
2. In TypeScript (your strength), simulate a passive LP, a skilled rule-based curator, and a reckless one against that series. Output the alpha for each.
3. Compute one headline figure: **the share of curator fees that would have been charged without beating the passive twin** under a flat-fee model. Report whatever number you get.
4. State clearly in the README and video that the curators are simulated and the price history is real. Do not present simulated results as real curator performance.

**README must include:** the problem, the one-line mechanism, an architecture diagram, how to run tests, the results table, a partner integrations section (list only what you actually built, or say "No partner integrations"), and a limitations section.

**Limitations to state honestly:** a capped bond compensates but cannot cover very large losses; a slashed curator can start a new address; the passive twin is one baseline among several; results come from simulation.

**Demo video (5 minutes or less, your own voice, no AI voice):**

- 0:00 to 0:45: the problem (LPs cannot verify managers, managers risk nothing).
- 0:45 to 1:45: the mechanism in one picture (twin, alpha-only fee, bond, mandate).
- 1:45 to 3:30: live walk through the tests: skilled, reckless, passive curators, and the manipulation test.
- 3:30 to 4:30: your results and how this differs from existing hooks. Name HYDRA, Hindsight, am-AMM, and IL Shield and say what yours does differently.
- 4:30 to 5:00: limitations and next steps.

Practice once, record in one or two takes, upload to YouTube or Loom, and check the link opens in a private window.

## 9. Submission checklist (Dec 3)

- Repo is public, correct branch, README done
- Tests pass from a clean clone
- Demo video link opens for anyone and is 5 minutes or less
- Project ID ready
- Final form: submission type "Uniswap Hook Incubator (UHI)", cohort UHI11, theme selected
- Partners ticked only if actually integrated
- Submitted before Dec 3, 11:59 PM PST (Dec 4, about 1:29 PM IST)

## 10. Weekly rhythm

- Nov 17 to 20: Phases 0 and 1.
- Nov 21 to 25: Phase 2. **Submit Progress Update 1.**
- Nov 26 to Dec 1: Phase 3. **Submit Progress Update 2.**
- Dec 1 to 3: Phase 4 if Tier 1 is green, and Phase 5 regardless.
- Ask for help early in Discord and at office hours. Uniswap engineers sometimes attend.

## 11. Risks and honest unknowns

- **Solidity level.** If Solidity is new for you, this plan is tight. Tell me and I will shrink Tier 1.
- **Twin fee calculation** (section 5). Test it first.
- **Originality is unconfirmed** until the full directory search is done.
- **Results may be small or unflattering.** Report them honestly anyway.
- **No plan guarantees a prize.** Judges and other submissions are outside your control.
