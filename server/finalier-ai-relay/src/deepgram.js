// FINALiER AI relay — Deepgram speech recognition route.
//
// The app holds no provider key. This Worker holds `DEEPGRAM_API_KEY` and is
// the only place the provider host name appears. It never stores audio, never
// logs request or response bodies, and refuses a request before spending
// anything when a limit is exceeded.
//
// Deploy, secrets and real calls need the owner's direct approval; see README.md.

const DEEPGRAM_URL = "https://api.deepgram.com/v1/listen";

export const STT_LIMITS = {
  // Same caps the app is told about; the Worker is authoritative.
  maxAudioSeconds: 1800,
  maxBodyBytes: 48 * 1024 * 1024,
  deviceDailyRequests: 6,
  deviceRequestsPerMinute: 1,
  globalConcurrent: 1,
  // Deepgram pre-recorded price used for the month stop. Kept here, not in the
  // app, so a price change is one deploy.
  usdPerMinute: 0.0043,
  monthlyBudgetUSD: 25,
};

export const ALLOWED_QUERY = new Set([
  "model",
  "language",
  "language_hint",
  "smart_format",
  "punctuate",
  "utterances",
  "diarize",
]);

export const ALLOWED_LANGUAGE_MODES = new Set(["multi", "ko", "en", "ko-KR", "en-US"]);

export function sttLimits(env) {
  const positive = (value, fallback) => {
    const n = Number(value);
    return Number.isFinite(n) && n > 0 ? n : fallback;
  };
  return {
    ...STT_LIMITS,
    maxAudioSeconds: positive(env.STT_MAX_AUDIO_SECONDS, STT_LIMITS.maxAudioSeconds),
    deviceDailyRequests: positive(env.STT_DEVICE_DAILY_CALLS, STT_LIMITS.deviceDailyRequests),
    monthlyBudgetUSD: positive(env.STT_MONTHLY_BUDGET_USD, STT_LIMITS.monthlyBudgetUSD),
  };
}

/** Reads the app's query into a closed parameter set. Anything else is refused. */
export function readTranscribeQuery(url, limits = STT_LIMITS) {
  const incoming = new URL(url).searchParams;
  for (const key of incoming.keys()) {
    if (!ALLOWED_QUERY.has(key)) return { error: "bad_query" };
  }
  const model = incoming.get("model") ?? "nova-3";
  if (!/^[a-z0-9.-]{3,32}$/.test(model)) return { error: "bad_model" };
  const language = incoming.get("language") ?? "multi";
  if (!ALLOWED_LANGUAGE_MODES.has(language)) return { error: "bad_language" };
  const hints = incoming.getAll("language_hint");
  if (hints.length > 3) return { error: "bad_language_hint" };
  for (const hint of hints) {
    if (!/^[a-z]{2}(-[A-Za-z]{2,4})?$/.test(hint)) return { error: "bad_language_hint" };
  }
  const flag = (name, fallback) => {
    const value = incoming.get(name);
    if (value === null) return fallback;
    return value === "true";
  };
  return {
    model,
    language,
    hints,
    smartFormat: flag("smart_format", true),
    punctuate: flag("punctuate", true),
    utterances: flag("utterances", true),
    // Speaker separation is the on-device engine's default; the STT route may
    // not silently enable Deepgram's paid diarization.
    diarize: flag("diarize", false),
    maxAudioSeconds: limits.maxAudioSeconds,
  };
}

/** Deepgram request URL for a validated query. */
export function deepgramURL(query) {
  const url = new URL(DEEPGRAM_URL);
  url.searchParams.set("model", query.model);
  url.searchParams.set("language", query.language);
  for (const hint of query.hints) url.searchParams.set("language_hint", hint);
  if (query.smartFormat) url.searchParams.set("smart_format", "true");
  if (query.punctuate) url.searchParams.set("punctuate", "true");
  if (query.utterances) url.searchParams.set("utterances", "true");
  if (query.diarize) url.searchParams.set("diarize", "true");
  return url.toString();
}

export function estimatedCostUSD(seconds, limits = STT_LIMITS) {
  const usd = (Math.max(0, seconds) / 60) * limits.usdPerMinute;
  return Math.round(usd * 1e6) / 1e6;
}

/**
 * Handles `POST /v1/stt/transcribe`.
 *
 * The caller (index.js) has already read the body, verified the device token
 * and assertion, and applied the per-device limits; this function owns only the
 * provider call, the shape of the answer and the spend record. `deps` is
 * injected so the route is testable without a network or KV:
 *   { fetcher, checkBudget, chargeBudget, json }
 */
export async function transcribeRoute(request, env, audio, deviceId, deps) {
  const { fetcher, checkBudget, chargeBudget, json } = deps;
  if (request.method !== "POST") return json({ error: "method_not_allowed" }, 405);
  if (!env.DEEPGRAM_API_KEY) return json({ error: "provider_not_configured" }, 503);

  const limits = sttLimits(env);
  const query = readTranscribeQuery(request.url, limits);
  if (query.error) return json({ error: query.error }, 400);
  if (!audio || audio.byteLength === 0) return json({ error: "audio_empty" }, 400);
  if (audio.byteLength > limits.maxBodyBytes) {
    return json({ error: "audio_too_large" }, 413);
  }

  const gate = await checkBudget(env, limits);
  if (!gate.ok) {
    return json({ error: gate.error }, gate.status);
  }

  let upstream;
  let text;
  try {
    upstream = await fetcher(deepgramURL(query), {
      method: "POST",
      headers: {
        authorization: `Token ${env.DEEPGRAM_API_KEY}`,
        "content-type": "audio/wav",
      },
      body: audio,
    });
    text = await upstream.text();
  } catch {
    return json({ error: "upstream_failed" }, 502);
  }
  if (!upstream.ok) {
    // The provider's own body may name account internals; return only the
    // status and a stable code.
    return json(
      { error: "provider_error", status: upstream.status },
      upstream.status === 429 ? 429 : 502
    );
  }

  let parsed;
  try {
    parsed = JSON.parse(text);
  } catch {
    return json({ error: "provider_invalid_json" }, 502);
  }
  const duration = Number(parsed?.metadata?.duration ?? 0);
  if (!Number.isFinite(duration) || duration > limits.maxAudioSeconds) {
    return json({ error: "audio_too_long" }, 413);
  }
  // Charge only after a real result: a failed or empty call costs nothing.
  await chargeBudget(env, {
    deviceId,
    usd: estimatedCostUSD(duration, limits),
    durationSeconds: duration,
    model: query.model,
  }, limits);
  return new Response(text, {
    status: 200,
    headers: {
      "content-type": "application/json",
      "cache-control": "no-store",
      "x-finalier-audio-seconds": String(Math.round(duration)),
    },
  });
}
