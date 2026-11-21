import test from "node:test";
import assert from "node:assert/strict";
import { makeRange, rangeValueUsd } from "../src/liquidity.js";

test("makeRange creates a symmetric percentage band", () => {
  const [low, high] = makeRange(2000, 10);
  assert.equal(low, 1800);
  assert.equal(high, 2200);
});

test("rangeValueUsd remains finite at and outside range bounds", () => {
  for (const price of [1500, 1800, 2000, 2200, 2500]) {
    const [low, high] = makeRange(2000, 10);
    assert.ok(Number.isFinite(rangeValueUsd(100_000, 2000, price, low, high)));
    assert.ok(rangeValueUsd(100_000, 2000, price, low, high) >= 0);
  }
});

test("range value at entry is close to the principal", () => {
  const [low, high] = makeRange(2000, 20);
  const value = rangeValueUsd(100_000, 2000, 2000, low, high);
  assert.ok(Math.abs(value - 100_000) < 1);
});
