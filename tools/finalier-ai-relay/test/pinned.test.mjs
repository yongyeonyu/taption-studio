// The pinned BOKKI modules still behave as they did where they came from (adapted from trip-relay
// test/bedrock.test.mjs and test/app-store.test.mjs; the route-level cases there belong to BOKKI and are not copied).
import assert from "node:assert/strict";
import test from "node:test";
import { AI_PRICING, estimateMicros, spendOf } from "../src/pinned/ai-pricing.js";
import { derSignatureToRaw, parseCertificate, verifySignedTransaction } from "../src/pinned/app-store.js";
import { bedrockConfig, canonicalUri, converse, converseUrl, readOutput, signRequest } from "../src/pinned/bedrock.js";
import { NOW, chain, int, jws, seq, subscription } from "../support/helpers.mjs";

// The public example credentials from the AWS SigV4 documentation (not a real account) and its get-vanilla / post-vanilla vectors.
const DOC_KEY = { accessKeyId: "AKIDEXAMPLE", secretAccessKey: "wJalrXUtnFEMI/K7MDENG+bPxRfiCYEXAMPLEKEY" };
const DOC_TIME = Date.UTC(2015, 7, 30, 12, 36, 0);

test("SigV4 matches the AWS get-vanilla and post-vanilla test vectors", async () => {
  const get = await signRequest({ method: "GET", url: "https://example.amazonaws.com/", region: "us-east-1", service: "service", ...DOC_KEY, now: DOC_TIME });
  assert.equal(get.authorization, "AWS4-HMAC-SHA256 Credential=AKIDEXAMPLE/20150830/us-east-1/service/aws4_request, SignedHeaders=host;x-amz-date, Signature=5fa00fa31553b73ebf1942676e86291e8372ff2a2260956d9b8aae1d763fbf31");
  const post = await signRequest({ method: "POST", url: "https://example.amazonaws.com/", region: "us-east-1", service: "service", ...DOC_KEY, now: DOC_TIME });
  assert.match(post.authorization, /Signature=5da7c1a2acd57cee7505fc6676e4e544621c30862966e37dddb68e92efbe5d6b$/);
});

test("model ids with a colon are encoded once in the URL and twice in the canonical path", () => {
  const url = converseUrl({ region: "us-east-1", modelId: "us.amazon.nova-lite-v1:0" });
  assert.equal(url, "https://bedrock-runtime.us-east-1.amazonaws.com/model/us.amazon.nova-lite-v1%3A0/converse");
  assert.equal(canonicalUri(new URL(url).pathname), "/model/us.amazon.nova-lite-v1%253A0/converse");
});

test("the signature changes with the body, and the secret key is never in a header", async () => {
  const base = { method: "POST", url: "https://bedrock-runtime.us-east-1.amazonaws.com/model/x/converse", region: "us-east-1", service: "bedrock", ...DOC_KEY, now: DOC_TIME };
  const a = await signRequest({ ...base, body: "{}" });
  const b = await signRequest({ ...base, body: "{\"a\":1}" });
  assert.notEqual(a.authorization, b.authorization);
  assert.equal(JSON.stringify(a).includes(DOC_KEY.secretAccessKey), false);
});

test("converse goes through the injected fetch, hides the upstream body and maps failures", async () => {
  const config = { accessKeyId: "TESTKEYID0000000", secretAccessKey: "test-secret-not-a-real-key", region: "us-east-1", modelId: "m" };
  const denied = await converse(config, { messages: [] }, { fetcher: async () => new Response("{\"message\":\"key TESTKEYID0000000 is not authorized\"}", { status: 403, headers: { "x-amzn-errortype": "AccessDeniedException:http://internal/" } }) });
  assert.deepEqual(denied, { ok: false, status: 502, error: "upstream_denied", upstreamStatus: 403, upstreamType: "AccessDeniedException" });
  assert.deepEqual(await converse(config, { messages: [] }, { fetcher: async () => new Response("{}", { status: 429 }) }), { ok: false, status: 429, error: "upstream_throttled" });
  assert.deepEqual(await converse(config, { messages: [] }, { fetcher: async () => { throw new Error("dns"); } }), { ok: false, status: 502, error: "upstream_failed" });
  assert.deepEqual(await converse(config, { messages: [] }, { fetcher: async () => new Response("not json", { status: 200 }) }), { ok: false, status: 502, error: "upstream_bad_json" });
  assert.deepEqual(readOutput({ usage: { inputTokens: 3.4, outputTokens: -1 } }).usage, { inputTokens: 3, outputTokens: 0 });
  assert.equal(bedrockConfig({ AWS_ACCESS_KEY_ID: "a", AWS_SECRET_ACCESS_KEY: "b", AWS_REGION: "nowhere" }), null);
});

test("pricing: a known model is estimated in micro-dollars, an unknown one is never guessed", () => {
  assert.deepEqual(Object.keys(AI_PRICING), ["us.amazon.nova-lite-v1:0"]);
  assert.equal(estimateMicros("us.amazon.nova-lite-v1:0", { inputTokens: 9_500, outputTokens: 500 }), 690);
  assert.equal(estimateMicros("unknown-model", { inputTokens: 1, outputTokens: 1 }), null);
  assert.deepEqual(spendOf([{ model: "us.amazon.nova-lite-v1:0", usage: { inputTokens: 1_000, outputTokens: 0 } }, { model: "x", usage: {} }]), { micros: 60, unknown: 1 });
});

test("signed transaction: certificate fields are read and the chain rules hold", async () => {
  const made = await chain();
  const cert = parseCertificate(Buffer.from(made.x5c[0], "base64"));
  assert.equal(cert.curve[0], "P-256");
  assert.ok(cert.extensions.includes("1.2.840.113635.100.6.11.1"));
  assert.deepEqual([...derSignatureToRaw(seq(int([0, 0, 1]), int([0xff])), 4)], [0, 0, 0, 1, 0, 0, 0, 0xff]);
  const good = await jws(made, subscription());
  assert.equal((await verifySignedTransaction(good, { now: NOW, rootSha256: made.rootSha256 })).ok, true);
  assert.equal((await verifySignedTransaction(good, { now: NOW })).error, "untrusted_root");
  assert.equal((await verifySignedTransaction(good, { now: NOW + 2 * 365 * 86_400_000, rootSha256: made.rootSha256 })).error, "cert_expired");
  const noMarker = await chain({ leafMarker: "1.2.3.4" });
  assert.equal((await verifySignedTransaction(await jws(noMarker, subscription()), { now: NOW, rootSha256: noMarker.rootSha256 })).error, "not_apple_cert");
  const skipped = await chain({ leafIssuer: "root" });
  assert.equal((await verifySignedTransaction(await jws(skipped, subscription()), { now: NOW, rootSha256: skipped.rootSha256 })).error, "bad_chain");
});
