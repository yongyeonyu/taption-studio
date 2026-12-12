// finalier-ai-relay: FINALiER's own AI relay Worker (RELAY1130; design ios/Reports/AIASST1128/result.md).
//   POST /v1/challenge               signed one-time challenge for an attestation or an assertion (no storage)
//   POST /v1/attest                  register a device key (refused while the App Attest root certificate is not configured)
//   POST /v1/entitlement             present the StoreKit signed transaction for the Pro subscription
//   POST /v1/subtitle/context-check  feature 1: context correction proposals (Bedrock Converse)
//   POST /v1/stt/transcribe          speech recognition of extracted audio (Deepgram, audio/wav body)
// Every route but /v1/challenge and /v1/attest needs an App Attest assertion over the exact body.
// Nothing is logged: no body, key, token or upstream answer. Provider keys are Worker secrets only.
import { dayKey, openGate, settleFailure, settleSuccess } from "./ai-gate.js";
import { BUNDLE_VERSION, MIN_CHALLENGE_SECRET_LENGTH, VALIDATION_CATEGORIES, fromBase64, issueChallenge, openChallenge, toBase64Url, verifyAssertion, webCrypto } from "./app-attest.js";
import { attestationVerifierFor } from "./attestation.js";
import { PAYLOAD_LIMITS, buildConverseRequest, readFindings, validateRequest } from "./context-check.js";
import { verifyEntitlement } from "./entitlement.js";
import { AI_PRICING, spendOf } from "./pinned/ai-pricing.js";
import { bedrockConfig, converse } from "./pinned/bedrock.js";
import { STT_LIMITS, FEATURE as STT_FEATURE, isWavRequest, readTranscribeQuery, spendMicros, transcribe } from "./speech-to-text.js";
import { D1Store } from "./store-d1.js";

const FEATURE = "context_correction";
const KEY_ID = /^[A-Za-z0-9+/_-]{20,100}={0,2}$/;
const MAX_ATTESTATION_BYTES = 16_384;

const json = (body, status = 200, headers = {}) => new Response(JSON.stringify(body), {
  status, headers: { "content-type": "application/json", "cache-control": "no-store", ...headers },
});
const error = (code, status, extra = {}, headers = {}) => json({ error: code, code, ...extra }, status, headers);
const refused = (refusal) => error(refusal.code, refusal.status, { rule: refusal.rule, fallback: "on_device" },
  refusal.retryAfter ? { "retry-after": String(refusal.retryAfter) } : {});

/**
 * App Attest environment and the policy for the app extensions (attestation steps 8, 10, 11; assertion
 * steps 7, 8). Null when a value is missing or not one of the allowed spellings.
 */
function attestConfig(value) {
  const environment = value("APP_ATTEST_ENVIRONMENT");
  const categories = (value("APP_ATTEST_VALIDATION_CATEGORIES") ?? "").split(",").map((item) => item.trim()).filter(Boolean);
  const validationCategories = categories.map(Number);
  const required = value("APP_ATTEST_REQUIRE_EXTENSIONS");
  const minBundleVersion = value("APP_ATTEST_MIN_BUNDLE_VERSION");
  if (environment !== "production" && environment !== "development") return null;
  if (categories.length === 0 || !categories.every((item, i) => /^\d+$/.test(item) && VALIDATION_CATEGORIES.includes(validationCategories[i]))) return null;
  if (required !== "true" && required !== "false") return null;
  if (minBundleVersion !== null && !BUNDLE_VERSION.test(minBundleVersion)) return null;
  return { environment, policy: { validationCategories, requireExtensions: required === "true", minBundleVersion } };
}

/** Deploy-time settings. Null when anything needed is missing or still a placeholder: the relay then answers 503. */
export function relayConfig(env) {
  const value = (name) => {
    const text = typeof env[name] === "string" ? env[name].trim() : "";
    return text !== "" && !text.startsWith("REPLACE_") ? text : null;
  };
  const appId = value("APP_ATTEST_APP_ID"), bundleId = value("APP_BUNDLE_ID");
  const productIds = (value("PRO_PRODUCT_IDS") ?? "").split(",").map((id) => id.trim()).filter(Boolean);
  const monthCapUsd = Number(value("BEDROCK_MONTH_CAP_USD"));
  const maxOutputTokens = Number.parseInt(value("MAX_OUTPUT_TOKENS") ?? "", 10);
  const bedrock = bedrockConfig(env);
  const attest = attestConfig(value);
  if (!attest) return null;
  // Worker secret that signs challenges (`wrangler secret put CHALLENGE_SECRET`).
  const challengeSecret = value("CHALLENGE_SECRET");
  if (!challengeSecret || challengeSecret.length < MIN_CHALLENGE_SECRET_LENGTH) return null;
  if (!env.RELAY_DB || !appId || !bundleId || productIds.length === 0 || !(monthCapUsd > 0) || !bedrock) return null;
  // A model without a price cannot be budgeted, so it is not called at all.
  if (!AI_PRICING[bedrock.modelId]) return null;
  return {
    appId, bundleId, productIds, monthCapUsd, bedrock, attest, challengeSecret,
    maxOutputTokens: Number.isInteger(maxOutputTokens) ? maxOutputTokens : null,
    allowSandbox: value("ALLOW_SANDBOX_TRANSACTIONS") === "true",
  };
}

async function readBody(request, maxBytes) {
  if (Number(request.headers.get("content-length") ?? 0) > maxBytes) return null;
  const bytes = new Uint8Array(await request.arrayBuffer());
  return bytes.length > maxBytes ? null : bytes;
}

function parseJson(bytes) {
  try { return JSON.parse(new TextDecoder("utf-8", { fatal: true }).decode(bytes)); } catch { return undefined; }
}

const isJsonRequest = (request) => /^application\/json\s*(;|$)/i.test(request.headers.get("content-type") ?? "");

/** App Attest check for one request. `{ keyId, device }` or `{ response }` (401). */
async function authenticate(request, body, ctx) {
  const keyId = request.headers.get("x-finalier-key-id") ?? "";
  const challenge = request.headers.get("x-finalier-challenge") ?? "";
  const assertion = fromBase64(request.headers.get("x-finalier-assertion") ?? "");
  if (!KEY_ID.test(keyId) || !assertion) return { response: error("attestation_required", 401) };
  const checked = await verifyAssertion({
    store: ctx.store, secret: ctx.config.challengeSecret, cryptoImpl: ctx.cryptoImpl, now: ctx.now, appId: ctx.config.appId, keyId, challenge, assertion, body,
    extensionPolicy: ctx.config.attest.policy,
  });
  return checked.ok ? { keyId, device: checked.device } : { response: error("attestation_rejected", 401, { reason: checked.error }) };
}

async function challengeRoute(ctx) {
  return json(await issueChallenge({ secret: ctx.config.challengeSecret, now: ctx.now, cryptoImpl: ctx.cryptoImpl }));
}

/**
 * Key registration. The attestation object is checked by
 * `({ keyId, attestation, challenge, appId, now }) -> { ok, publicKey } | { ok: false, error }`: the one from
 * attestation.js, built from `APP_ATTEST_ROOT_CA_PEM`. While that variable is missing or a placeholder there
 * is no verifier and the route answers 503.
 */
async function attestRoute(request, ctx) {
  if (typeof ctx.attestationVerifier !== "function") return error("attestation_unavailable", 503);
  const body = parseJson(await readBody(request, MAX_ATTESTATION_BYTES * 2) ?? new Uint8Array());
  const attestation = fromBase64(body?.attestation);
  if (!body || typeof body.keyId !== "string" || !KEY_ID.test(body.keyId) || !attestation || attestation.length > MAX_ATTESTATION_BYTES) {
    return error("invalid_payload", 422);
  }
  const challenge = String(body.challenge ?? "");
  const opened = await openChallenge(challenge, { secret: ctx.config.challengeSecret, now: ctx.now, cryptoImpl: ctx.cryptoImpl });
  if (!opened.ok) return error("attestation_rejected", 401, { reason: "challenge_invalid" });
  let verified;
  try {
    verified = await ctx.attestationVerifier({ keyId: body.keyId, attestation, challenge: body.challenge, appId: ctx.config.appId, now: ctx.now });
  } catch {
    verified = null;
  }
  if (!verified?.ok || !(verified.publicKey instanceof Uint8Array) || verified.publicKey.length !== 65) {
    return error("attestation_rejected", 401, { reason: "bad_attestation", ...(typeof verified?.error === "string" ? { step: verified.error } : {}) });
  }
  // Written only after Apple's chain checked out, so an unauthenticated caller cannot add rows.
  if (!(await ctx.store.spendChallenge(opened.key, opened.expiresAt, ctx.now))) return error("attestation_rejected", 401, { reason: "challenge_invalid" });
  if (!(await ctx.store.putDevice(body.keyId, toBase64Url(verified.publicKey), ctx.now))) return error("already_registered", 409);
  return json({ registered: true });
}

async function entitlementRoute(request, ctx) {
  const raw = await readBody(request, 32_768);
  if (!raw) return error("input_too_large", 413);
  const auth = await authenticate(request, raw, ctx);
  if (auth.response) return auth.response;
  const body = parseJson(raw);
  if (!body || typeof body.signedTransaction !== "string") return error("invalid_payload", 422);
  const verified = await verifyEntitlement(body.signedTransaction, {
    now: ctx.now, bundleId: ctx.config.bundleId, productIds: ctx.config.productIds, allowSandbox: ctx.config.allowSandbox, rootSha256: ctx.rootSha256,
  });
  if (!verified.ok) {
    // Only a transaction Apple signed that is not a live subscription (refund, expiry, other product)
    // takes access away. A payload that cannot be verified says nothing about the subscription, so a
    // malformed, foreign or transiently unverifiable one leaves the stored entitlement as it is.
    if (verified.error === "not_entitled") await ctx.store.setEntitlement(auth.keyId, 0);
    return error("not_entitled", 403, { fallback: "on_device" });
  }
  await ctx.store.setEntitlement(auth.keyId, verified.until);
  return json({ entitledUntil: verified.until });
}

async function contextCheckRoute(request, ctx) {
  const raw = await readBody(request, PAYLOAD_LIMITS.bodyBytes);
  if (!raw) return error("input_too_large", 413);
  const auth = await authenticate(request, raw, ctx);
  if (auth.response) return auth.response;
  const valid = validateRequest(parseJson(raw));
  if (!valid.ok) return error("invalid_payload", 422, { reason: valid.error });

  const { store, now, config } = ctx;
  const gate = await openGate({
    store, now, keyId: auth.keyId, device: auth.device, feature: FEATURE, monthCapUsd: config.monthCapUsd,
    inputCharacters: valid.inputCharacters, requestedMaxTokens: config.maxOutputTokens,
  });
  if (gate.refusal) return refused(gate.refusal);
  try {
    const answer = await converse(config.bedrock, buildConverseRequest(valid.request, gate.maxTokens), { fetcher: ctx.fetcher, now });
    if (!answer.ok) {
      // Nothing was billed and nothing is charged.
      return error(answer.error, answer.status, { fallback: "on_device" }, answer.status === 429 ? { "retry-after": "5" } : {});
    }
    const read = readFindings(answer.output, valid.request);
    const spend = spendOf([{ model: config.bedrock.modelId, usage: read.usage }]);
    if (!read.ok) {
      await settleFailure({ store, now, spend });
      // 422, not 5xx: the app must not retry a prompt that costs the same and fails the same.
      return error("model_output_invalid", 422, { fallback: "on_device" });
    }
    const used = await settleSuccess({ store, now, keyId: auth.keyId, feature: FEATURE, spend });
    const { dailyRequests, perMinute, maxInputCharacters } = gate.limits;
    return json({ ...read.response, quota: { day: dayKey(now), dailyUsed: used, dailyRequests, perMinute, maxInputCharacters } });
  } finally {
    await gate.release();
  }
}

/**
 * Speech recognition. The body is the WAV itself; the assertion covers those exact bytes like any other body.
 * The query is read first, so a malformed request never spends a challenge or a gate slot.
 */
async function transcribeRoute(request, ctx) {
  const query = readTranscribeQuery(request.url);
  if (query.error) return error(query.error, 400);
  const apiKey = typeof ctx.env.DEEPGRAM_API_KEY === "string" ? ctx.env.DEEPGRAM_API_KEY.trim() : "";
  if (!apiKey) return error("provider_not_configured", 503, { fallback: "on_device" });
  const raw = await readBody(request, STT_LIMITS.maxBodyBytes);
  if (!raw) return error("input_too_large", 413, { fallback: "on_device" });
  if (raw.length === 0) return error("audio_empty", 422);
  const auth = await authenticate(request, raw, ctx);
  if (auth.response) return auth.response;

  const { store, now, config } = ctx;
  const gate = await openGate({
    store, now, keyId: auth.keyId, device: auth.device, feature: STT_FEATURE, monthCapUsd: config.monthCapUsd,
    inputCharacters: raw.length, requestedMaxTokens: null,
  });
  if (gate.refusal) return refused(gate.refusal);
  try {
    const answer = await transcribe({ apiKey, query, audio: raw, fetcher: ctx.fetcher });
    if (!answer.ok) {
      // Audio Deepgram already processed is billed, so it still goes into the month ledger; the device keeps its day slot.
      if (answer.billedSeconds) await settleFailure({ store, now, spend: { micros: spendMicros(answer.billedSeconds), unknown: 0 } });
      return error(answer.error, answer.status, { fallback: "on_device" }, answer.status === 429 ? { "retry-after": "5" } : {});
    }
    await settleSuccess({ store, now, keyId: auth.keyId, feature: STT_FEATURE, spend: { micros: spendMicros(answer.seconds), unknown: 0 } });
    return new Response(answer.text, {
      status: 200,
      headers: { "content-type": "application/json", "cache-control": "no-store", "x-finalier-audio-seconds": String(Math.round(answer.seconds)) },
    });
  } finally {
    await gate.release();
  }
}

const ROUTES = {
  "/v1/challenge": "challenge", "/v1/attest": "attest", "/v1/entitlement": "entitlement", "/v1/subtitle/context-check": "context-check",
  "/v1/stt/transcribe": "transcribe",
};

/**
 * `deps` is for tests and for wiring: `now`, `fetcher`, `store`, `cryptoImpl`, `attestationVerifier`,
 * `rootSha256` (test certificate chain only).
 */
export async function handle(request, env, deps = {}) {
  const route = ROUTES[new URL(request.url).pathname];
  if (!route) return error("not_found", 404);
  if (request.method !== "POST") return error("method_not_allowed", 405, {}, { allow: "POST" });
  // Only the speech route takes audio, and it takes nothing else.
  if (route === "transcribe" ? !isWavRequest(request) : !isJsonRequest(request)) return error("unsupported_media_type", 415);
  const config = relayConfig(env);
  if (!config) return error("not_configured", 503);
  const ctx = {
    config, env, now: deps.now ?? Date.now(), fetcher: deps.fetcher ?? fetch, store: deps.store ?? new D1Store(env.RELAY_DB),
    cryptoImpl: deps.cryptoImpl ?? webCrypto, rootSha256: deps.rootSha256,
  };
  ctx.attestationVerifier = deps.attestationVerifier ?? attestationVerifierFor(config.attest, env.APP_ATTEST_ROOT_CA_PEM, ctx.cryptoImpl);
  if (route === "challenge") return challengeRoute(ctx);
  if (route === "attest") return attestRoute(request, ctx);
  if (route === "entitlement") return entitlementRoute(request, ctx);
  if (route === "transcribe") return transcribeRoute(request, ctx);
  return contextCheckRoute(request, ctx);
}

export default {
  async fetch(request, env) {
    try {
      return await handle(request, env);
    } catch {
      return error("internal", 500);
    }
  },
};
