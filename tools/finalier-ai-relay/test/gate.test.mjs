// Credit gate: order, each rule, "a refusal costs nothing", "charged only on success".
import assert from "node:assert/strict";
import test from "node:test";
import { FEATURE_LIMITS, GATE_ORDER, RELAY_RATE, capMaxTokens, dayKey, monthKey, openGate } from "../src/ai-gate.js";
import { CUE_A, FEATURE, MONTH_CAP_USD, NOW, fakeBedrock, makeWorld, toolAnswer, validBody } from "../support/helpers.mjs";

const LIMITS = FEATURE_LIMITS[FEATURE];
const MINUTE = Math.floor(NOW / 60_000);
const REFUSING = GATE_ORDER.slice(0, 6); // max_tokens clamps, it never refuses
const EXPECTED = {
  entitlement: [403, "not_entitled"], month_budget: [503, "budget_paused"], daily_limit: [429, "quota_exceeded"],
  per_minute: [429, "rate_limited"], concurrent: [429, "rate_limited"], input_size: [413, "input_too_large"],
};

/** Puts the world into the state that breaks exactly one rule. */
const VIOLATE = {
  entitlement: (w) => w.store.setEntitlement(w.device.keyId, NOW),
  month_budget: (w) => w.store.addSpend(monthKey(NOW), MONTH_CAP_USD * 1_000_000),
  daily_limit: async (w) => { for (let i = 0; i < LIMITS.dailyRequests; i++) await w.store.chargeDaily(w.device.keyId, FEATURE, dayKey(NOW)); },
  per_minute: async (w) => { for (let i = 0; i < LIMITS.perMinute; i++) await w.store.countMinute(w.device.keyId, FEATURE, MINUTE, LIMITS.perMinute); },
  concurrent: (w) => w.store.claimLock(w.device.keyId, FEATURE, NOW, RELAY_RATE.lockMs),
  input_size: (w) => { w.inputCharacters = LIMITS.maxInputCharacters + 1; },
};

async function gateOf(w) {
  return openGate({
    store: w.store, now: w.now, keyId: w.device.keyId, device: await w.store.getDevice(w.device.keyId), feature: FEATURE,
    monthCapUsd: MONTH_CAP_USD, inputCharacters: w.inputCharacters ?? 100, requestedMaxTokens: null,
  });
}

/** A request body whose text is `count` characters, split into cues that each fit the per-cue limit. */
function bodyOfCharacters(count) {
  const cues = [];
  for (let left = count, i = 0; left > 0; left -= 2_000, i++) {
    cues.push({ id: `${CUE_A.slice(0, 32)}${String(1000 + i)}`, text: "가".repeat(Math.min(2_000, left)) });
  }
  return validBody({ glossary: [], cues });
}

test("the gate order is the one the design fixes", () => {
  assert.deepEqual([...GATE_ORDER], ["entitlement", "month_budget", "daily_limit", "per_minute", "concurrent", "input_size", "max_tokens"]);
});

test("a clean request passes the gate and holds the in-flight lock until released", async () => {
  const w = await makeWorld();
  const gate = await gateOf(w);
  assert.equal(gate.refusal, undefined);
  assert.equal(gate.maxTokens, LIMITS.maxOutputTokens);
  assert.equal(w.d1.count("locks"), 1);
  await gate.release();
  assert.equal(w.d1.count("locks"), 0);
});

for (const rule of REFUSING) {
  test(`rule ${rule}: broken alone, it refuses with its own status and code`, async () => {
    const w = await makeWorld();
    await VIOLATE[rule](w);
    const { refusal } = await gateOf(w);
    assert.equal(refusal?.rule, rule);
    assert.deepEqual([refusal.status, refusal.code], EXPECTED[rule]);
  });
}

// Every pair: when two rules are broken at once, the earlier one in GATE_ORDER answers.
for (let i = 0; i < REFUSING.length; i++) {
  for (let j = i + 1; j < REFUSING.length; j++) {
    test(`order: ${REFUSING[i]} is checked before ${REFUSING[j]}`, async () => {
      const w = await makeWorld();
      await VIOLATE[REFUSING[j]](w);
      await VIOLATE[REFUSING[i]](w);
      assert.equal((await gateOf(w)).refusal?.rule, REFUSING[i]);
    });
  }
}

test("a refusal costs nothing: no model call, no spend, no daily charge, and later rules are not touched", async () => {
  for (const rule of REFUSING) {
    const w = await makeWorld();
    await VIOLATE[rule](w);
    const before = { spend: w.d1.sum("spend", "micros"), daily: w.d1.sum("daily_counts", "count"), minute: w.d1.sum("minute_counts", "count"), locks: w.d1.count("locks") };
    const response = await w.check(rule === "input_size" ? bodyOfCharacters(LIMITS.maxInputCharacters + 1) : validBody());
    const body = await response.json();
    assert.deepEqual([response.status, body.code, body.rule], [...EXPECTED[rule], rule], rule);
    assert.equal(body.fallback, "on_device");
    assert.equal(w.bedrock.calls.length, 0, `${rule}: the model is not called`);
    assert.equal(w.d1.sum("spend", "micros"), before.spend, `${rule}: no spend`);
    assert.equal(w.d1.sum("daily_counts", "count"), before.daily, `${rule}: no daily charge`);
    const reachedMinute = GATE_ORDER.indexOf(rule) > GATE_ORDER.indexOf("per_minute");
    assert.equal(w.d1.sum("minute_counts", "count"), before.minute + (reachedMinute ? 1 : 0), `${rule}: minute counter`);
    // Another request's lock is never released by a refusal; this request's own lock never outlives it.
    assert.equal(w.d1.count("locks"), before.locks, `${rule}: lock`);
  }
});

test("refusals that should wait carry Retry-After; budget and daily point at the next UTC day", async () => {
  const untilTomorrow = String(86_400 - (3 * 3_600 + 20));
  for (const [rule, expected] of [["month_budget", untilTomorrow], ["daily_limit", untilTomorrow], ["per_minute", "40"], ["concurrent", "5"]]) {
    const w = await makeWorld();
    await VIOLATE[rule](w);
    assert.equal((await w.check()).headers.get("retry-after"), expected, rule);
  }
});

test("entitlement: an expired or missing subscription is refused, a live one passes", async () => {
  const never = await makeWorld({ entitled: false });
  assert.equal((await never.check()).status, 403);
  const live = await makeWorld();
  await live.store.setEntitlement(live.device.keyId, NOW + 1);
  assert.equal((await live.check()).status, 200);
});

test("month budget: one micro-dollar under the cap passes, at the cap it pauses, and an unusable cap pauses", async () => {
  const under = await makeWorld();
  await under.store.addSpend(monthKey(NOW), MONTH_CAP_USD * 1_000_000 - 1);
  assert.equal((await under.check()).status, 200);
  const at = await makeWorld();
  await at.store.addSpend(monthKey(NOW), MONTH_CAP_USD * 1_000_000);
  assert.equal((await at.check()).status, 503);
  const lastMonth = await makeWorld();
  await lastMonth.store.addSpend("2026-10", MONTH_CAP_USD * 1_000_000);
  assert.equal((await lastMonth.check()).status, 200, "last month's spend does not pause this month");
  const w = await makeWorld();
  for (const monthCapUsd of [0, -1, Number.NaN]) {
    const gate = await openGate({ store: w.store, now: NOW, keyId: w.device.keyId, device: await w.store.getDevice(w.device.keyId), feature: FEATURE, monthCapUsd, inputCharacters: 1 });
    assert.equal(gate.refusal?.rule, "month_budget");
  }
});

test("daily limit: the 60th call of the day passes, the 61st is refused, the next day is free again", async () => {
  const w = await makeWorld();
  for (let i = 0; i < LIMITS.dailyRequests - 1; i++) await w.store.chargeDaily(w.device.keyId, FEATURE, dayKey(NOW));
  assert.equal((await w.check()).status, 200);
  w.now += 61_000;
  const refused = await w.check();
  assert.deepEqual([refused.status, (await refused.json()).rule], [429, "daily_limit"]);
  w.now += 86_400_000;
  await w.store.setEntitlement(w.device.keyId, w.now + 1_000);
  assert.equal((await w.check()).status, 200);
});

test("per minute: six calls pass, the seventh is refused, the next minute opens again", async () => {
  const w = await makeWorld();
  for (let i = 0; i < 6; i++) assert.equal((await w.check()).status, 200, `call ${i + 1}`);
  const seventh = await w.check();
  assert.deepEqual([seventh.status, (await seventh.json()).rule], [429, "per_minute"]);
  assert.equal(w.bedrock.calls.length, 6);
  w.now += 60_000;
  assert.equal((await w.check()).status, 200);
});

test("one in flight: a second call during the first is refused; the lock is freed after it and expires by itself", async () => {
  let w;
  let inner;
  const bedrock = fakeBedrock(async () => {
    inner ??= await w.check(); // arrives while the first call is still at the model
    return new Response(JSON.stringify(toolAnswer([])), { status: 200 });
  });
  w = await makeWorld({ bedrock });
  assert.equal((await w.check()).status, 200);
  assert.deepEqual([inner.status, (await inner.json()).rule], [429, "concurrent"]);
  assert.equal(bedrock.calls.length, 1, "the refused call never reached the model");
  assert.equal((await w.check()).status, 200, "released after the first call");

  const stuck = await makeWorld();
  await stuck.store.claimLock(stuck.device.keyId, FEATURE, NOW, RELAY_RATE.lockMs);
  stuck.now += RELAY_RATE.lockMs - 1;
  assert.equal((await stuck.check()).status, 429);
  stuck.now += 60_001;
  assert.equal((await stuck.check()).status, 200, "a dead holder's lock expires");
});

test("input size: 12,000 characters pass, 12,001 are refused before the model", async () => {
  const w = await makeWorld();
  assert.equal((await w.check(bodyOfCharacters(LIMITS.maxInputCharacters))).status, 200);
  const over = await w.check(bodyOfCharacters(LIMITS.maxInputCharacters + 1));
  assert.deepEqual([over.status, (await over.json()).rule], [413, "input_size"]);
  assert.equal(w.bedrock.calls.length, 1);
});

test("output cap: maxTokens can be lowered by config but never raised above the feature cap", async () => {
  assert.equal(capMaxTokens(100_000, 1_500), 1_500);
  assert.equal(capMaxTokens(200, 1_500), 200);
  for (const unusable of [null, undefined, 0, -5, 1.5, Number.NaN]) assert.equal(capMaxTokens(unusable, 1_500), 1_500);
  for (const [setting, expected] of [["100000", LIMITS.maxOutputTokens], ["200", 200], [undefined, LIMITS.maxOutputTokens]]) {
    const w = await makeWorld({ env: setting ? { MAX_OUTPUT_TOKENS: setting } : {} });
    assert.equal((await w.check()).status, 200);
    assert.equal(w.bedrock.calls[0].body.inferenceConfig.maxTokens, expected, `MAX_OUTPUT_TOKENS=${setting}`);
  }
});

test("usage is charged only on success", async () => {
  const ok = await makeWorld();
  const response = await ok.check();
  assert.equal(response.status, 200);
  assert.equal(await ok.store.dailyCount(ok.device.keyId, FEATURE, dayKey(NOW)), 1);
  // 120 input + 40 output tokens at the pinned Nova Lite price = 7.2 + 9.6 micro-dollars
  assert.deepEqual(await ok.store.monthSpend(monthKey(NOW)), { micros: 17, unknown: 0 });
  assert.deepEqual((await response.json()).quota, { day: "2026-11-30", dailyUsed: 1, dailyRequests: 60, perMinute: 6, maxInputCharacters: 12_000 });

  for (const [upstream, status, code] of [[500, 502, "upstream"], [403, 502, "upstream_denied"], [429, 429, "upstream_throttled"]]) {
    const w = await makeWorld({ bedrock: fakeBedrock(() => new Response("{\"message\":\"secret upstream text\"}", { status: upstream })) });
    const failed = await w.check();
    const text = await failed.text();
    assert.deepEqual([failed.status, JSON.parse(text).code], [status, code]);
    assert.equal(text.includes("secret upstream text"), false, "the upstream body is not passed on");
    assert.equal(await w.store.dailyCount(w.device.keyId, FEATURE, dayKey(NOW)), 0, `${upstream}: no daily charge`);
    assert.equal(w.d1.sum("spend", "micros"), 0, `${upstream}: no spend`);
    assert.equal(w.d1.count("locks"), 0, `${upstream}: lock released`);
  }

  const offline = await makeWorld({ bedrock: fakeBedrock(() => { throw new Error("dns"); }) });
  assert.equal((await offline.check()).status, 502);
  assert.equal(offline.d1.sum("daily_counts", "count") + offline.d1.sum("spend", "micros"), 0);
});

test("an answer that cannot be used is not charged to the device, but its billed tokens count against the budget", async () => {
  const garbage = { output: { message: { role: "assistant", content: [{ text: "I cannot help with that." }] } }, stopReason: "end_turn", usage: { inputTokens: 120, outputTokens: 40 } };
  const w = await makeWorld({ bedrock: fakeBedrock(garbage) });
  const response = await w.check();
  assert.deepEqual([response.status, (await response.json()).code], [422, "model_output_invalid"]);
  assert.equal(await w.store.dailyCount(w.device.keyId, FEATURE, dayKey(NOW)), 0);
  assert.deepEqual(await w.store.monthSpend(monthKey(NOW)), { micros: 17, unknown: 0 });
  assert.equal(w.d1.count("locks"), 0);
});

test("a lock that expired and was claimed again is not released by its first owner", async () => {
  const w = await makeWorld();
  const first = await w.store.claimLock(w.device.keyId, FEATURE, NOW, RELAY_RATE.lockMs);
  assert.ok(first);
  const later = NOW + RELAY_RATE.lockMs + 1;
  const second = await w.store.claimLock(w.device.keyId, FEATURE, later, RELAY_RATE.lockMs);
  assert.ok(second, "the expired lock is claimed again");
  await w.store.releaseLock(w.device.keyId, FEATURE, first);
  assert.equal(await w.store.claimLock(w.device.keyId, FEATURE, later + 1, RELAY_RATE.lockMs), null, "the second owner still holds it");
  await w.store.releaseLock(w.device.keyId, FEATURE, second);
  assert.ok(await w.store.claimLock(w.device.keyId, FEATURE, later + 2, RELAY_RATE.lockMs), "released by its owner");
});
