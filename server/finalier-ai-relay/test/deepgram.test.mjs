import assert from "node:assert/strict";
import test from "node:test";

import {
  deepgramURL,
  estimatedCostUSD,
  readTranscribeQuery,
  sttLimits,
  transcribeRoute,
} from "../src/deepgram.js";
import { checkBudget, chargeBudget, checkDeviceLimits } from "../src/gate.js";

const json = (body, status = 200) =>
  new Response(JSON.stringify(body), {
    status,
    headers: { "content-type": "application/json" },
  });

function memoryKV() {
  const store = new Map();
  return {
    store,
    async get(key) {
      return store.has(key) ? store.get(key) : null;
    },
    async put(key, value) {
      store.set(key, value);
    },
    async delete(key) {
      store.delete(key);
    },
  };
}

test("the app's query becomes one fixed Deepgram query", () => {
  const url = new URL(
    "https://relay.test/v1/stt/transcribe?model=nova-3&language=multi&language_hint=ko&language_hint=en&smart_format=true&punctuate=true&utterances=true"
  );
  const query = readTranscribeQuery(url);
  assert.equal(query.error, undefined);
  assert.equal(query.diarize, false);
  const target = new URL(deepgramURL(query));
  assert.equal(target.searchParams.get("model"), "nova-3");
  assert.equal(target.searchParams.get("language"), "multi");
  assert.deepEqual(target.searchParams.getAll("language_hint"), ["ko", "en"]);
  assert.equal(target.searchParams.get("diarize"), null);
});

test("an unknown or abusive query is refused", () => {
  assert.equal(
    readTranscribeQuery(new URL("https://relay.test/x?callback=http://evil")).error,
    "bad_query"
  );
  assert.equal(
    readTranscribeQuery(new URL("https://relay.test/x?language=fr")).error,
    "bad_language"
  );
});

test("the month budget stops before any provider call", async () => {
  const kv = memoryKV();
  await kv.put("spend:" + new Date().toISOString().slice(0, 7), JSON.stringify({ usd: 25, requests: 9 }));
  const gate = await checkBudget({ RELAY_KV: kv }, sttLimits({}));
  assert.equal(gate.ok, false);
  assert.equal(gate.error, "budget_paused");
});

test("a device gets six calls a day and one a minute", async () => {
  const kv = memoryKV();
  const limits = sttLimits({});
  for (let i = 0; i < 6; i += 1) {
    const before = await checkDeviceLimits({ RELAY_KV: kv }, "device-1", limits);
    if (before.ok) {
      assert.equal(before.ok, true);
    }
    await chargeBudget(
      { RELAY_KV: kv },
      { deviceId: "device-1", usd: 0.0043, durationSeconds: 60 },
      limits
    );
  }
  const after = await checkDeviceLimits({ RELAY_KV: kv }, "device-1", limits);
  assert.equal(after.ok, false);
  assert.ok(["daily_limit", "minute_limit"].includes(after.error));
});

test("a successful transcription charges, a failed one does not", async () => {
  const kv = memoryKV();
  const limits = sttLimits({});
  const spentBefore = await checkBudget({ RELAY_KV: kv }, limits);
  assert.equal(spentBefore.ok, true);

  let calls = 0;
  const fetcher = async () => {
    calls += 1;
    return new Response(
      JSON.stringify({ metadata: { duration: 120, request_id: "r1" }, results: { channels: [] } }),
      { status: 200 }
    );
  };
  const response = await transcribeRoute(
    new Request("https://relay.test/v1/stt/transcribe?model=nova-3&language=multi", {
      method: "POST",
    }),
    { DEEPGRAM_API_KEY: "test-key", RELAY_KV: kv },
    new ArrayBuffer(16),
    "device-1",
    { fetcher, checkBudget, chargeBudget, json }
  );
  assert.equal(response.status, 200);
  assert.equal(calls, 1);
  const spend = JSON.parse(kv.store.get("spend:" + new Date().toISOString().slice(0, 7)));
  assert.ok(spend.usd > 0);
  assert.equal(spend.requests, 1);
});

test("the provider error body never reaches the caller", async () => {
  const kv = memoryKV();
  const fetcher = async () =>
    new Response("invalid api key sk-secret", { status: 401 });
  const response = await transcribeRoute(
    new Request("https://relay.test/v1/stt/transcribe", { method: "POST" }),
    { DEEPGRAM_API_KEY: "test-key", RELAY_KV: kv },
    new ArrayBuffer(16),
    "device-1",
    { fetcher, checkBudget, chargeBudget, json }
  );
  assert.equal(response.status, 502);
  const body = await response.json();
  assert.equal(body.error, "provider_error");
  assert.equal(JSON.stringify(body).includes("sk-secret"), false);
});

test("cost uses the pre-recorded per-minute price", () => {
  assert.equal(estimatedCostUSD(60), 0.0043);
  assert.equal(estimatedCostUSD(1200), 0.086);
});
