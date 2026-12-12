// finalier-ai-relay credit gate (RELAY1130, design: ios/Reports/AIASST1128/result.md 3.1 layer 4).
// Adapted from BOKKI trip-relay `src/ai-gate.js` (see PINNED_FROM.md): the same "an earlier refusal
// never reaches the model and never charges" shape, with FINALiER rules and an injected store.
//
// Order: entitlement -> monthly total budget -> per-device daily limit -> per minute -> one in flight
// -> input size -> output maxTokens cap. The first six can refuse; the last one only clamps.
// A refusal after the in-flight lock was taken releases it. Nothing here calls the model.
import { MICROS_PER_USD } from "./pinned/ai-pricing.js";

export const GATE_ORDER = Object.freeze(["entitlement", "month_budget", "daily_limit", "per_minute", "concurrent", "input_size", "max_tokens"]);

export const RELAY_RATE = Object.freeze({ lockMs: 60_000, busyRetrySeconds: 5 });

/** Per-feature limits (design 3.2). `maxOutputTokens` is this build's proposal; the design gives no figure. */
export const FEATURE_LIMITS = Object.freeze({
  context_correction: Object.freeze({ dailyRequests: 60, perMinute: 6, maxInputCharacters: 12_000, maxOutputTokens: 1_500 }),
  // STTENG1130 caps (6 a day, 1 a minute). For speech the input size is the WAV body in bytes, not characters.
  speech_to_text: Object.freeze({ dailyRequests: 6, perMinute: 1, maxInputCharacters: 48 * 1024 * 1024, maxOutputTokens: 0 }),
});

const DAY_MS = 86_400_000;
export const dayKey = (now) => new Date(now).toISOString().slice(0, 10);
export const monthKey = (now) => new Date(now).toISOString().slice(0, 7);
const secondsUntilNextDay = (now) => Math.max(1, Math.ceil((Math.floor(now / DAY_MS) * DAY_MS + DAY_MS - now) / 1000));
const secondsUntilNextMinute = (now) => Math.max(1, Math.ceil((Math.floor(now / 60_000) * 60_000 + 60_000 - now) / 1000));

const refuse = (rule, status, code, retryAfter) => ({ rule, status, code, ...(retryAfter ? { retryAfter } : {}) });

// MARK: rules (each returns null to pass or a refusal)

async function entitlement(c) {
  return Number.isFinite(c.device?.entitledUntil) && c.device.entitledUntil > c.now ? null : refuse("entitlement", 403, "not_entitled");
}

/** Kill switch for the whole relay: this month's recorded spend against the cap. An unusable cap pauses (fail closed). */
async function monthBudget(c) {
  const spend = await c.store.monthSpend(monthKey(c.now));
  const capMicros = c.monthCapUsd * MICROS_PER_USD;
  return capMicros > 0 && spend.micros < capMicros ? null : refuse("month_budget", 503, "budget_paused", secondsUntilNextDay(c.now));
}

async function dailyLimit(c) {
  const used = await c.store.dailyCount(c.keyId, c.feature, dayKey(c.now));
  return used < c.limits.dailyRequests ? null : refuse("daily_limit", 429, "quota_exceeded", secondsUntilNextDay(c.now));
}

async function perMinute(c) {
  const counted = await c.store.countMinute(c.keyId, c.feature, Math.floor(c.now / 60_000), c.limits.perMinute);
  return counted ? null : refuse("per_minute", 429, "rate_limited", secondsUntilNextMinute(c.now));
}

async function concurrent(c) {
  c.locked = await c.store.claimLock(c.keyId, c.feature, c.now, RELAY_RATE.lockMs);
  return c.locked ? null : refuse("concurrent", 429, "rate_limited", RELAY_RATE.busyRetrySeconds);
}

async function inputSize(c) {
  return Number.isInteger(c.inputCharacters) && c.inputCharacters <= c.limits.maxInputCharacters ? null : refuse("input_size", 413, "input_too_large");
}

const STEPS = [entitlement, monthBudget, dailyLimit, perMinute, concurrent, inputSize];

/** The output cap: a caller or config may lower `maxTokens`, never raise it above the feature cap. */
export function capMaxTokens(requested, cap) {
  const wanted = Number.isInteger(requested) && requested > 0 ? requested : cap;
  return Math.min(wanted, cap);
}

/**
 * Opens the gate. Refused: `{ refusal: { rule, status, code, retryAfter? } }`.
 * Passed: `{ maxTokens, limits, release }` holding the in-flight lock; the caller must `release()` in `finally`
 * (the lock also expires after `RELAY_RATE.lockMs`).
 */
export async function openGate({ store, now, keyId, device, feature, monthCapUsd, inputCharacters, requestedMaxTokens }) {
  const limits = FEATURE_LIMITS[feature];
  if (!limits) return { refusal: refuse("feature", 404, "unknown_feature") };
  const c = { store, now, keyId, device, feature, limits, monthCapUsd, inputCharacters, locked: false };
  const release = () => store.releaseLock(keyId, feature, c.locked).catch(() => {});
  for (const step of STEPS) {
    const refusal = await step(c);
    if (refusal) {
      if (c.locked) await release();
      return { refusal };
    }
  }
  return { maxTokens: capMaxTokens(requestedMaxTokens, limits.maxOutputTokens), limits, release };
}

/** After a usable answer: one daily slot for the device and the call's spend in the month ledger. */
export async function settleSuccess({ store, now, keyId, feature, spend }) {
  await store.addSpend(monthKey(now), spend.micros, spend.unknown);
  return store.chargeDaily(keyId, feature, dayKey(now));
}

/**
 * After a failed call: the device's daily slot is not charged. Tokens the provider already billed
 * (an answer that arrived but could not be used) still go into the month ledger so the kill switch stays true.
 */
export async function settleFailure({ store, now, spend }) {
  if (spend && (spend.micros > 0 || spend.unknown > 0)) await store.addSpend(monthKey(now), spend.micros, spend.unknown);
}
