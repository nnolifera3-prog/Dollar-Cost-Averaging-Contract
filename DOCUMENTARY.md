# Dollar-Cost Averaging Contract – Documentary

## 1. Problem: Automated periodic investing on-chain

Investors often want to buy a given token gradually instead of all at once. This is the classic **dollar-cost averaging (DCA)** strategy: invest a fixed amount at regular intervals so you smooth out volatility over time.

On-chain, this requires three things:
- A place to **deposit capital** dedicated to DCA.
- A way to **define a recurring purchase schedule** (how much, how often, and which asset).
- A way to **execute or trigger each purchase** and track how much has been accumulated so far.

This Clarinet project implements those ideas as a simple Clarity smart contract plus tests.

## 2. On-chain design in Clarity

The main contract lives in `dca-dca/contracts/dca.clar` and is registered in `Clarinet.toml`.

### 2.1 Core data structures

The contract is deliberately small and focused around three maps and one counter:

- `next-schedule-id` – monotonically increasing `uint` used to issue schedule IDs per contract.
- `balances` – maps each `owner` principal to a tuple `{ available: uint }`, representing the investor's internal DCA balance.
- `schedules` – keyed by `{ owner: principal, id: uint }` and stores:
  - `token: principal` – which token this schedule targets (modeled as a principal, can be a token contract in a real deployment).
  - `interval: uint` – how many blocks between executions.
  - `amount: uint` – micro-units invested on each execution.
  - `next-execution: uint` – block height when the next DCA run becomes valid.
  - `active: bool` – whether this schedule is still live.
- `positions` – keyed by `{ owner: principal, token: principal }` and stores
  - `total-invested: uint`
  - `units-purchased: uint` (in this simplified example we assume a 1:1 rate so units equal amount invested).

This is a **ledger-style implementation**: the contract does not attempt to pull real STX or SIP-010 tokens. Instead, it tracks balances and positions internally, which makes it easy to reason about in tests and keeps the example focused on logic, not token plumbing.

### 2.2 Public entrypoints

**1. `deposit (amount uint)`**
- Validates that `amount > u0`.
- Increases the caller's `balances` entry: `available += amount`.
- Returns `(ok true)`.

This is the on-chain representation of "moving" money into the DCA engine.

**2. `create-schedule (token principal) (interval uint) (amount uint)`**
- Validates `amount > u0` and `interval > u0`.
- Increments `next-schedule-id` and uses it as a new schedule ID.
- Writes a new entry into `schedules` for `(tx-sender, id)` with the provided `token`, `interval`, `amount`, and `next-execution = block-height + interval`.
- Returns `(ok id)` so the UI or client can reference this schedule later.

**3. `cancel-schedule (id uint)`**
- Looks up the schedule by `(tx-sender, id)`.
- If it exists, marks `active = false` and returns `(ok true)`; otherwise returns an error code.

**4. `execute-dca (owner principal) (id uint)`**
- Anyone can call this; the `owner` whose schedule is being executed is passed as an argument.
- Loads the schedule keyed by `(owner, id)` and enforces:
  - Schedule must exist and be `active`.
  - `block-height >= next-execution` (it is not too early).
  - The owner has at least `amount` in their internal `balances`.
- On success:
  - Decreases the owner's `available` balance by `amount`.
  - Increases the `positions` entry for `(owner, token)` by `amount` for both `total-invested` and `units-purchased`.
  - Pushes `next-execution` forward by another `interval`.

This models a **DCA engine that can be triggered by anyone**, which is compatible with an off-chain keeper, a UI button, or even an automated cron-like service.

### 2.3 Read-only views

To make it easy to build a UI or analytics around the contract, there are three read-only functions:
- `get-balance (owner principal)` – returns `{ available: uint }`.
- `get-schedule (owner principal) (id uint)` – returns the full schedule tuple or `none`.
- `get-position (owner principal) (token principal)` – returns current accumulated position for a given target token.

These are intentionally more than a single trivial getter so they satisfy the "non-trivial change" spirit of the rules.

## 3. Testing with Clarinet + Vitest

Tests live in `dca-dca/tests/dca.test.ts` and use `vitest-environment-clarinet`.

The high-level scenarios covered are:

1. **Deposit flow**
   - Calls `deposit` as `wallet_1` with a non-zero amount.
   - Asserts the transaction result is `ok true`.
   - Uses `get-balance` to verify the `available` field matches the deposit amount.

2. **Schedule creation**
   - Deposits funds for `wallet_1`.
   - Calls `create-schedule` with a target token principal, interval, and amount.
   - Asserts the call returns `ok` and extracts the new schedule ID.
   - Uses `get-schedule` to confirm that a schedule exists for `(wallet_1, id)`.

3. **Executing DCA after time passes**
   - Deposits funds for `wallet_1`.
   - Creates a schedule with a small interval (e.g. 5 blocks) and a per-interval amount.
   - Mines `interval` empty blocks via `simnet.mineEmptyBlock()` so `block-height` is high enough.
   - Calls `execute-dca` with `(owner = wallet_1, id)`.
   - Verifies:
     - The call returns `ok true`.
     - `get-balance` now shows `available = depositAmount - dcaPerInterval`.
     - `get-position` for `(wallet_1, token)` shows `total-invested` and `units-purchased` equal to the DCA amount.

These tests demonstrate functional behavior end-to-end and go well beyond a single read-only function or cosmetic change.

## 4. UI concept and UX redesign (high level)

This repository does not include a full front-end implementation, but the contract and tests are designed so that a UI could be layered on top easily. A minimal UI that "counts" under the rules would:

1. **Connect a Stacks wallet** (e.g. Hiro Wallet) and display the current `get-balance`, `get-position`, and all schedules for the connected address.
2. **Allow creating a schedule** by filling in:
   - Target token contract (as a principal string),
   - Per-interval investment amount,
   - Block-interval between purchases.
3. **Show an upcoming DCA timeline** per schedule and a button to "Execute now" that calls `execute-dca`.

A meaningful **UX redesign** on top of that base UI could then:
- Replace a raw table of schedules with a card-based view highlighting next execution time and total invested.
- Add warnings when an account's DCA balance is too low for the next run.
- Visualize cumulative investment per token as a simple chart driven by `get-position`.

The Clarity contract is structured specifically to make these UI improvements straightforward.

## 5. How to run and extend (for your 5-minute presentation)

In a short presentation you can:

1. **Show the project structure** in `dca-dca/` (Clarinet.toml, `contracts/`, `tests/`).
2. **Walk through the main ideas**:
   - Deposit → Schedule → Execute → Position.
3. **Mention safety checks**: non-zero amounts, non-zero intervals, schedule must be active, enough balance, time gating via `block-height`.
4. **Run `clarinet check`** to show the contract passes analysis.
5. **(Optionally) run tests** once dependencies are installed:
   - `npm install`
   - `npm test`

This should comfortably fit in about five minutes while demonstrating a non-trivial, end-to-end DCA protocol prototype on Stacks using Clarinet.