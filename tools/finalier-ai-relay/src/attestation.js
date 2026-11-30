// App Attest key registration: attestation object check (RELAY1130 second pass).
//
// Source: Apple, "Validating apps that connect to your server", section "Verify the attestation", and the
// "Attestation Object Validation Guide" sample, both read on developer.apple.com on 2026-11-30.
// The "step N" comments below are that section's step numbers.
//
// The App Attest root certificate is NOT in this repository. It is deploy-time configuration
// (`APP_ATTEST_ROOT_CA_PEM`), and registration is refused while it is missing or a placeholder.
//
// Not done here: the receipt in the attestation statement is returned to the caller but neither verified
// nor stored (Apple's fraud-risk metric), and the macOS-only `aclBlob` check is out of scope (iOS/iPadOS app).
import { ATTESTATION_EXTENSION_KEYS, checkAppExtensions, concatBytes, fromBase64, sameBytes, trailingExtensions, webCrypto } from "./app-attest.js";
import { decodeCbor, decodeItem } from "./cbor.js";
import { certificateFromText, children, readTlv, verifyChain } from "./x509.js";

export const ATTESTATION_FORMAT = "apple-appattest";
export const NONCE_EXTENSION_OID = "1.2.840.113635.100.8.2";
const ascii = (value) => Uint8Array.from(value, (c) => c.charCodeAt(0));
/**
 * Step 8: 16 bytes. Production is "appattest" followed by seven 0x00 bytes. For development Apple's pages
 * disagree: "Validating apps that connect to your server" says "appattestdevelop", "Preparing to use the
 * App Attest service" says "appattestsandbox". A development relay accepts either; neither is production.
 */
export const AAGUID = Object.freeze({
  development: [ascii("appattestdevelop"), ascii("appattestsandbox")],
  production: [concatBytes(ascii("appattest"), new Uint8Array(7))],
});
const KEY_ID_BYTES = 32;
const CHALLENGE_BYTES = 32;
const CREDENTIAL_ID_AT = 55; // rpIdHash(32) | flags(1) | counter(4) | aaguid(16) | credentialId length(2)

const fail = (error) => ({ ok: false, error });
const toBase64 = (bytes) => btoa(String.fromCharCode(...bytes));

/** The CBOR attestation object -> `{ x5c, receipt, authData }`. Throws unless it has exactly the documented shape. */
export function decodeAttestation(bytes) {
  const top = decodeCbor(bytes);
  if (!(top instanceof Map) || top.size !== 3 || top.get("fmt") !== ATTESTATION_FORMAT) throw new Error("attestation_shape");
  const statement = top.get("attStmt"), authData = top.get("authData");
  if (!(statement instanceof Map) || statement.size !== 2 || !(authData instanceof Uint8Array)) throw new Error("attestation_shape");
  const x5c = statement.get("x5c"), receipt = statement.get("receipt");
  if (!Array.isArray(x5c) || !x5c.every((item) => item instanceof Uint8Array) || !(receipt instanceof Uint8Array)) throw new Error("attestation_shape");
  return { x5c, receipt, authData };
}

/** Splits the authenticator data of an attestation. Throws when it is too short or does not end cleanly. */
export function parseAuthData(authData) {
  if (authData.length < CREDENTIAL_ID_AT) throw new Error("auth_data_short");
  const view = new DataView(authData.buffer, authData.byteOffset, authData.length);
  const credentialEnd = CREDENTIAL_ID_AT + view.getUint16(53);
  if (credentialEnd > authData.length) throw new Error("auth_data_short");
  const key = decodeItem(authData, credentialEnd); // the COSE public key
  if (!(key.value instanceof Map)) throw new Error("auth_data_key");
  return {
    rpIdHash: authData.subarray(0, 32),
    counter: view.getUint32(33),
    aaguid: authData.subarray(37, 53),
    credentialId: authData.subarray(CREDENTIAL_ID_AT, credentialEnd),
    extensions: trailingExtensions(authData, key.next),
  };
}

/**
 * Step 4: the value of the credential certificate's nonce extension is a DER sequence holding one octet
 * string. Apple's sample wraps that octet string in a [1] tag; both spellings are read. Null when absent.
 */
export function nonceFromCertificate(certificate) {
  const extension = certificate.extensions.get(NONCE_EXTENSION_OID);
  if (!extension) return null;
  try {
    const sequence = readTlv(extension.value, 0);
    if (sequence.tag !== 0x30 || sequence.end !== extension.value.length) return null;
    let inner = children(extension.value, sequence);
    if (inner.length === 1 && inner[0].tag === 0xa1) inner = children(extension.value, inner[0]);
    if (inner.length !== 1 || inner[0].tag !== 0x04) return null;
    return extension.value.subarray(inner[0].start, inner[0].end);
  } catch {
    return null;
  }
}

/**
 * Steps 2-11 for an already chain-checked credential certificate. `clientDataHash` is what the app passed
 * to `attestKey`. Returns `{ ok: true, publicKey, validationCategory... }` or `{ ok: false, error }`.
 */
export async function verifyStatement({ credential, authData, clientDataHash, keyIdBytes, appId, environment, policy, cryptoImpl = webCrypto }) {
  // Steps 2-3: nonce = SHA-256(authData | clientDataHash).
  const nonce = await cryptoImpl.sha256(concatBytes(authData, clientDataHash));
  // Step 4: it must be the octet string in the credential certificate's extension.
  const certified = nonceFromCertificate(credential);
  if (!certified || !sameBytes(certified, nonce)) return fail("nonce_mismatch");
  // Step 5: the key identifier is the SHA-256 of the certificate's public key (X9.62 uncompressed point).
  if (credential.curve.name !== "P-256") return fail("key_id_mismatch");
  if (!sameBytes(await cryptoImpl.sha256(credential.publicKey), keyIdBytes)) return fail("key_id_mismatch");
  let parsed;
  try { parsed = parseAuthData(authData); } catch { return fail("bad_format"); }
  // Step 6: RP ID hash = SHA-256(App ID).
  if (!sameBytes(parsed.rpIdHash, await cryptoImpl.sha256(new TextEncoder().encode(appId)))) return fail("wrong_app");
  // Step 7: a fresh key has signed nothing.
  if (parsed.counter !== 0) return fail("counter_not_zero");
  // Step 8: the environment this relay is configured for.
  if (!AAGUID[environment]?.some((value) => sameBytes(parsed.aaguid, value))) return fail("wrong_environment");
  // Step 9: credentialId = key identifier.
  if (!sameBytes(parsed.credentialId, keyIdBytes)) return fail("credential_id_mismatch");
  // Steps 10-11: apple_validation_category_01 and apple_bundle_version_01.
  const extensionError = checkAppExtensions(parsed.extensions, ATTESTATION_EXTENSION_KEYS, policy);
  if (extensionError) return fail(extensionError);
  return { ok: true, publicKey: credential.publicKey };
}

/**
 * Checks one attestation object. `keyId` is the base64 key identifier from `generateKey`, `challenge` the
 * relay's one-time challenge (base64url, 32 bytes; the app passes SHA-256(challenge bytes) to `attestKey`),
 * `rootCertificate` the DER trust anchor from configuration.
 * Returns `{ ok: true, publicKey, receipt }` (65-byte point) or `{ ok: false, error }`.
 */
export async function verifyAttestation({ attestation, keyId, challenge, appId, environment, rootCertificate, policy, now, cryptoImpl = webCrypto }) {
  const keyIdBytes = fromBase64(keyId), challengeBytes = fromBase64(challenge);
  // One spelling per key: the standard base64 that DeviceCheck returns. Another spelling of the same bytes
  // would register the same key under a second ID with its own daily allowance.
  if (!keyIdBytes || keyIdBytes.length !== KEY_ID_BYTES || toBase64(keyIdBytes) !== keyId) return fail("bad_key_id");
  if (!challengeBytes || challengeBytes.length !== CHALLENGE_BYTES) return fail("challenge_invalid");
  if (!(rootCertificate instanceof Uint8Array)) return fail("no_trust_anchor");
  let decoded;
  try { decoded = decodeAttestation(attestation); } catch { return fail("bad_format"); }
  // Step 1: x5c holds the credential certificate and its intermediate(s), valid up to the configured root.
  const credential = await verifyChain({ chain: decoded.x5c, root: rootCertificate, now, cryptoImpl });
  if (!credential) return fail("bad_chain");
  const clientDataHash = await cryptoImpl.sha256(challengeBytes);
  const checked = await verifyStatement({ credential, authData: decoded.authData, clientDataHash, keyIdBytes, appId, environment, policy, cryptoImpl });
  return checked.ok ? { ...checked, receipt: decoded.receipt } : checked;
}

/**
 * The verifier `/v1/attest` calls, or null while the root certificate is missing, a placeholder or not a
 * certificate. `attest` is `relayConfig(env).attest`.
 */
export function attestationVerifierFor(attest, rootText, cryptoImpl = webCrypto) {
  // A placeholder ("REPLACE_...") or any other text that is not one certificate gives no verifier.
  const rootCertificate = certificateFromText(rootText);
  if (!attest || !rootCertificate) return null;
  return ({ keyId, attestation, challenge, appId, now }) => verifyAttestation({
    attestation, keyId, challenge, appId, now, cryptoImpl, rootCertificate, environment: attest.environment, policy: attest.policy,
  });
}
