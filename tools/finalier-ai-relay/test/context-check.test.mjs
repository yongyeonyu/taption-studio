// Feature 1 contract: what the relay accepts, what it sends to Bedrock, and what it returns.
import assert from "node:assert/strict";
import test from "node:test";
import { PAYLOAD_LIMITS, buildConverseRequest, characterCount, readFindings, validateRequest } from "../src/context-check.js";
import { handle, relayConfig } from "../src/index.js";
import { CUE_A, CUE_B, MODEL_ID, fakeBedrock, fakeD1, makeEnv, makeWorld, toolAnswer, validBody } from "../support/helpers.mjs";

const reasonOf = async (response) => [response.status, (await response.json()).reason];

test("the v1 request the app encodes is accepted, with or without a language", () => {
  const full = validateRequest(validBody());
  assert.equal(full.ok, true);
  assert.equal(full.inputCharacters, characterCount("오늘은 파이널 이어 소개입니다") + characterCount("retension rate 를 봅니다") + 8);
  const { language, ...withoutLanguage } = validBody();
  assert.equal(validateRequest(withoutLanguage).request.language, null);
  assert.equal(characterCount("👨‍👩‍👧가"), 2, "characters are counted like Swift String.count");
});

test("no field exists for video, image, audio or project files: an unknown field rejects the request", async () => {
  for (const extra of [{ video: "AAAA" }, { image: "data:image/png;base64,AAAA" }, { audio: "AAAA" }, { projectFile: "x.finalier" }, { attachments: [] }, { maxTokens: 9_999 }, { model: "other" }]) {
    assert.deepEqual(validateRequest(validBody(extra)), { ok: false, error: "unknown_field" }, Object.keys(extra)[0]);
  }
  assert.equal(validateRequest(validBody({ cues: [{ id: CUE_A, text: "a", thumbnail: "AAAA" }] })).error, "unknown_field");
  const w = await makeWorld();
  assert.deepEqual(await reasonOf(await w.check(validBody({ video: "AAAA" }))), [422, "unknown_field"]);
  assert.equal(w.bedrock.calls.length, 0);
});

test("only JSON is accepted: media and form uploads are refused by content type", async () => {
  const w = await makeWorld();
  for (const contentType of ["video/mp4", "image/png", "multipart/form-data; boundary=x", "application/octet-stream", "text/plain"]) {
    const response = await w.check(validBody(), { contentType });
    assert.deepEqual([response.status, (await response.json()).code], [415, "unsupported_media_type"], contentType);
  }
  assert.equal((await w.check(validBody(), { contentType: "application/json; charset=utf-8" })).status, 200);
  assert.equal(w.bedrock.calls.length, 1);
});

test("each field rule rejects its own bad value", () => {
  const cases = [
    [null, "invalid_payload"], [[], "invalid_payload"], ["text", "invalid_payload"],
    [validBody({ schemaVersion: 2 }), "schema_version"], [validBody({ schemaVersion: "1" }), "schema_version"],
    [validBody({ requestID: "" }), "bad_request_id"], [validBody({ requestID: "a b" }), "bad_request_id"], [validBody({ requestID: "x".repeat(65) }), "bad_request_id"],
    [validBody({ sourceRevision: -1 }), "bad_source_revision"], [validBody({ sourceRevision: 1.5 }), "bad_source_revision"], [validBody({ sourceRevision: "7" }), "bad_source_revision"],
    [validBody({ language: "korean language" }), "bad_language"], [validBody({ language: 5 }), "bad_language"],
    [validBody({ glossary: "FINALiER" }), "bad_glossary"], [validBody({ glossary: [5] }), "bad_glossary"], [validBody({ glossary: [""] }), "bad_glossary"],
    [validBody({ glossary: ["x".repeat(PAYLOAD_LIMITS.glossaryTermCharacters + 1)] }), "bad_glossary"],
    [validBody({ glossary: Array(PAYLOAD_LIMITS.glossaryTerms + 1).fill("a") }), "bad_glossary"],
    [validBody({ cues: [] }), "bad_cue_count"], [validBody({ cues: "x" }), "bad_cue_count"],
    [validBody({ cues: Array.from({ length: PAYLOAD_LIMITS.cues + 1 }, (_, i) => ({ id: `${CUE_A.slice(0, 32)}${1000 + i}`, text: "a" })) }), "bad_cue_count"],
    [validBody({ cues: ["text"] }), "bad_cue"],
    [validBody({ cues: [{ id: "cue-1", text: "a" }] }), "bad_cue_id"], [validBody({ cues: [{ id: 5, text: "a" }] }), "bad_cue_id"],
    [validBody({ cues: [{ id: CUE_A, text: "a" }, { id: CUE_A.toLowerCase(), text: "b" }] }), "duplicate_cue_id"],
    [validBody({ cues: [{ id: CUE_A, text: "   " }] }), "bad_cue_text"], [validBody({ cues: [{ id: CUE_A, text: 5 }] }), "bad_cue_text"],
    [validBody({ cues: [{ id: CUE_A, text: "x".repeat(PAYLOAD_LIMITS.cueCharacters + 1) }] }), "bad_cue_text"],
  ];
  for (const [body, error] of cases) assert.deepEqual(validateRequest(body), { ok: false, error }, `${error}: ${JSON.stringify(body)?.slice(0, 60)}`);
  assert.equal(validateRequest(validBody({ glossary: Array(PAYLOAD_LIMITS.glossaryTerms).fill("a") })).ok, true);
  assert.equal(validateRequest(validBody({ cues: [{ id: CUE_A, text: "x".repeat(PAYLOAD_LIMITS.cueCharacters) }] })).ok, true);
});

test("a body over the byte cap or not JSON is refused before the model", async () => {
  const w = await makeWorld();
  const huge = await w.check(`{"pad":"${"x".repeat(PAYLOAD_LIMITS.bodyBytes)}"}`);
  assert.deepEqual([huge.status, (await huge.json()).code], [413, "input_too_large"]);
  assert.deepEqual(await reasonOf(await w.check("{not json")), [422, "invalid_payload"]);
  assert.deepEqual(await reasonOf(await w.check(Uint8Array.from([0xff, 0xfe, 0x00]))), [422, "invalid_payload"]);
  assert.equal(w.bedrock.calls.length, 0);
});

test("Bedrock gets only the validated text, as data, through a signed Converse call", async () => {
  const w = await makeWorld();
  assert.equal((await w.check()).status, 200);
  const [call] = w.bedrock.calls;
  assert.equal(call.url, `https://bedrock-runtime.us-east-1.amazonaws.com/model/${encodeURIComponent(MODEL_ID)}/converse`);
  assert.match(call.headers.authorization, /^AWS4-HMAC-SHA256 Credential=TESTKEYID0000000\//);
  assert.equal(JSON.stringify(call).includes("test-secret-not-a-real-key"), false);
  assert.deepEqual(Object.keys(call.body).sort(), ["inferenceConfig", "messages", "system", "toolConfig"]);
  assert.equal(call.body.messages.length, 1);
  assert.deepEqual(JSON.parse(call.body.messages[0].content[0].text), { language: "ko", glossary: ["FINALiER"], cues: validBody().cues });
  assert.deepEqual(call.body.toolConfig.toolChoice, { tool: { name: "report_findings" } });
  assert.equal(JSON.stringify(call.body).includes("req-1"), false, "the request ID is not model input");
  assert.deepEqual(buildConverseRequest(validateRequest(validBody()).request, 300).inferenceConfig, { maxTokens: 300, temperature: 0 });
});

test("the response is the v1 contract: request ID and revision come from the request, never from the model", async () => {
  const findings = [{ cueID: CUE_B.toLowerCase(), utf16Start: 0, utf16Length: 9, original: "retension", candidates: ["retention"], reason: "spelling" }];
  const answer = { ...toolAnswer(findings), requestID: "forged", sourceRevision: 999 };
  const w = await makeWorld({ bedrock: fakeBedrock(answer) });
  const response = await w.check();
  const { quota, ...contract } = await response.json();
  assert.deepEqual(contract, {
    schemaVersion: 1, requestID: "req-1", sourceRevision: 7,
    findings: [{ cueID: CUE_B, utf16Start: 0, utf16Length: 9, original: "retension", candidates: ["retention"], reason: "spelling" }],
  });
  assert.equal(response.headers.get("cache-control"), "no-store");
});

test("model findings are cleaned: unknown cues, text that is not in the cue and unusable candidates are dropped", () => {
  const request = validateRequest(validBody()).request;
  const read = (findings) => readFindings(toolAnswer(findings), request).response.findings;
  assert.deepEqual(read([{ cueID: "00000000-0000-4000-8000-000000000000", original: "retension", candidates: ["retention"] }]), [], "unknown cue");
  assert.deepEqual(read([{ cueID: CUE_B, original: "missing", candidates: ["x"] }]), [], "original not in the cue");
  assert.deepEqual(read([{ cueID: CUE_B, original: "retension", candidates: ["retension", "  ", "two\nlines", 5, "x".repeat(200)] }]), [], "no usable candidate");
  assert.deepEqual(read([{ cueID: CUE_B, original: "", candidates: ["x"] }, null, "text", { cueID: 5 }]), []);
  // A wrong offset is relocated; candidates are trimmed, deduplicated and capped at three.
  assert.deepEqual(read([{ cueID: CUE_B, utf16Start: 40, utf16Length: 2, original: "rate", candidates: [" rates ", "rates", "a", "b", "c"], reason: " " }]),
    [{ cueID: CUE_B, utf16Start: 10, utf16Length: 4, original: "rate", candidates: ["rates", "a", "b"] }]);
  assert.equal(read(Array(PAYLOAD_LIMITS.findings + 5).fill({ cueID: CUE_B, original: "rate", candidates: ["rates"] })).length, PAYLOAD_LIMITS.findings);
});

test("a JSON answer in plain text is read; an answer without a findings list is not usable", () => {
  const request = validateRequest(validBody()).request;
  const text = (value) => ({ output: { message: { content: [{ text: value }] } }, usage: { inputTokens: 10, outputTokens: 5 } });
  const read = readFindings(text("Here: {\"findings\":[{\"cueID\":\"" + CUE_B + "\",\"original\":\"rate\",\"candidates\":[\"rates\"]}]}"), request);
  assert.equal(read.response.findings[0].utf16Start, 10);
  assert.deepEqual(readFindings(text("{\"findings\":\"none\"}"), request), { ok: false, usage: { inputTokens: 10, outputTokens: 5 } });
  assert.equal(readFindings(text("nothing"), request).ok, false);
  assert.equal(readFindings({}, request).ok, false);
});

test("routing: unknown paths, other methods and an unconfigured relay never reach a handler", async () => {
  const w = await makeWorld();
  const call = (path, method = "POST", env = w.env) => handle(
    new Request(`https://relay.test${path}`, { method, headers: { "content-type": "application/json" }, ...(method === "POST" ? { body: "{}" } : {}) }),
    env, { now: w.now, fetcher: w.bedrock.fetcher },
  );
  assert.equal((await call("/v1/video/upload")).status, 404);
  assert.equal((await call("/")).status, 404);
  const get = await call("/v1/subtitle/context-check", "GET");
  assert.deepEqual([get.status, get.headers.get("allow")], [405, "POST"]);
  const placeholders = makeEnv(w.d1, { APP_ATTEST_APP_ID: "REPLACE_WITH_TEAMID_DOT_BUNDLEID" });
  assert.equal((await call("/v1/challenge", "POST", placeholders)).status, 503);
  assert.equal(w.bedrock.calls.length, 0);
});

test("configuration fails closed: a missing binding, a placeholder, a bad cap, missing keys or an unpriced model", () => {
  const d1 = fakeD1();
  assert.equal(relayConfig(makeEnv(d1)).monthCapUsd, 150);
  assert.equal(relayConfig(makeEnv(d1)).allowSandbox, false);
  for (const broken of [
    { RELAY_DB: undefined }, { APP_ATTEST_APP_ID: "" }, { APP_BUNDLE_ID: "REPLACE_WITH_BUNDLE_ID" }, { PRO_PRODUCT_IDS: " , " },
    { BEDROCK_MONTH_CAP_USD: "REPLACE_WITH_MONTH_CAP_USD" }, { BEDROCK_MONTH_CAP_USD: "0" }, { BEDROCK_MONTH_CAP_USD: "abc" },
    { AWS_SECRET_ACCESS_KEY: "" }, { AWS_REGION: "REPLACE_WITH_AWS_REGION" }, { AWS_BEDROCK_MODEL_ID: "some.unpriced-model-v1:0" },
  ]) {
    assert.equal(relayConfig(makeEnv(d1, broken)), null, JSON.stringify(broken));
  }
});

test("wrangler.toml holds placeholders only, so the shipped configuration is refused", async () => {
  const { readFileSync } = await import("node:fs");
  const toml = readFileSync(new URL("../wrangler.toml", import.meta.url), "utf8");
  const vars = Object.fromEntries([...toml.split("[vars]")[1].matchAll(/^([A-Z_]+) = "([^"]*)"$/gm)].map((m) => [m[1], m[2]]));
  assert.equal(relayConfig({ RELAY_DB: fakeD1(), AWS_ACCESS_KEY_ID: "TESTKEYID0000000", AWS_SECRET_ACCESS_KEY: "test-secret-not-a-real-key", ...vars }), null);
  assert.match(toml, /database_id = "REPLACE_WITH_D1_DATABASE_ID"/);
  assert.doesNotMatch(toml, /account_id|route|https?:\/\/|\.com|\.dev/);
});
