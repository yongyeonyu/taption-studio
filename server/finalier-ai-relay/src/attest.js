// Device identity for the relay.
//
// The external AI policy allows a relay request only with an App Attest
// assertion and a short-lived device token. This module owns the challenge, the
// token and the assertion window. The cryptographic verification of Apple's
// attestation object is a separate module (`verify.js`) because it is the one
// piece that must be reviewed and tested on its own before deploy; this file
// fails closed whenever that verification is not configured.
//
// Nothing here logs a token, an assertion or an audio request body.

import { verifyAttestation, verifyAssertion } from "./verify.js";

const TOKEN_TTL_SECONDS = 60 * 60 * 24;
const CHALLENGE_TTL_SECONDS = 300;

const sha256Hex = async (value) => {
  const data = typeof value === "string" ? new TextEncoder().encode(value) : value;
  const digest = await crypto.subtle.digest("SHA-256", data);
  return [...new Uint8Array(digest)].map((b) => b.toString(16).padStart(2, "0")).join("");
};

const randomHex = (bytes = 32) => {
  const buffer = new Uint8Array(bytes);
  crypto.getRandomValues(buffer);
  return [...buffer].map((b) => b.toString(16).padStart(2, "0")).join("");
};

function json(body, status = 200) {
  return new Response(JSON.stringify(body), {
    status,
    headers: { "content-type": "application/json", "cache-control": "no-store" },
  });
}

/** `GET /v1/attest/challenge` — one short-lived, single-use challenge. */
export async function challengeRoute(request, env, kv = env.RELAY_KV) {
  if (request.method !== "GET") return json({ error: "method_not_allowed" }, 405);
  if (!kv) return json({ error: "relay_not_configured" }, 503);
  const challenge = randomHex();
  await kv.put(`challenge:${challenge}`, "1", { expirationTtl: CHALLENGE_TTL_SECONDS });
  return json({ challenge, expires_in: CHALLENGE_TTL_SECONDS });
}

/**
 * `POST /v1/attest` — verifies the attestation once and issues a device token.
 *
 * Body: { keyId, attestation, challenge }.
 * Refused unless `verifyAttestation` returns a verified key. The dev mode in
 * verify.js exists only for a non-production environment and is refused here
 * when `ENVIRONMENT` is anything but `dev`.
 */
export async function attestRoute(request, env, deps = {}) {
  const kv = deps.kv ?? env.RELAY_KV;
  if (request.method !== "POST") return json({ error: "method_not_allowed" }, 405);
  if (!kv) return json({ error: "relay_not_configured" }, 503);
  const body = await deps.readJSON(request);
  if (!body || typeof body.keyId !== "string" || typeof body.attestation !== "string") {
    return json({ error: "bad_request" }, 400);
  }
  if (typeof body.challenge !== "string" || body.challenge.length < 32) {
    return json({ error: "bad_challenge" }, 400);
  }
  const challengeKey = `challenge:${body.challenge}`;
  const challenge = await kv.get(challengeKey);
  if (!challenge) return json({ error: "challenge_expired" }, 401);
  await kv.delete(challengeKey);

  const verified = await verifyAttestation({
    keyId: body.keyId,
    attestation: body.attestation,
    challenge: body.challenge,
    environment: env.ENVIRONMENT,
    teamId: env.APP_TEAM_ID,
    bundleId: env.APP_BUNDLE_ID,
  });
  if (!verified.ok) return json({ error: verified.error }, 401);

  const token = randomHex(32);
  const tokenHash = await sha256Hex(token);
  await kv.put(
    `device:${tokenHash}`,
    JSON.stringify({
      keyId: body.keyId,
      publicKey: verified.publicKey,
      counter: verified.counter ?? 0,
      issuedAt: Date.now(),
    }),
    { expirationTtl: TOKEN_TTL_SECONDS }
  );
  return json({ token, expires_in: TOKEN_TTL_SECONDS });
}

/**
 * Resolves the device for one paid request.
 *
 * Headers: `Authorization: Bearer <token>`, `X-Finalier-Key-Id`,
 * `X-Finalier-Nonce`, `X-Finalier-Assertion`.
 * Returns `{ ok, deviceId }` or `{ ok:false, status, error }`.
 */
export async function authorize(request, env, bodyBytes, deps = {}) {
  const kv = deps.kv ?? env.RELAY_KV;
  if (!kv) return { ok: false, status: 503, error: "relay_not_configured" };
  const header = request.headers.get("Authorization") ?? "";
  const token = header.startsWith("Bearer ") ? header.slice(7).trim() : "";
  if (!token) return { ok: false, status: 401, error: "device_required" };
  const tokenHash = await sha256Hex(token);
  const record = await kv.get(`device:${tokenHash}`);
  if (!record) return { ok: false, status: 401, error: "device_unknown" };
  let device;
  try {
    device = JSON.parse(record);
  } catch {
    return { ok: false, status: 401, error: "device_unknown" };
  }
  const keyId = request.headers.get("X-Finalier-Key-Id") ?? "";
  if (keyId !== device.keyId) return { ok: false, status: 401, error: "device_mismatch" };
  const nonce = request.headers.get("X-Finalier-Nonce") ?? "";
  const assertion = request.headers.get("X-Finalier-Assertion") ?? "";
  if (!nonce || !assertion) return { ok: false, status: 401, error: "assertion_required" };
  const nonceKey = `nonce:${tokenHash}:${nonce}`;
  if (await kv.get(nonceKey)) return { ok: false, status: 401, error: "nonce_reused" };

  // The app signs SHA-256(payloadHash ‖ nonce) over the exact bytes it uploads.
  const payloadHash = new Uint8Array(
    await crypto.subtle.digest("SHA-256", bodyBytes)
  );
  const clientDataHash = await sha256Hex(
    concatBytes(payloadHash, new TextEncoder().encode(nonce))
  );
  const verified = await verifyAssertion({
    assertion,
    clientDataHash,
    publicKey: device.publicKey,
    counter: device.counter ?? 0,
    environment: env.ENVIRONMENT,
  });
  if (!verified.ok) return { ok: false, status: 401, error: verified.error };
  await kv.put(nonceKey, "1", { expirationTtl: 300 });
  await kv.put(
    `device:${tokenHash}`,
    JSON.stringify({ ...device, counter: verified.counter }),
    { expirationTtl: TOKEN_TTL_SECONDS }
  );
  return { ok: true, deviceId: keyId };
}

function concatBytes(a, b) {
  const left = new Uint8Array(a);
  const right = new Uint8Array(b);
  const out = new Uint8Array(left.length + right.length);
  out.set(left, 0);
  out.set(right, left.length);
  return out;
}

export { sha256Hex };
