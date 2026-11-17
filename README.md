<p align="center">
  <img src="./assets/curatorbond-logo.svg" alt="CuratorBond" width="760">
</p>

# CuratorBond: Build Roadmap (Nov 17 to Dec 3, 2026)

Prepared for Saloni, UHI11 Hookathon. Theme: Curated Liquidity.

**How to read this.** Follow the phases in order. Each step says what to do, how to know it is done, and where to look. Items marked **[unverified]** are links or function names I could not check, so confirm them before relying on them. Nothing in this plan has been compiled or tested.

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
3. Create your repo from the template: open the v4-template link, click "Use this template", name it `curatorbond`, make it **public** from day one.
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
4. **beforeAddLiquidity and beforeRemoveLiquidity.** Reject calls that do not come from a registered vault, break the max range width, or exceed the rebalance limit. Revert with clear custom errors.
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
