// finalier-ai-relay: speech recognition through Deepgram (STTENG1130, ported into this relay by STTENG1212).
//
// The app uploads the audio it extracted (16 kHz mono WAV, no video) and this route forwards it to Deepgram
// with the Worker secret `DEEPGRAM_API_KEY`. No provider key or host name ships in the app.
// It never stores audio and logs nothing about the request or the answer.
//
// The route uses the same App Attest assertion and credit gate as feature 1 (index.js, ai-gate.js):
// entitlement -> month budget -> per-device day -> per minute -> one in flight -> audio size.
// A day slot and the month spend are charged only after Deepgram returned a usable transcript.
// Deploy, secret entry and real calls need the owner's approval.

export const FEATURE = "speech_to_text";

const DEEPGRAM_URL = "https://api.deepgram.com/v1/listen";

export const STT_LIMITS = Object.freeze({
  maxAudioSeconds: 1_800,
  maxBodyBytes: 48 * 1024 * 1024,
  // Deepgram pre-recorded price used for the month ledger. Kept here, not in the app, so a price change is one deploy.
  usdPerMinute: 0.0043,
});

export const ALLOWED_QUERY = new Set(["model", "language", "language_hint", "smart_format", "punctuate", "utterances", "diarize"]);
export const ALLOWED_LANGUAGE_MODES = new Set(["multi", "ko", "en", "ko-KR", "en-US"]);

export const isWavRequest = (request) => /^audio\/(wav|x-wav|wave)\s*(;|$)/i.test(request.headers.get("content-type") ?? "");

/** Reads the app's query into a closed parameter set. Anything else is refused. */
export function readTranscribeQuery(url) {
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
    return value === null ? fallback : value === "true";
  };
  // Speaker separation is the on-device engine's job; this route never turns on Deepgram's paid diarization.
  if (flag("diarize", false)) return { error: "bad_query" };
  return {
    model, language, hints,
    smartFormat: flag("smart_format", true),
    punctuate: flag("punctuate", true),
    utterances: flag("utterances", true),
  };
}

/** Deepgram request URL for a validated query. */
export function deepgramURL(query) {
  const url = new URL(DEEPGRAM_URL);
  url.searchParams.set("model", query.model);
  url.searchParams.set("language", query.language);
  for (const hint of query.hints) url.searchParams.append("language_hint", hint);
  if (query.smartFormat) url.searchParams.set("smart_format", "true");
  if (query.punctuate) url.searchParams.set("punctuate", "true");
  if (query.utterances) url.searchParams.set("utterances", "true");
  return url.toString();
}

/** Month-ledger spend for `seconds` of audio, in integer micro-dollars. */
export function spendMicros(seconds) {
  return Math.ceil((Math.max(0, seconds) / 60) * STT_LIMITS.usdPerMinute * 1_000_000);
}

/**
 * Calls Deepgram for already authenticated and gated audio.
 * `{ ok: true, text, seconds }` or `{ ok: false, status, error, billedSeconds? }`.
 */
export async function transcribe({ apiKey, query, audio, fetcher }) {
  let upstream, text;
  try {
    upstream = await fetcher(deepgramURL(query), {
      method: "POST",
      headers: { authorization: `Token ${apiKey}`, "content-type": "audio/wav" },
      body: audio,
    });
    text = await upstream.text();
  } catch {
    return { ok: false, status: 502, error: "upstream_failed" };
  }
  // The provider's own body may name account internals: only a stable code goes back.
  if (!upstream.ok) return { ok: false, status: upstream.status === 429 ? 429 : 502, error: "provider_error" };
  let parsed;
  try { parsed = JSON.parse(text); } catch { return { ok: false, status: 502, error: "provider_invalid_json" }; }
  const seconds = Number(parsed?.metadata?.duration);
  if (!Number.isFinite(seconds) || seconds < 0) return { ok: false, status: 502, error: "provider_invalid_json" };
  if (seconds > STT_LIMITS.maxAudioSeconds) return { ok: false, status: 413, error: "audio_too_long", billedSeconds: seconds };
  return { ok: true, text, seconds };
}
