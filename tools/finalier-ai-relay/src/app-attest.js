// App Attest assertion check for finalier-ai-relay (RELAY1130). New module: BOKKI trip-relay has none.
//
// What this file does:
//   - issues stateless signed challenges (no storage until a request proves itself) and spends each one
//     once, atomically, after the signature checked out (a replayed request finds it spent),
//   - checks an assertion against the device public key stored at registration:
//     rpIdHash == SHA-256(appId), signature valid, counter strictly greater than the stored one.
// Key registration (the attestation object) is in attestation.js.
//
// Checked on 2026-11-30 against Apple's "Validating apps that connect to your server", section
// "Verify the assertion" (step numbers are that section's):
//   - the assertion is CBOR { signature, authenticatorData },
//   - step 1: clientDataHash = SHA-256(clientData); step 2: nonce = SHA-256(authenticatorData | clientDataHash),
//   - step 3: the signature is checked against nonce with the public key stored at attestation,
//   - step 4: SHA-256(App ID) equals the RP ID in the authenticator data,
//   - step 5: counter greater than the previous one, greater than 0 the first time,
//   - step 6: the challenge in the client data is the one this relay sent,
//   - steps 7-8: validationCategory and bundleVersion in the authenticator data's extensions dictionary.
// Still NOT stated by that page (kept as before, to be proven on a physical device):
//   - the signature encoding (DER ECDSA P-256) and that verifying means ECDSA-SHA256 over the nonce bytes,
//   - the flags byte and the byte offsets (33 for the counter); the page lists the fields, not the offsets,
//   - how the extensions of an assertion are encoded and on which OS versions they are present.
// The client data layout `clientData = body | challenge` is this relay's own contract, not an Apple rule.
import { decodeItem } from "./cbor.js";
import { derSignatureToRaw } from "./pinned/app-store.js";

export const CHALLENGE_BYTES = 32;
export const CHALLENGE_TTL_MS = 5 * 60_000;
const MAX_ASSERTION_BYTES = 1_024;
const AUTH_DATA_BYTES = 37; // rpIdHash(32) | flags(1) | counter(4); an extensions dictionary may follow

// MARK: bytes

export const toBase64Url = (bytes) => btoa(String.fromCharCode(...bytes)).replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/, "");

/** Standard or URL-safe base64 -> bytes, or null. */
export function fromBase64(text) {
  if (typeof text !== "string" || text.length === 0 || !/^[A-Za-z0-9+/_-]+={0,2}$/.test(text)) return null;
  try {
    const plain = text.replace(/-/g, "+").replace(/_/g, "/").replace(/=+$/, "");
    return Uint8Array.from(atob(plain + "=".repeat((4 - (plain.length % 4)) % 4)), (c) => c.charCodeAt(0));
  } catch {
    return null;
  }
}

const concat = (...parts) => {
  const out = new Uint8Array(parts.reduce((n, p) => n + p.length, 0));
  let at = 0;
  for (const part of parts) { out.set(part, at); at += part.length; }
  return out;
};
export const concatBytes = concat;
export const sameBytes = (a, b) => a.length === b.length && a.every((value, i) => value === b[i]);

// MARK: crypto (injected; this is the Web Crypto default)

export const webCrypto = Object.freeze({
  sha256: async (bytes) => new Uint8Array(await crypto.subtle.digest("SHA-256", bytes)),
  /** `publicKey` is the uncompressed X9.62 point (65 bytes); `signature` is DER. */
  verifyP256: async ({ publicKey, signature, message }) => {
    const key = await crypto.subtle.importKey("raw", publicKey, { name: "ECDSA", namedCurve: "P-256" }, false, ["verify"]);
    return crypto.subtle.verify({ name: "ECDSA", hash: "SHA-256" }, key, derSignatureToRaw(signature, 32), message);
  },
  /** `publicKey` is the uncompressed point on `curve` ("P-256" | "P-384", `size` bytes per coordinate); `signature` is DER. */
  verifyEcdsa: async ({ curve, size, hash, publicKey, signature, message }) => {
    const key = await crypto.subtle.importKey("raw", publicKey, { name: "ECDSA", namedCurve: curve }, false, ["verify"]);
    return crypto.subtle.verify({ name: "ECDSA", hash }, key, derSignatureToRaw(signature, size), message);
  },
  random: (count) => crypto.getRandomValues(new Uint8Array(count)),
  hmacSha256: async (keyBytes, message) => {
    const key = await crypto.subtle.importKey("raw", keyBytes, { name: "HMAC", hash: "SHA-256" }, false, ["sign"]);
    return new Uint8Array(await crypto.subtle.sign("HMAC", key, message));
  },
});

// MARK: challenge

// A challenge is 32 bytes: nonce(8) | expiresAt(8, big-endian ms) | HMAC-SHA256(secret, tag | nonce | expiresAt)[0..16].
// Issuing writes nothing, so the unauthenticated /v1/challenge route cannot grow storage. A challenge is
// written once only when a request carrying it has passed its signature or attestation check
// (`store.spendChallenge`), which is what makes it one-time.
const CHALLENGE_NONCE_BYTES = 8;
const CHALLENGE_MAC_BYTES = 16;
const CHALLENGE_TAG = new TextEncoder().encode("finalier-challenge-v1");
export const MIN_CHALLENGE_SECRET_LENGTH = 32;

async function challengeMac(secret, head, cryptoImpl) {
  const mac = await cryptoImpl.hmacSha256(new TextEncoder().encode(secret), concat(CHALLENGE_TAG, head));
  return mac.subarray(0, CHALLENGE_MAC_BYTES);
}

/** A fresh signed challenge that lives `CHALLENGE_TTL_MS`. */
export async function issueChallenge({ secret, now, cryptoImpl = webCrypto }) {
  const head = new Uint8Array(CHALLENGE_NONCE_BYTES + 8);
  head.set(cryptoImpl.random(CHALLENGE_NONCE_BYTES), 0);
  new DataView(head.buffer).setBigUint64(CHALLENGE_NONCE_BYTES, BigInt(now + CHALLENGE_TTL_MS));
  const challenge = toBase64Url(concat(head, await challengeMac(secret, head, cryptoImpl)));
  return { challenge, expiresIn: CHALLENGE_TTL_MS / 1000 };
}

/**
 * Checks that this relay signed `challenge` and that it has not expired, without touching storage.
 * Returns `{ ok: true, bytes, key, expiresAt }` or `{ ok: false }`. `key` is the canonical base64url text of
 * the bytes; spend by it, because `fromBase64` also accepts padded and standard-alphabet spellings.
 */
export async function openChallenge(challenge, { secret, now, cryptoImpl = webCrypto }) {
  const bytes = fromBase64(challenge);
  if (!bytes || bytes.length !== CHALLENGE_BYTES || typeof secret !== "string" || secret.length < MIN_CHALLENGE_SECRET_LENGTH) return { ok: false };
  const head = bytes.subarray(0, CHALLENGE_NONCE_BYTES + 8);
  const expected = await challengeMac(secret, head, cryptoImpl);
  const mac = bytes.subarray(CHALLENGE_NONCE_BYTES + 8);
  let diff = 0;
  for (let i = 0; i < CHALLENGE_MAC_BYTES; i++) diff |= mac[i] ^ expected[i];
  if (diff !== 0) return { ok: false };
  const expiresAt = Number(new DataView(bytes.buffer, bytes.byteOffset + CHALLENGE_NONCE_BYTES, 8).getBigUint64(0));
  return now < expiresAt && expiresAt - now <= CHALLENGE_TTL_MS ? { ok: true, bytes, key: toBase64Url(bytes), expiresAt } : { ok: false };
}

// MARK: app extensions (attestation steps 10-11, assertion steps 7-8)

export const VALIDATION_CATEGORIES = Object.freeze([1, 2, 3, 4, 5, 6, 10]); // Apple's table without 0 (invalid) and 7-9 (not appropriate)
export const BUNDLE_VERSION = /^\d{1,9}(\.\d{1,9}){0,3}$/;
export const ATTESTATION_EXTENSION_KEYS = Object.freeze({ category: "apple_validation_category_01", version: "apple_bundle_version_01" });
export const ASSERTION_EXTENSION_KEYS = Object.freeze({ category: "validationCategory", version: "bundleVersion" });
const NO_EXTENSION_POLICY = Object.freeze({ validationCategories: [], requireExtensions: false, minBundleVersion: null });

/** The category as a number. Apple's sample attestation carries it as 4 little-endian bytes (UInt32). */
function categoryOf(value) {
  if (Number.isInteger(value)) return value;
  if (value instanceof Uint8Array && value.length === 4) return new DataView(value.buffer, value.byteOffset, 4).getUint32(0, true);
  return null;
}

const olderThan = (version, minimum) => {
  const a = version.split(".").map(Number), b = minimum.split(".").map(Number);
  for (let i = 0; i < Math.max(a.length, b.length); i++) {
    if ((a[i] ?? 0) !== (b[i] ?? 0)) return (a[i] ?? 0) < (b[i] ?? 0);
  }
  return false;
};

/**
 * Checks the extensions dictionary of an authenticator data (`Map`, or null when there is none) against
 * `policy = { validationCategories, requireExtensions, minBundleVersion }`. Returns an error code or null.
 */
export function checkAppExtensions(extensions, keys, policy) {
  if (!extensions) return policy.requireExtensions ? "extensions_missing" : null;
  const category = categoryOf(extensions.get(keys.category));
  if (!VALIDATION_CATEGORIES.includes(category) || !policy.validationCategories.includes(category)) return "validation_category";
  const version = extensions.get(keys.version);
  if (typeof version !== "string" || !BUNDLE_VERSION.test(version)) return "bundle_version";
  if (policy.minBundleVersion && olderThan(version, policy.minBundleVersion)) return "bundle_version";
  return null;
}

/** The extensions dictionary that fills `bytes` from `at` to the end, or null when nothing follows. Throws when malformed. */
export function trailingExtensions(bytes, at) {
  if (at === bytes.length) return null;
  const item = decodeItem(bytes, at);
  if (!(item.value instanceof Map) || item.next !== bytes.length) throw new Error("extensions_shape");
  return item.value;
}

// MARK: assertion

function cborHead(bytes, at) {
  if (at >= bytes.length) throw new Error("cbor_short");
  const major = bytes[at] >> 5, info = bytes[at] & 31;
  let value, next = at + 1;
  if (info < 24) value = info;
  else if (info === 24) { value = bytes[next]; next += 1; }
  else if (info === 25) { value = bytes[next] * 256 + bytes[next + 1]; next += 2; }
  else throw new Error("cbor_length");
  if (!Number.isInteger(value) || next > bytes.length) throw new Error("cbor_short");
  return { major, value, next };
}

/** Reads `{ signature, authenticatorData }` from the CBOR assertion. Anything else throws. */
export function decodeAssertion(bytes) {
  const map = cborHead(bytes, 0);
  if (map.major !== 5 || map.value !== 2) throw new Error("cbor_shape");
  const out = {};
  let at = map.next;
  for (let i = 0; i < 2; i++) {
    const key = cborHead(bytes, at);
    if (key.major !== 3 || key.next + key.value > bytes.length) throw new Error("cbor_key");
    const name = new TextDecoder().decode(bytes.subarray(key.next, key.next + key.value));
    const value = cborHead(bytes, key.next + key.value);
    if (value.major !== 2 || value.next + value.value > bytes.length) throw new Error("cbor_value");
    out[name] = bytes.subarray(value.next, value.next + value.value);
    at = value.next + value.value;
  }
  if (at !== bytes.length || !out.signature || !out.authenticatorData) throw new Error("cbor_shape");
  return { signature: out.signature, authenticatorData: out.authenticatorData };
}

const fail = (error) => ({ ok: false, error });

/**
 * Checks one request's assertion. `body` is the exact request body bytes, `challenge` the value from
 * `issueChallenge`, `assertion` the CBOR bytes, `appId` "<TeamID>.<bundleID>".
 * `extensionPolicy` is the deploy-time policy for steps 7-8 (see `checkAppExtensions`); without one, an
 * assertion that carries extensions is refused.
 * Returns `{ ok: true, device }` or `{ ok: false, error }`.
 */
export async function verifyAssertion({ store, secret, cryptoImpl = webCrypto, now, appId, keyId, challenge, assertion, body, extensionPolicy = NO_EXTENSION_POLICY }) {
  // Signed and live first, with no storage write: a request that fails any later check leaves nothing behind.
  const opened = await openChallenge(challenge, { secret, now, cryptoImpl });
  if (!opened.ok) return fail("challenge_invalid");
  const challengeBytes = opened.bytes;
  const device = await store.getDevice(keyId);
  if (!device) return fail("unknown_device");
  if (!(assertion instanceof Uint8Array) || assertion.length === 0 || assertion.length > MAX_ASSERTION_BYTES) return fail("bad_assertion");
  let decoded;
  try { decoded = decodeAssertion(assertion); } catch { return fail("bad_assertion"); }
  const { signature, authenticatorData } = decoded;
  if (authenticatorData.length < AUTH_DATA_BYTES) return fail("bad_assertion");
  let extensions;
  try { extensions = trailingExtensions(authenticatorData, AUTH_DATA_BYTES); } catch { return fail("bad_assertion"); }
  const rpIdHash = await cryptoImpl.sha256(new TextEncoder().encode(appId));
  if (!sameBytes(authenticatorData.subarray(0, 32), rpIdHash)) return fail("wrong_app");
  const publicKey = fromBase64(device.publicKey);
  if (!publicKey) return fail("unknown_device");
  const clientDataHash = await cryptoImpl.sha256(concat(body, challengeBytes));
  const nonce = await cryptoImpl.sha256(concat(authenticatorData, clientDataHash));
  let valid = false;
  try { valid = await cryptoImpl.verifyP256({ publicKey, signature, message: nonce }); } catch { valid = false; }
  if (valid !== true) return fail("bad_signature");
  const extensionError = checkAppExtensions(extensions, ASSERTION_EXTENSION_KEYS, extensionPolicy);
  if (extensionError) return fail(extensionError);
  const counter = new DataView(authenticatorData.buffer, authenticatorData.byteOffset + 33, 4).getUint32(0);
  // One-time use, written only now that the device's signature checked out: a replay finds it spent.
  if (!(await store.spendChallenge(opened.key, opened.expiresAt, now))) return fail("challenge_invalid");
  // Strictly increasing, enforced by one atomic store update (two racing copies cannot both pass).
  if (!(await store.advanceCounter(keyId, counter))) return fail("counter_replay");
  return { ok: true, device: { ...device, counter } };
}
