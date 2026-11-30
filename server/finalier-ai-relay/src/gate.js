// Spend and request gates. Every check runs before the provider call, so a
// refused request costs nothing. Counters live in KV; a Durable Object is the
// strict version of the same rules and is listed as a deploy gate in README.md.

const MONTH = () => new Date().toISOString().slice(0, 7);
const DAY = () => new Date().toISOString().slice(0, 10);
const MINUTE = () => String(Math.floor(Date.now() / 60000));

async function readJSON(kv, key, fallback) {
  const raw = await kv.get(key);
  if (!raw) return fallback;
  try {
    return JSON.parse(raw);
  } catch {
    return fallback;
  }
}

export async function checkBudget(env, limits, deps = {}) {
  const kv = deps.kv ?? env.RELAY_KV;
  if (!kv) return { ok: false, status: 503, error: "relay_not_configured" };
  const spend = await readJSON(kv, `spend:${MONTH()}`, { usd: 0, requests: 0 });
  if (spend.usd >= limits.monthlyBudgetUSD) {
    return { ok: false, status: 503, error: "budget_paused" };
  }
  return { ok: true };
}

/** Per-device day and minute limits. Called after the device token is verified. */
export async function checkDeviceLimits(env, deviceId, limits, deps = {}) {
  const kv = deps.kv ?? env.RELAY_KV;
  if (!kv) return { ok: false, status: 503, error: "relay_not_configured" };
  if (!deviceId) return { ok: false, status: 401, error: "device_required" };
  const dayKey = `day:${deviceId}:${DAY()}`;
  const dayCount = Number((await kv.get(dayKey)) ?? "0");
  if (dayCount >= limits.deviceDailyRequests) {
    return { ok: false, status: 429, error: "daily_limit" };
  }
  const minuteKey = `min:${deviceId}:${MINUTE()}`;
  const minuteCount = Number((await kv.get(minuteKey)) ?? "0");
  if (minuteCount >= limits.deviceRequestsPerMinute) {
    return { ok: false, status: 429, error: "minute_limit" };
  }
  return { ok: true };
}

/**
 * Records the spend and the device counters after a successful provider result.
 * Failure never charges, and the caller decides what a successful result was.
 */
export async function chargeBudget(env, entry, limits, deps = {}) {
  const kv = deps.kv ?? env.RELAY_KV;
  if (!kv) return;
  const monthKey = `spend:${MONTH()}`;
  const spend = await readJSON(kv, monthKey, { usd: 0, requests: 0 });
  const next = {
    usd: Math.round((spend.usd + Math.max(0, entry.usd)) * 1e6) / 1e6,
    requests: spend.requests + 1,
  };
  await kv.put(monthKey, JSON.stringify(next), { expirationTtl: 60 * 60 * 24 * 70 });
  const dayKey = `day:${entry.deviceId}:${DAY()}`;
  const dayCount = Number((await kv.get(dayKey)) ?? "0");
  await kv.put(dayKey, String(dayCount + 1), { expirationTtl: 60 * 60 * 26 });
  const minuteKey = `min:${entry.deviceId}:${MINUTE()}`;
  const minuteCount = Number((await kv.get(minuteKey)) ?? "0");
  await kv.put(minuteKey, String(minuteCount + 1), { expirationTtl: 120 });
}

export async function spendSnapshot(env, deps = {}) {
  const kv = deps.kv ?? env.RELAY_KV;
  if (!kv) return { usd: 0, requests: 0 };
  return readJSON(kv, `spend:${MONTH()}`, { usd: 0, requests: 0 });
}
