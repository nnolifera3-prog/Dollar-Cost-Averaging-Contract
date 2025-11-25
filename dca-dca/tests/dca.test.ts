import { describe, it, expect } from "vitest";
import { Cl } from "@stacks/transactions";

// `simnet` is provided globally by vitest-environment-clarinet
const accounts = simnet.getAccounts();
const deployer = accounts.get("deployer")!;
const wallet1 = accounts.get("wallet_1")!;

describe("Dollar-Cost Averaging contract", () => {
  it("allows users to deposit and tracks balances", () => {
    const depositAmount = 100_000_000; // 100 STX in micro-STX for example

    const receipt = simnet.callPublicFn(
      "dca",
      "deposit",
      [Cl.uint(depositAmount)],
      wallet1
    );

    expect(receipt.result).toBeOk(Cl.bool(true));

    const balance = simnet.callReadOnlyFn(
      "dca",
      "get-balance",
      [Cl.standardPrincipal(wallet1.address)],
      wallet1
    );

    expect(balance.result).toBeOk(
      Cl.tuple({
        available: Cl.uint(depositAmount),
      })
    );
  });

  it("lets an investor create a DCA schedule", () => {
    const depositAmount = 1_000_000;
    const dcaPerInterval = 200_000;
    const interval = 10; // in blocks

    simnet.callPublicFn(
      "dca",
      "deposit",
      [Cl.uint(depositAmount)],
      wallet1
    );

    const create = simnet.callPublicFn(
      "dca",
      "create-schedule",
      [
        Cl.standardPrincipal(deployer.address), // pretend this is the target token principal
        Cl.uint(interval),
        Cl.uint(dcaPerInterval),
      ],
      wallet1
    );

    expect(create.result).toBeOk();

    const scheduleId = Number(Cl.parse(create.result));

    const schedule = simnet.callReadOnlyFn(
      "dca",
      "get-schedule",
      [Cl.standardPrincipal(wallet1.address), Cl.uint(scheduleId)],
      wallet1
    );

    expect(schedule.result).toBeSome();
  });

  it("executes DCA after enough blocks and updates balances and position", () => {
    const depositAmount = 1_000_000;
    const dcaPerInterval = 250_000;
    const interval = 5;

    // fresh deposit
    simnet.callPublicFn(
      "dca",
      "deposit",
      [Cl.uint(depositAmount)],
      wallet1
    );

    const create = simnet.callPublicFn(
      "dca",
      "create-schedule",
      [
        Cl.standardPrincipal(deployer.address),
        Cl.uint(interval),
        Cl.uint(dcaPerInterval),
      ],
      wallet1
    );

    expect(create.result).toBeOk();
    const scheduleId = Number(Cl.parse(create.result));

    // Mine enough blocks so that block-height >= next-execution
    for (let i = 0; i < interval; i++) {
      simnet.mineEmptyBlock();
    }

    const exec = simnet.callPublicFn(
      "dca",
      "execute-dca",
      [Cl.standardPrincipal(wallet1.address), Cl.uint(scheduleId)],
      wallet1
    );

    expect(exec.result).toBeOk(Cl.bool(true));

    const balance = simnet.callReadOnlyFn(
      "dca",
      "get-balance",
      [Cl.standardPrincipal(wallet1.address)],
      wallet1
    );

    expect(balance.result).toBeOk(
      Cl.tuple({
        available: Cl.uint(depositAmount - dcaPerInterval),
      })
    );

    const position = simnet.callReadOnlyFn(
      "dca",
      "get-position",
      [
        Cl.standardPrincipal(wallet1.address),
        Cl.standardPrincipal(deployer.address),
      ],
      wallet1
    );

    expect(position.result).toBeOk(
      Cl.tuple({
        total-invested: Cl.uint(dcaPerInterval),
        // in this simple example, we model 1:1 STX -> token units
        units-purchased: Cl.uint(dcaPerInterval),
      })
    );
  });
});
