// App Attest: challenge issue and one-time use, assertion signature, app binding, counter monotonicity.
// The steps were compared with Apple's documentation on 2026-11-30 (see the header of src/app-attest.js for
// what that page does not state). These tests prove the checks are enforced, not that a real device passes.
import assert from "node:assert/strict";
import test from "node:test";
import { CHALLENGE_TTL_MS, decodeAssertion, issueChallenge, verifyAssertion, webCrypto } from "../src/app-attest.js";
import { APP_ID, CHALLENGE_SECRET, NOW, authenticatorData, b64, cborAssertion, enc, makeAssertion, makeDevice, makeWorld, validBody } from "../support/helpers.mjs";

const BODY = enc("{\"hello\":1}");

/** One assertion check with a fresh challenge unless parts are overridden. */
async function check(w, overrides = {}) {
  const challenge = overrides.challenge ?? await w.newChallenge();
  const counter = overrides.counter ?? ++w.device.counter;
  const assertion = overrides.assertion ?? await makeAssertion({ device: w.device, appId: overrides.signedAppId, body: overrides.signedBody ?? BODY, challenge, counter, signWith: overrides.signWith });
  return verifyAssertion({
    store: w.store, secret: CHALLENGE_SECRET, now: overrides.now ?? w.now, appId: APP_ID, keyId: overrides.keyId ?? w.device.keyId, challenge, assertion, body: BODY,
    ...(overrides.cryptoImpl ? { cryptoImpl: overrides.cryptoImpl } : {}),
  });
}

test("a challenge is 32 signed bytes with a random nonce, lives five minutes and is not stored", async () => {
  const w = await makeWorld();
  const cryptoImpl = { ...webCrypto, random: (count) => new Uint8Array(count).fill(7) };
  const issued = await issueChallenge({ secret: CHALLENGE_SECRET, now: NOW, cryptoImpl });
  const bytes = Buffer.from(issued.challenge, "base64url");
  assert.equal(bytes.length, 32);
  assert.deepEqual([...bytes.subarray(0, 8)], new Array(8).fill(7), "the nonce comes from the injected source");
  assert.equal(Number(bytes.readBigUInt64BE(8)), NOW + CHALLENGE_TTL_MS);
  assert.equal(issued.expiresIn, 300);
  const a = await w.newChallenge(), b = await w.newChallenge();
  assert.notEqual(a, b);
  assert.equal(w.d1.count("challenges"), 0, "issuing writes nothing");
});

test("a challenge with a wrong signature, a moved expiry or another secret is rejected", async () => {
  const w = await makeWorld();
  const good = Buffer.from(await w.newChallenge(), "base64url");
  const flipped = Buffer.from(good); flipped[31] ^= 1;
  assert.equal((await check(w, { challenge: flipped.toString("base64url") })).error, "challenge_invalid", "MAC byte changed");
  const later = Buffer.from(good); later.writeBigUInt64BE(BigInt(NOW + 10 * CHALLENGE_TTL_MS), 8);
  assert.equal((await check(w, { challenge: later.toString("base64url") })).error, "challenge_invalid", "expiry moved");
  const foreign = (await issueChallenge({ secret: "another-secret-that-is-long-enough-000", now: NOW })).challenge;
  assert.equal((await check(w, { challenge: foreign })).error, "challenge_invalid", "signed by another secret");
  assert.equal(w.d1.count("challenges"), 0);
});

test("a valid assertion passes and stores the new counter", async () => {
  const w = await makeWorld();
  const result = await check(w, { counter: 5 });
  assert.equal(result.ok, true);
  assert.equal((await w.store.getDevice(w.device.keyId)).counter, 5);
});

test("a challenge works once: the same signed request replayed is rejected", async () => {
  const w = await makeWorld();
  const challenge = await w.newChallenge();
  const assertion = await makeAssertion({ device: w.device, body: BODY, challenge, counter: 1 });
  const once = { challenge, assertion };
  assert.equal((await check(w, once)).ok, true);
  assert.deepEqual(await check(w, once), { ok: false, error: "challenge_invalid" });
});

test("a replayed request is rejected by the relay and does not reach the model twice", async () => {
  const w = await makeWorld();
  const request = await w.request("/v1/subtitle/context-check", validBody());
  const copy = request.clone();
  assert.equal((await w.handle(request)).status, 200);
  const replay = await w.handle(copy);
  assert.deepEqual([replay.status, await replay.json()], [401, { error: "attestation_rejected", code: "attestation_rejected", reason: "challenge_invalid" }]);
  assert.equal(w.bedrock.calls.length, 1);
  assert.equal(w.d1.sum("daily_counts", "count"), 1);
});

test("a challenge the relay never issued, an expired one and a malformed one are rejected", async () => {
  const w = await makeWorld();
  const invented = Buffer.from(new Uint8Array(32).fill(9)).toString("base64url");
  assert.equal((await check(w, { challenge: invented })).error, "challenge_invalid");
  const old = await w.newChallenge();
  assert.equal((await check(w, { challenge: old, now: NOW + CHALLENGE_TTL_MS })).error, "challenge_invalid");
  const live = await w.newChallenge();
  assert.equal((await check(w, { challenge: live, now: NOW + CHALLENGE_TTL_MS - 1 })).ok, true, "still valid one millisecond before expiry");
  assert.equal((await verifyAssertion({ store: w.store, secret: CHALLENGE_SECRET, now: NOW, appId: APP_ID, keyId: w.device.keyId, challenge: "short", assertion: new Uint8Array(1), body: BODY })).error, "challenge_invalid");
});

test("a spent challenge stays spent when its text is re-encoded (padding, standard alphabet)", async () => {
  const w = await makeWorld();
  const challenge = await w.newChallenge();
  assert.equal((await check(w, { challenge })).ok, true);
  const standard = Buffer.from(challenge, "base64url").toString("base64"); // same 32 bytes, "+/" and "=" padding
  assert.notEqual(standard, challenge);
  for (const variant of [`${challenge}=`, standard]) {
    // The device signs again with a fresh counter, so only the one-time challenge check can refuse it.
    assert.deepEqual(await check(w, { challenge: variant }), { ok: false, error: "challenge_invalid" }, variant);
  }
  assert.equal(w.d1.count("challenges"), 1, "one row per challenge, whatever its spelling");
});

test("a failed check stores nothing: only a request that passed its signature spends its challenge", async () => {
  const w = await makeWorld();
  const challenge = await w.newChallenge();
  const stranger = await makeDevice();
  assert.equal((await check(w, { challenge, signWith: stranger.pair })).error, "bad_signature");
  assert.equal((await check(w, { challenge, keyId: stranger.keyId })).error, "unknown_device");
  assert.equal(w.d1.count("challenges"), 0, "an unauthenticated caller cannot add rows");
  assert.equal((await check(w, { challenge })).ok, true, "the device's own signed request still passes");
  assert.equal(w.d1.count("challenges"), 1);
  assert.equal((await check(w, { challenge })).error, "challenge_invalid", "and only once");
});

test("the signature must come from the stored device key and cover this exact body and challenge", async () => {
  const w = await makeWorld();
  const stranger = await makeDevice();
  assert.equal((await check(w, { signWith: stranger.pair })).error, "bad_signature", "another key");
  assert.equal((await check(w, { signedBody: enc("{\"hello\":2}") })).error, "bad_signature", "another body");
  const signedFor = await w.newChallenge(), sentWith = await w.newChallenge();
  const assertion = await makeAssertion({ device: w.device, body: BODY, challenge: signedFor, counter: 50 });
  assert.equal((await check(w, { challenge: sentWith, assertion })).error, "bad_signature", "another challenge");
  assert.equal((await w.store.getDevice(w.device.keyId)).counter, 0, "a rejected assertion never moves the counter");
});

test("the injected crypto decides: a verifier that says no rejects a well-formed assertion", async () => {
  const w = await makeWorld();
  const seen = [];
  const cryptoImpl = { ...webCrypto, verifyP256: async (input) => { seen.push(input); return false; } };
  assert.equal((await check(w, { cryptoImpl })).error, "bad_signature");
  assert.equal(seen[0].publicKey.length, 65);
  assert.equal(seen[0].message.length, 32);
  assert.equal((await check(w, { cryptoImpl: { ...webCrypto, verifyP256: async () => { throw new Error("boom"); } } })).error, "bad_signature");
});

test("an assertion made for another app is rejected", async () => {
  const w = await makeWorld();
  assert.equal((await check(w, { signedAppId: "OTHERTEAM0.com.example.other" })).error, "wrong_app");
});

test("the counter must strictly increase", async () => {
  const w = await makeWorld();
  assert.equal((await check(w, { counter: 3 })).ok, true);
  assert.equal((await check(w, { counter: 3 })).error, "counter_replay", "equal");
  assert.equal((await check(w, { counter: 2 })).error, "counter_replay", "lower");
  assert.equal((await check(w, { counter: 0 })).error, "counter_replay", "zero");
  assert.equal((await w.store.getDevice(w.device.keyId)).counter, 3);
  assert.equal((await check(w, { counter: 4 })).ok, true);
});

test("an unknown device and a malformed assertion are rejected", async () => {
  const w = await makeWorld();
  const stranger = await makeDevice();
  assert.equal((await check(w, { keyId: stranger.keyId })).error, "unknown_device");
  const authData = await authenticatorData(APP_ID, 9);
  for (const assertion of [
    new Uint8Array(0), enc("not cbor"), new Uint8Array(2_000),
    cborAssertion(new Uint8Array(70), authData.subarray(0, 36)), // authenticatorData one byte short
    Uint8Array.from([...cborAssertion(new Uint8Array(70), authData), 0]), // trailing byte
  ]) {
    assert.equal((await check(w, { assertion })).error, "bad_assertion");
  }
  assert.throws(() => decodeAssertion(Uint8Array.from([0xa1, 0x61, 0x61, 0x41, 0x00])), "a one-entry map");
});

test("the relay refuses a request without assertion headers or with a wrong one, before any work", async () => {
  const w = await makeWorld();
  const bare = new Request("https://relay.test/v1/subtitle/context-check", { method: "POST", headers: { "content-type": "application/json" }, body: JSON.stringify(validBody()) });
  const refused = await w.handle(bare);
  assert.deepEqual([refused.status, (await refused.json()).code], [401, "attestation_required"]);
  const stranger = await makeDevice();
  const forged = await w.check(validBody(), { signWith: stranger.pair });
  assert.deepEqual([forged.status, (await forged.json()).reason], [401, "bad_signature"]);
  const tampered = await w.check(validBody({ requestID: "req-2" }), { signedBody: enc(JSON.stringify(validBody())) });
  assert.deepEqual([tampered.status, (await tampered.json()).reason], [401, "bad_signature"]);
  assert.equal(w.bedrock.calls.length, 0);
  assert.equal(w.d1.sum("minute_counts", "count"), 0, "the gate was never reached");
});

test("key registration fails closed without an attestation verifier", async () => {
  const w = await makeWorld();
  const device = await makeDevice();
  const body = { keyId: device.keyId, attestation: b64(new Uint8Array(64)), challenge: await w.newChallenge() };
  const post = () => new Request("https://relay.test/v1/attest", { method: "POST", headers: { "content-type": "application/json" }, body: JSON.stringify(body) });
  const closed = await w.handle(post());
  assert.deepEqual([closed.status, (await closed.json()).code], [503, "attestation_unavailable"]);
  assert.equal(await w.store.getDevice(device.keyId), null);

  // With an injected verifier the route registers the key once and spends the challenge.
  const seen = [];
  const attestationVerifier = async (input) => { seen.push(input); return { ok: true, publicKey: device.publicKey }; };
  assert.equal((await w.handle(post(), { attestationVerifier })).status, 200);
  assert.equal(seen[0].appId, APP_ID);
  assert.deepEqual(await w.store.getDevice(device.keyId), { publicKey: Buffer.from(device.publicKey).toString("base64url"), counter: 0, entitledUntil: 0 });
  const replay = await w.handle(post(), { attestationVerifier });
  assert.deepEqual([replay.status, (await replay.json()).reason], [401, "challenge_invalid"]);
  body.challenge = await w.newChallenge();
  assert.equal((await w.handle(post(), { attestationVerifier })).status, 409, "a registered key is never replaced");
  body.challenge = await w.newChallenge();
  body.keyId = (await makeDevice()).keyId;
  const rejected = await w.handle(post(), { attestationVerifier: async () => ({ ok: false }) });
  assert.deepEqual([rejected.status, (await rejected.json()).reason], [401, "bad_attestation"]);
});

test("the challenge route hands out a signed challenge and stores nothing", async () => {
  const w = await makeWorld();
  const response = await w.handle(new Request("https://relay.test/v1/challenge", { method: "POST", headers: { "content-type": "application/json" }, body: "{}" }));
  const issued = await response.json();
  assert.equal(response.status, 200);
  assert.equal(response.headers.get("cache-control"), "no-store");
  assert.equal(Buffer.from(issued.challenge, "base64url").length, 32);
  assert.equal(w.d1.count("challenges"), 0);
  assert.equal((await check(w, { challenge: issued.challenge })).ok, true, "the issued challenge is accepted");
  assert.equal(await w.store.spendChallenge(issued.challenge, NOW + CHALLENGE_TTL_MS, NOW), false, "and was spent once");
});
