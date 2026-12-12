// Speech route (STTENG1212): Deepgram behind the same App Attest assertion and credit gate as feature 1.
import assert from "node:assert/strict";
import test from "node:test";
import { STT_LIMITS, deepgramURL, readTranscribeQuery, spendMicros } from "../src/speech-to-text.js";
import { NOW, enc, makeWorld } from "../support/helpers.mjs";

const PATH = "/v1/stt/transcribe?model=nova-3&language=multi&language_hint=ko&language_hint=en";
const WAV = enc("RIFF....WAVEfmt fake-audio-bytes");
const DEEPGRAM_KEY = "test-deepgram-key-not-real";

function fakeDeepgram({ status = 200, duration = 90, body } = {}) {
  const calls = [];
  const fetcher = async (url, init) => {
    calls.push({ url: String(url), headers: init.headers, bytes: init.body.length });
    const text = body ?? JSON.stringify({ metadata: { duration }, results: { channels: [] } });
    return new Response(text, { status });
  };
  return { calls, fetcher };
}

async function sttWorld({ entitled = true, env = { DEEPGRAM_API_KEY: DEEPGRAM_KEY }, deepgram = fakeDeepgram() } = {}) {
  const w = await makeWorld({ entitled, env });
  w.deepgram = deepgram;
  w.stt = (opts = {}) => w.send(opts.path ?? PATH, opts.body ?? WAV, {
    contentType: "audio/wav", ...opts, deps: { fetcher: deepgram.fetcher, ...opts.deps },
  });
  return w;
}

const codeOf = async (response) => [response.status, (await response.json()).code];

test("the app's query becomes one fixed Deepgram query, and every language hint survives", () => {
  const query = readTranscribeQuery(`https://relay.test${PATH}`);
  assert.equal(query.error, undefined);
  const target = new URL(deepgramURL(query));
  assert.equal(target.origin + target.pathname, "https://api.deepgram.com/v1/listen");
  assert.equal(target.searchParams.get("model"), "nova-3");
  assert.deepEqual(target.searchParams.getAll("language_hint"), ["ko", "en"]);
  assert.equal(target.searchParams.get("diarize"), null);
});

test("an unknown parameter, language or paid diarization is refused", () => {
  for (const [query, error] of [["callback=http://x", "bad_query"], ["language=fr", "bad_language"], ["diarize=true", "bad_query"], ["model=BAD MODEL", "bad_model"]]) {
    assert.equal(readTranscribeQuery(`https://relay.test/v1/stt/transcribe?${query}`).error, error, query);
  }
});

test("a signed WAV reaches Deepgram with the Worker secret and charges one day slot and the minutes", async () => {
  const w = await sttWorld();
  const response = await w.stt();
  assert.equal(response.status, 200);
  assert.equal(response.headers.get("x-finalier-audio-seconds"), "90");
  assert.equal((await response.json()).metadata.duration, 90);
  const [call] = w.deepgram.calls;
  assert.equal(call.headers.authorization, `Token ${DEEPGRAM_KEY}`);
  assert.equal(call.bytes, WAV.length);
  assert.equal(await w.store.dailyCount(w.device.keyId, "speech_to_text", new Date(NOW).toISOString().slice(0, 10)), 1);
  assert.equal((await w.store.monthSpend(new Date(NOW).toISOString().slice(0, 7))).micros, spendMicros(90));
});

test("only audio/wav is accepted on the speech route, and audio is refused on the JSON routes", async () => {
  const w = await sttWorld();
  assert.deepEqual(await codeOf(await w.stt({ contentType: "application/json" })), [415, "unsupported_media_type"]);
  assert.deepEqual(await codeOf(await w.send("/v1/subtitle/context-check", WAV, { contentType: "audio/wav" })), [415, "unsupported_media_type"]);
  assert.equal(w.deepgram.calls.length, 0);
});

test("without an assertion over the exact audio bytes nothing is sent", async () => {
  const w = await sttWorld();
  assert.deepEqual(await codeOf(await w.stt({ signedBody: enc("other audio") })), [401, "attestation_rejected"]);
  assert.equal(w.deepgram.calls.length, 0);
});

test("a device without Pro, or a relay without the Deepgram secret, never reaches Deepgram", async () => {
  const notEntitled = await sttWorld({ entitled: false });
  assert.deepEqual(await codeOf(await notEntitled.stt()), [403, "not_entitled"]);
  const noKey = await sttWorld({ env: {} });
  assert.deepEqual(await codeOf(await noKey.stt()), [503, "provider_not_configured"]);
  assert.equal(notEntitled.deepgram.calls.length + noKey.deepgram.calls.length, 0);
});

test("one call a minute: the second is refused before Deepgram", async () => {
  const w = await sttWorld();
  assert.equal((await w.stt()).status, 200);
  assert.deepEqual(await codeOf(await w.stt()), [429, "rate_limited"]);
  assert.equal(w.deepgram.calls.length, 1);
});

test("a provider failure charges nothing and returns only a stable code", async () => {
  const w = await sttWorld({ deepgram: fakeDeepgram({ status: 401, body: '{"err_msg":"account internals"}' }) });
  const response = await w.stt();
  const body = await response.json();
  assert.deepEqual([response.status, body.code, body.fallback], [502, "provider_error", "on_device"]);
  assert.equal(JSON.stringify(body).includes("account internals"), false);
  assert.equal(await w.store.dailyCount(w.device.keyId, "speech_to_text", new Date(NOW).toISOString().slice(0, 10)), 0);
  assert.equal((await w.store.monthSpend(new Date(NOW).toISOString().slice(0, 7))).micros, 0);
});

test("audio over 30 minutes is refused, but the minutes Deepgram billed go into the month ledger", async () => {
  const w = await sttWorld({ deepgram: fakeDeepgram({ duration: STT_LIMITS.maxAudioSeconds + 1 }) });
  assert.deepEqual(await codeOf(await w.stt()), [413, "audio_too_long"]);
  assert.equal(await w.store.dailyCount(w.device.keyId, "speech_to_text", new Date(NOW).toISOString().slice(0, 10)), 0);
  assert.equal((await w.store.monthSpend(new Date(NOW).toISOString().slice(0, 7))).micros, spendMicros(STT_LIMITS.maxAudioSeconds + 1));
});

test("the month cap shared with feature 1 stops speech before Deepgram", async () => {
  const w = await sttWorld();
  await w.store.addSpend(new Date(NOW).toISOString().slice(0, 7), 150 * 1_000_000, 0);
  assert.deepEqual(await codeOf(await w.stt()), [503, "budget_paused"]);
  assert.equal(w.deepgram.calls.length, 0);
});
