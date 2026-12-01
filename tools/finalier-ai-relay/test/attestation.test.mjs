// App Attest key registration. Step numbers are those of "Verify the attestation" in Apple's
// "Validating apps that connect to your server". Every certificate here hangs under a root generated in the
// test; Apple's root is never used. These tests prove each step is enforced, not that a real device passes.
import assert from "node:assert/strict";
import test from "node:test";
import { verifyAssertion } from "../src/app-attest.js";
import { AAGUID, attestationVerifierFor, decodeAttestation, nonceFromCertificate, parseAuthData, verifyAttestation } from "../src/attestation.js";
import { parseCertificate } from "../src/x509.js";
import {
  DAY, DEVELOPMENT_AAGUID, POLICY, appExtensions, assertionExtensions, basicConstraints, cbor, extension, makeAttestation, makePki, pem, randomChallenge,
} from "../support/attest-helpers.mjs";
import { APP_ID, NOW, b64, b64url, enc, makeAssertion, makeDevice, makeWorld, seq, sha256, tlv, validBody } from "../support/helpers.mjs";

/** Builds an attestation with `options` and checks it; `overrides` replace verifier inputs. */
async function attest(options = {}, overrides = {}) {
  const made = await makeAttestation(options);
  const result = await verifyAttestation({
    attestation: made.attestation, keyId: made.keyId, challenge: made.challenge, appId: APP_ID, environment: "production",
    rootCertificate: made.pki.rootCert, policy: POLICY, now: NOW, ...overrides,
  });
  return { made, result };
}
const errorOf = async (options, overrides) => (await attest(options, overrides)).result.error;

test("a well-formed attestation passes and yields the credential certificate's public key", async () => {
  const { made, result } = await attest();
  assert.equal(result.ok, true);
  assert.deepEqual([...result.publicKey], [...made.device.publicKey]);
  assert.deepEqual([...result.receipt], [...enc("test receipt")]);
});

// MARK: format

test("format: only the documented CBOR shape is read", async () => {
  assert.equal(await errorOf({ fmt: "packed" }), "bad_format");
  assert.equal(await errorOf({ trailing: [0] }), "bad_format");
  assert.equal(await errorOf({ extra: [[cbor.text("more"), cbor.uint(1)]] }), "bad_format");
  assert.equal(await errorOf({ statementExtra: [[cbor.text("more"), cbor.uint(1)]] }), "bad_format");
  assert.equal(await errorOf({}, { attestation: enc("not cbor") }), "bad_format");
  const { made } = await attest();
  const decoded = decodeAttestation(made.attestation);
  assert.equal(decoded.x5c.length, 2);
  assert.equal(decoded.authData.length, made.authData.length);
});

// MARK: step 1, certificate chain

test("step 1: a credential certificate signed by another key is rejected", async () => {
  const stranger = await makePki();
  assert.equal(await errorOf({ leafSigner: stranger.midKey }), "bad_chain");
});

test("step 1: a chain that ends in another root is rejected", async () => {
  const other = await makePki();
  assert.equal(await errorOf({}, { rootCertificate: other.rootCert }), "bad_chain");
  // The attacker's own complete chain, root included in x5c, still does not reach the configured root.
  const ours = await makePki();
  assert.equal(await errorOf({ pki: other, x5c: (leaf, pki) => [leaf, pki.midCert, pki.rootCert] }, { rootCertificate: ours.rootCert }), "bad_chain");
});

test("step 1: the intermediate must be signed by the root", async () => {
  const stranger = await makePki();
  assert.equal(await errorOf({ pki: await makePki({ midSigner: stranger.rootKey }) }), "bad_chain");
});

test("step 1: x5c must carry an intermediate; a credential certificate directly under the root is rejected", async () => {
  const pki = await makePki();
  const direct = { pki, leafSigner: pki.rootKey, leafIssuerName: "Test App Attestation Root CA", x5c: (leaf) => [leaf] };
  assert.equal(await errorOf(direct), "bad_chain");
  assert.equal(await errorOf({ x5c: () => [] }), "bad_chain");
  assert.equal(await errorOf({ x5c: (leaf, p) => [leaf, p.midCert, p.midCert, p.midCert, p.midCert] }), "bad_chain");
});

test("step 1: issuer and subject names must link", async () => {
  assert.equal(await errorOf({ leafIssuerName: "Some Other CA" }), "bad_chain");
});

test("step 1: the issuing certificate must be a CA", async () => {
  assert.equal(await errorOf({ pki: await makePki({ midIsCA: false }) }), "bad_chain");
});

test("step 1: every certificate must be inside its validity period", async () => {
  assert.equal(await errorOf({ leafTo: NOW - 1000 }), "bad_chain", "expired credential certificate");
  assert.equal(await errorOf({ leafFrom: NOW + 60_000 }), "bad_chain", "credential certificate not yet valid");
  assert.equal(await errorOf({ pki: await makePki({ midTo: NOW - DAY }) }), "bad_chain", "expired intermediate");
  assert.equal(await errorOf({ pki: await makePki({ rootTo: NOW - DAY }) }), "bad_chain", "expired root");
  assert.equal((await attest({ leafFrom: NOW, leafTo: NOW })).result.ok, true, "both bounds are inclusive");
});

test("step 1: a critical extension this code does not understand is rejected", async () => {
  const unknown = (critical) => extension("1.2.3.4.5", tlv(0x05, []), critical);
  assert.equal(await errorOf({ leafExtensions: [unknown(true)] }), "bad_chain");
  assert.equal((await attest({ leafExtensions: [unknown(false)] })).result.ok, true);
  assert.equal(await errorOf({ pki: await makePki({ midExtensions: [unknown(true)] }) }), "bad_chain");
});

test("step 1: the signed algorithm field must be the one the signature uses", async () => {
  assert.equal(await errorOf({ leafInnerSignatureOid: "1.2.840.10045.4.3.2" }), "bad_chain");
});

test("step 1: without a root certificate nothing is trusted", async () => {
  assert.equal(await errorOf({}, { rootCertificate: undefined }), "no_trust_anchor");
});

// MARK: steps 2-4, nonce

test("steps 2-4: the certificate nonce must be SHA-256(authData | SHA-256(challenge))", async () => {
  assert.equal(await errorOf({ signedChallenge: randomChallenge() }), "nonce_mismatch", "made for another challenge");
  assert.equal(await errorOf({ nonceExtension: null }), "nonce_mismatch", "no nonce extension");
  assert.equal(await errorOf({ nonceExtension: (nonce) => seq(tlv(0xa1, tlv(0x04, nonce.subarray(0, 31)))) }), "nonce_mismatch", "short nonce");
  assert.equal(await errorOf({ nonceExtension: (nonce) => tlv(0x04, nonce) }), "nonce_mismatch", "not a sequence");
  assert.equal(await errorOf({ nonceExtension: (nonce) => seq(tlv(0x04, nonce), tlv(0x04, nonce)) }), "nonce_mismatch", "two octet strings");
  assert.equal((await attest({ nonceExtension: (nonce) => seq(tlv(0x04, nonce)) })).result.ok, true, "the octet string directly in the sequence");
});

test("steps 2-4: the nonce covers the authenticator data, so editing authData after signing is caught", async () => {
  const { made } = await attest();
  const at = Buffer.from(made.attestation).indexOf(Buffer.from(made.authData));
  const edited = Uint8Array.from(made.attestation);
  edited[at + 36] = 1; // counter low byte
  const result = await verifyAttestation({
    attestation: edited, keyId: made.keyId, challenge: made.challenge, appId: APP_ID, environment: "production", rootCertificate: made.pki.rootCert, policy: POLICY, now: NOW,
  });
  assert.equal(result.error, "nonce_mismatch");
});

test("step 4 reader: the nonce is read from the credential certificate's extension", async () => {
  const { made } = await attest();
  const nonce = nonceFromCertificate(parseCertificate(made.leafCert));
  assert.equal(nonce.length, 32);
  assert.equal(nonceFromCertificate(parseCertificate(made.pki.midCert)), null);
});

// MARK: step 5, key identifier

test("step 5: the key identifier must be the SHA-256 of the certified public key", async () => {
  // The certificate certifies another key; credentialId and keyId agree with each other, so only step 5 can object.
  const other = await makeDevice();
  assert.equal(await errorOf({ certifiedKey: other.pair }), "key_id_mismatch");
});

test("step 5: the key identifier must be 32 bytes in standard base64, one spelling per key", async () => {
  const { made } = await attest();
  const input = (keyId) => verifyAttestation({
    attestation: made.attestation, keyId, challenge: made.challenge, appId: APP_ID, environment: "production", rootCertificate: made.pki.rootCert, policy: POLICY, now: NOW,
  });
  const bytes = Buffer.from(made.keyId, "base64");
  assert.equal((await input(made.keyId)).ok, true);
  assert.equal((await input(bytes.toString("base64").replace(/=+$/, ""))).error, "bad_key_id", "unpadded");
  assert.equal((await input(b64(bytes.subarray(0, 31)))).error, "bad_key_id", "short");
  // A key whose ID spells differently in URL-safe base64 must not register twice.
  let device = await makeDevice();
  while (!/[+/]/.test(device.keyId)) device = await makeDevice();
  const second = await makeAttestation({ device });
  const urlSafe = b64url(Buffer.from(device.keyId, "base64"));
  assert.equal((await verifyAttestation({
    attestation: second.attestation, keyId: urlSafe, challenge: second.challenge, appId: APP_ID, environment: "production", rootCertificate: second.pki.rootCert, policy: POLICY, now: NOW,
  })).error, "bad_key_id");
});

// MARK: steps 6-9, authenticator data

test("step 6: the RP ID hash must be SHA-256 of this relay's App ID", async () => {
  assert.equal(await errorOf({ appId: "OTHERTEAM0.com.example.other" }), "wrong_app");
});

test("step 7: the counter must be 0", async () => {
  assert.equal(await errorOf({ counter: 1 }), "counter_not_zero");
  assert.equal(await errorOf({ counter: 0x01000000 }), "counter_not_zero");
});

test("step 8: the aaguid must be the configured environment's", async () => {
  assert.equal(await errorOf({ aaguid: DEVELOPMENT_AAGUID }), "wrong_environment", "development key at a production relay");
  assert.equal(await errorOf({}, { environment: "development" }), "wrong_environment", "production key at a development relay");
  assert.equal((await attest({ aaguid: DEVELOPMENT_AAGUID }, { environment: "development" })).result.ok, true);
  assert.equal(await errorOf({ aaguid: new Uint8Array(16) }), "wrong_environment");
  assert.equal(await errorOf({}, { environment: "staging" }), "wrong_environment", "an unknown environment name trusts nothing");
  // Apple's two pages name two development values; a development relay takes both, a production relay neither.
  assert.equal((await attest({ aaguid: enc("appattestsandbox") }, { environment: "development" })).result.ok, true);
  assert.equal(await errorOf({ aaguid: enc("appattestsandbox") }), "wrong_environment");
  assert.deepEqual(AAGUID.development.map((value) => Buffer.from(value).toString("latin1")), ["appattestdevelop", "appattestsandbox"]);
  assert.deepEqual(AAGUID.production.map((value) => Buffer.from(value).toString("hex")), [`${Buffer.from("appattest").toString("hex")}${"00".repeat(7)}`]);
});

test("step 9: the credentialId must be the key identifier", async () => {
  assert.equal(await errorOf({ credentialId: await sha256(enc("another key")) }), "credential_id_mismatch");
  assert.equal(await errorOf({ credentialId: new Uint8Array(16) }), "credential_id_mismatch", "wrong length");
});

test("authenticator data that is cut short or has stray bytes after the key is rejected", async () => {
  assert.equal(await errorOf({ extensions: Uint8Array.from([0x01, 0x02]) }), "bad_format");
  assert.equal(await errorOf({ extensions: Uint8Array.from([...appExtensions(), 0]) }), "bad_format");
  const { made } = await attest();
  const parsed = parseAuthData(made.authData);
  assert.equal(parsed.counter, 0);
  assert.equal(parsed.credentialId.length, 32);
  assert.equal(parsed.extensions.get("apple_bundle_version_01"), "379");
  assert.throws(() => parseAuthData(made.authData.subarray(0, 60)));
});

// MARK: steps 10-11, extensions

test("step 10: the validation category must be one the relay accepts", async () => {
  assert.equal((await attest({ extensions: appExtensions({ category: 2 }) })).result.ok, true, "TestFlight");
  assert.equal(await errorOf({ extensions: appExtensions({ category: 3 }) }), "validation_category", "development signing is not in the policy");
  assert.equal(await errorOf({ extensions: appExtensions({ category: 0 }) }), "validation_category");
  assert.equal(await errorOf({ extensions: appExtensions({ category: cbor.text("4") }) }), "validation_category", "wrong type");
  assert.equal(await errorOf({ extensions: appExtensions({ category: cbor.bytes([4, 0]) }) }), "validation_category", "wrong width");
  // Categories 0 and 7-9 are never acceptable, whatever the policy says.
  const loose = { ...POLICY, validationCategories: [0, 4, 7, 8, 9] };
  for (const category of [0, 7, 8, 9]) assert.equal(await errorOf({ extensions: appExtensions({ category }) }, { policy: loose }), "validation_category");
});

test("step 11: the bundle version must be a version string, and not below the configured minimum", async () => {
  assert.equal(await errorOf({ extensions: appExtensions({ version: "" }) }), "bundle_version");
  assert.equal(await errorOf({ extensions: appExtensions({ version: "1.0-beta" }) }), "bundle_version");
  assert.equal(await errorOf({ extensions: appExtensions({ version: cbor.uint(3) }) }), "bundle_version", "wrong type");
  const minimum = { ...POLICY, minBundleVersion: "379" };
  assert.equal(await errorOf({ extensions: appExtensions({ version: "378" }) }, { policy: minimum }), "bundle_version");
  assert.equal(await errorOf({ extensions: appExtensions({ version: "99.9" }) }, { policy: minimum }), "bundle_version", "numeric, not text, order");
  assert.equal((await attest({ extensions: appExtensions({ version: "379" }) }, { policy: minimum })).result.ok, true);
  assert.equal((await attest({ extensions: appExtensions({ version: "1000.1" }) }, { policy: minimum })).result.ok, true);
});

test("steps 10-11: an attestation without the extensions is refused when the relay requires them", async () => {
  const none = { extensions: new Uint8Array(0) };
  assert.equal(await errorOf(none), "extensions_missing");
  assert.equal((await attest(none, { policy: { ...POLICY, requireExtensions: false } })).result.ok, true);
  assert.equal(await errorOf({ extensions: cbor.map([]) }), "validation_category", "an empty dictionary is not 'absent'");
});

// MARK: the route and its configuration

const post = (body) => new Request("https://relay.test/v1/attest", { method: "POST", headers: { "content-type": "application/json" }, body: JSON.stringify(body) });

test("registration is refused while the root certificate is a placeholder, missing or not a certificate", async () => {
  const pki = await makePki();
  for (const root of [undefined, "", "REPLACE_WITH_APPLE_APP_ATTEST_ROOT_CA_PEM", "not a certificate", b64(enc("x".repeat(200))), pem(pki.rootCert).slice(0, 300)]) {
    const w = await makeWorld({ env: { APP_ATTEST_ROOT_CA_PEM: root } });
    const made = await makeAttestation({ pki, challenge: await w.newChallenge() });
    const response = await w.handle(post({ keyId: made.keyId, attestation: b64(made.attestation), challenge: made.challenge }));
    assert.deepEqual([response.status, (await response.json()).code], [503, "attestation_unavailable"], String(root).slice(0, 20));
    assert.equal(await w.store.getDevice(made.keyId), null);
    assert.equal(attestationVerifierFor({ environment: "production", policy: POLICY }, root), null);
  }
});

test("with the root configured, the relay registers an attested key and then accepts its assertions", async () => {
  const pki = await makePki();
  for (const rootText of [pem(pki.rootCert), b64(pki.rootCert)]) {
    const w = await makeWorld({ env: { APP_ATTEST_ROOT_CA_PEM: rootText, APP_ATTEST_REQUIRE_EXTENSIONS: "true" } });
    const made = await makeAttestation({ pki, challenge: await w.newChallenge() });
    const body = { keyId: made.keyId, attestation: b64(made.attestation), challenge: made.challenge };
    const response = await w.handle(post(body));
    assert.deepEqual([response.status, await response.json()], [200, { registered: true }]);
    assert.deepEqual(await w.store.getDevice(made.keyId), { publicKey: b64url(made.device.publicKey), counter: 0, entitledUntil: 0 });

    const replay = await w.handle(post(body));
    assert.deepEqual([replay.status, (await replay.json()).reason], [401, "challenge_invalid"], "the challenge is spent");

    const challenge = await w.newChallenge(), requestBody = enc("{}");
    const assertion = await makeAssertion({ device: made.device, body: requestBody, challenge, counter: 1, extensions: assertionExtensions() });
    const checked = await verifyAssertion({ store: w.store, secret: w.secret, now: NOW, appId: APP_ID, keyId: made.keyId, challenge, assertion, body: requestBody, extensionPolicy: POLICY });
    assert.equal(checked.ok, true);
  }
});

test("the relay answers 401 with the failed step when an attestation does not verify, and stores nothing", async () => {
  const pki = await makePki(), other = await makePki();
  const w = await makeWorld({ env: { APP_ATTEST_ROOT_CA_PEM: pem(pki.rootCert) } });
  const cases = [
    [{ pki: other }, "bad_chain"],
    [{ pki, counter: 2 }, "counter_not_zero"],
    [{ pki, aaguid: DEVELOPMENT_AAGUID }, "wrong_environment"],
    [{ pki, extensions: appExtensions({ category: 3 }) }, "validation_category"],
  ];
  for (const [options, step] of cases) {
    const made = await makeAttestation({ ...options, challenge: await w.newChallenge() });
    const response = await w.handle(post({ keyId: made.keyId, attestation: b64(made.attestation), challenge: made.challenge }));
    assert.deepEqual([response.status, await response.json()], [401, { error: "attestation_rejected", code: "attestation_rejected", reason: "bad_attestation", step }]);
    assert.equal(await w.store.getDevice(made.keyId), null);
  }
  // Made for a challenge other than the one presented.
  const made = await makeAttestation({ pki });
  const response = await w.handle(post({ keyId: made.keyId, attestation: b64(made.attestation), challenge: await w.newChallenge() }));
  assert.deepEqual([response.status, (await response.json()).step], [401, "nonce_mismatch"]);
});

test("the relay is not configured while the App Attest environment or extension policy is a placeholder or misspelled", async () => {
  const bad = [
    { APP_ATTEST_ENVIRONMENT: "REPLACE_WITH_PRODUCTION_OR_DEVELOPMENT" }, { APP_ATTEST_ENVIRONMENT: "Production" }, { APP_ATTEST_ENVIRONMENT: undefined },
    { APP_ATTEST_VALIDATION_CATEGORIES: "REPLACE_WITH_ALLOWED_VALIDATION_CATEGORIES" }, { APP_ATTEST_VALIDATION_CATEGORIES: "" },
    { APP_ATTEST_VALIDATION_CATEGORIES: "4,7" }, { APP_ATTEST_VALIDATION_CATEGORIES: "0" }, { APP_ATTEST_VALIDATION_CATEGORIES: "4,x" },
    { APP_ATTEST_REQUIRE_EXTENSIONS: "yes" }, { APP_ATTEST_REQUIRE_EXTENSIONS: undefined }, { APP_ATTEST_MIN_BUNDLE_VERSION: "v1" },
  ];
  const challenge = () => new Request("https://relay.test/v1/challenge", { method: "POST", headers: { "content-type": "application/json" }, body: "{}" });
  for (const env of bad) {
    const w = await makeWorld({ env });
    const response = await w.handle(challenge());
    assert.deepEqual([response.status, (await response.json()).code], [503, "not_configured"], JSON.stringify(env));
  }
  const good = await makeWorld({ env: { APP_ATTEST_ENVIRONMENT: "development", APP_ATTEST_VALIDATION_CATEGORIES: " 3 , 2", APP_ATTEST_MIN_BUNDLE_VERSION: "1.0" } });
  assert.equal((await good.handle(challenge())).status, 200);
});

// MARK: assertion steps 7-8

test("assertion steps 7-8: extensions in an assertion follow the relay's policy", async () => {
  const w = await makeWorld({ env: { APP_ATTEST_MIN_BUNDLE_VERSION: "379" } });
  const withExtensions = async (extensions) => {
    const bytes = enc(JSON.stringify(validBody()));
    const challenge = await w.newChallenge();
    const assertion = await makeAssertion({ device: w.device, body: bytes, challenge, counter: ++w.device.counter, extensions });
    return w.send("/v1/subtitle/context-check", bytes, { challenge, assertion });
  };
  assert.equal((await w.check()).status, 200, "none sent, none required");
  assert.equal((await withExtensions(assertionExtensions({ category: 4 }))).status, 200);
  const reasonOf = async (extensions) => { const r = await withExtensions(extensions); return [r.status, (await r.json()).reason]; };
  assert.deepEqual(await reasonOf(assertionExtensions({ category: 3 })), [401, "validation_category"]);
  assert.deepEqual(await reasonOf(assertionExtensions({ version: "378" })), [401, "bundle_version"]);
  assert.deepEqual(await reasonOf(appExtensions()), [401, "validation_category"], "attestation key names are not the assertion's");
  assert.deepEqual(await reasonOf(Uint8Array.from([...assertionExtensions(), 0])), [401, "bad_assertion"], "trailing byte");
  assert.deepEqual(await reasonOf(Uint8Array.from([0x05])), [401, "bad_assertion"], "not a dictionary");
  assert.equal(w.bedrock.calls.length, 2);

  const strict = await makeWorld({ env: { APP_ATTEST_REQUIRE_EXTENSIONS: "true" } });
  const refused = await strict.check();
  assert.deepEqual([refused.status, (await refused.json()).reason], [401, "extensions_missing"]);
  assert.equal((await strict.store.getDevice(strict.device.keyId)).counter, 0, "a refused assertion does not move the counter");
});

test("assertion steps 7-8: called without a policy, an assertion that carries extensions is refused", async () => {
  const w = await makeWorld();
  const challenge = await w.newChallenge(), body = enc("{}");
  const assertion = await makeAssertion({ device: w.device, body, challenge, counter: 1, extensions: assertionExtensions() });
  assert.equal((await verifyAssertion({ store: w.store, secret: w.secret, now: NOW, appId: APP_ID, keyId: w.device.keyId, challenge, assertion, body })).error, "validation_category");
});
