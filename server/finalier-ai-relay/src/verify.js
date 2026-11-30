// Apple App Attest verification — the one server gate that is not finished.
//
// This module fails closed on purpose. It never accepts an unverified
// attestation, and the only acceptance path is `ENVIRONMENT === "dev"`, which
// the deploy rules refuse for the production Worker (README.md, "Deploy gates").
//
// What the production verifier must do, and why it is not guessed here:
//   1. CBOR-decode the attestation object into authData and attStmt.x5c.
//   2. Validate the x5c chain (credCert ← intermediate ← Apple App Attestation
//      Root CA) and that the root is the pinned Apple root.
//   3. Check the nonce extension (OID 1.2.840.113635.100.8.2) equals
//      SHA-256(authData ‖ SHA-256(challenge)).
//   4. Check rpIdHash == SHA-256(`${APP_TEAM_ID}.${APP_BUNDLE_ID}`), counter 0
//      and the environment's aaguid.
//   5. Export credCert's P-256 public key as SPKI DER for the assertion path.
// An assertion is verified as ECDSA-P256 over SHA-256(payloadHash ‖ nonce) with
// the stored public key, and its counter must increase.
//
// Shipping a partially implemented version of this checksum logic would look
// like protection without providing it, so this file returns
// `attest_verifier_missing` until that work is done and reviewed.

const isDev = (environment) => environment === "dev";

export async function verifyAttestation(input) {
  if (isDev(input.environment)) {
    // Dev only: lets a simulator or a test device exercise the Deepgram route
    // with a key in a non-production Worker. The production Worker must not set
    // ENVIRONMENT=dev.
    return { ok: true, publicKey: null, counter: 0, dev: true };
  }
  return { ok: false, error: "attest_verifier_missing" };
}

export async function verifyAssertion(input) {
  if (isDev(input.environment)) {
    return { ok: true, counter: Number(input.counter ?? 0) + 1, dev: true };
  }
  return { ok: false, error: "attest_verifier_missing" };
}
