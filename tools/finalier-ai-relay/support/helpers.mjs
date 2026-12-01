// Test doubles for finalier-ai-relay. No network: the Worker is called through `handle`, Bedrock is a fake
// fetch, D1 is node:sqlite in memory running the real migration, and every key here is generated in the test.
import { readFileSync } from "node:fs";
import { DatabaseSync } from "node:sqlite";
import { issueChallenge } from "../src/app-attest.js";
import { handle } from "../src/index.js";
import { D1Store } from "../src/store-d1.js";

export const ORIGIN = "https://relay.test";
export const APP_ID = "TESTTEAM00.com.example.finalier";
export const BUNDLE_ID = "com.example.finalier";
export const PRODUCT_ID = "com.example.finalier.pro.monthly";
export const MODEL_ID = "us.amazon.nova-lite-v1:0";
export const MONTH_CAP_USD = 150;
export const NOW = Date.UTC(2026, 10, 30, 3, 0, 20);
export const FEATURE = "context_correction";

const encoder = new TextEncoder();
export const enc = (text) => encoder.encode(text);
export const b64 = (bytes) => Buffer.from(bytes).toString("base64");
export const b64url = (bytes) => Buffer.from(bytes).toString("base64url");
export const sha256 = async (bytes) => new Uint8Array(await crypto.subtle.digest("SHA-256", bytes));
export const cat = (...parts) => Uint8Array.from(parts.flatMap((p) => [...p]));

// MARK: D1 on node:sqlite

const MIGRATION = readFileSync(new URL("../migrations/0001_init.sql", import.meta.url), "utf8");

export function fakeD1() {
  const raw = new DatabaseSync(":memory:");
  raw.exec(MIGRATION);
  const bound = (stmt, args) => ({
    first: async () => stmt.get(...args) ?? null,
    run: async () => { stmt.run(...args); return { success: true }; },
    all: async () => ({ results: stmt.all(...args) }),
  });
  return {
    raw,
    prepare(sql) {
      const stmt = raw.prepare(sql);
      return { bind: (...args) => bound(stmt, args), ...bound(stmt, []) };
    },
    count: (table) => Number(raw.prepare(`SELECT COUNT(*) AS n FROM ${table}`).get().n),
    sum: (table, column) => Number(raw.prepare(`SELECT COALESCE(SUM(${column}), 0) AS n FROM ${table}`).get().n),
  };
}

// MARK: DER / CBOR builders

const len = (n) => (n < 128 ? [n] : n < 256 ? [0x81, n] : [0x82, n >> 8, n & 255]);
export const tlv = (tag, body) => Uint8Array.from([tag, ...len(body.length), ...body]);
export const seq = (...parts) => tlv(0x30, cat(...parts));
export const int = (bytes) => tlv(0x02, bytes[0] & 0x80 ? [0, ...bytes] : [...bytes]);
export const rawToDer = (raw) => {
  const half = raw.length / 2;
  const trim = (b) => { let i = 0; while (i < b.length - 1 && b[i] === 0) i++; return b.subarray(i); };
  return seq(int(trim(raw.subarray(0, half))), int(trim(raw.subarray(half))));
};

const cborHead = (major, n) => (n < 24 ? [(major << 5) | n] : n < 256 ? [(major << 5) | 24, n] : [(major << 5) | 25, n >> 8, n & 255]);
const cborText = (text) => cat(cborHead(3, enc(text).length), enc(text));
const cborBytes = (bytes) => cat(cborHead(2, bytes.length), bytes);
export const cborAssertion = (signature, authenticatorData) => cat([0xa2], cborText("signature"), cborBytes(signature), cborText("authenticatorData"), cborBytes(authenticatorData));

// MARK: device and assertion

const P256 = { name: "ECDSA", namedCurve: "P-256" };

export async function makeDevice() {
  const pair = await crypto.subtle.generateKey(P256, true, ["sign", "verify"]);
  const publicKey = new Uint8Array(await crypto.subtle.exportKey("raw", pair.publicKey));
  return { pair, publicKey, keyId: b64(await sha256(publicKey)), counter: 0 };
}

export async function authenticatorData(appId, counter, extensions = new Uint8Array(0)) {
  const out = new Uint8Array(37 + extensions.length);
  out.set(extensions, 37);
  out.set(await sha256(enc(appId)), 0);
  new DataView(out.buffer).setUint32(33, counter);
  return out;
}

/** What the app would send: CBOR { signature, authenticatorData } over SHA-256(authData | SHA-256(body | challenge)). */
export async function makeAssertion({ device, appId = APP_ID, body, challenge, counter, signWith, extensions }) {
  const authData = await authenticatorData(appId, counter, extensions);
  const clientDataHash = await sha256(cat(body, Buffer.from(challenge, "base64url")));
  const nonce = await sha256(cat(authData, clientDataHash));
  const raw = new Uint8Array(await crypto.subtle.sign({ name: "ECDSA", hash: "SHA-256" }, (signWith ?? device.pair).privateKey, nonce));
  return cborAssertion(rawToDer(raw), authData);
}

// MARK: fake Bedrock

export const toolAnswer = (findings, usage = { inputTokens: 120, outputTokens: 40 }) => ({
  output: { message: { role: "assistant", content: [{ toolUse: { toolUseId: "t1", name: "report_findings", input: { findings } } }] } },
  stopReason: "tool_use", usage,
});

export function fakeBedrock(answer = toolAnswer([])) {
  const calls = [];
  const fetcher = async (url, init) => {
    calls.push({ url: String(url), headers: init.headers, body: JSON.parse(init.body) });
    return typeof answer === "function" ? answer() : new Response(JSON.stringify(answer), { status: 200 });
  };
  return { calls, fetcher };
}

// MARK: world

export const CUE_A = "5B0B6C0E-2F0B-4E7A-9C55-0D3A1F5E7A01";
export const CUE_B = "5B0B6C0E-2F0B-4E7A-9C55-0D3A1F5E7A02";
export const validBody = (extra = {}) => ({
  schemaVersion: 1, requestID: "req-1", sourceRevision: 7, language: "ko", glossary: ["FINALiER"],
  cues: [{ id: CUE_A, text: "오늘은 파이널 이어 소개입니다" }, { id: CUE_B, text: "retension rate 를 봅니다" }],
  ...extra,
});

export const CHALLENGE_SECRET = "test-challenge-secret-0123456789abcdef";

export function makeEnv(d1, extra = {}) {
  return {
    RELAY_DB: d1, CHALLENGE_SECRET,
    APP_ATTEST_APP_ID: APP_ID, APP_BUNDLE_ID: BUNDLE_ID, PRO_PRODUCT_IDS: PRODUCT_ID, BEDROCK_MONTH_CAP_USD: String(MONTH_CAP_USD),
    APP_ATTEST_ENVIRONMENT: "production", APP_ATTEST_VALIDATION_CATEGORIES: "2,4", APP_ATTEST_REQUIRE_EXTENSIONS: "false",
    AWS_ACCESS_KEY_ID: "TESTKEYID0000000", AWS_SECRET_ACCESS_KEY: "test-secret-not-a-real-key", AWS_REGION: "us-east-1", AWS_BEDROCK_MODEL_ID: MODEL_ID,
    ...extra,
  };
}

/** A configured relay with one registered device. `entitled: false` leaves the device without Pro. */
export async function makeWorld({ entitled = true, env = {}, bedrock = fakeBedrock() } = {}) {
  const d1 = fakeD1();
  const store = new D1Store(d1);
  const device = await makeDevice();
  await store.putDevice(device.keyId, b64url(device.publicKey), NOW);
  if (entitled) await store.setEntitlement(device.keyId, NOW + 3_600_000);
  const world = {
    d1, store, device, bedrock, now: NOW, env: makeEnv(d1, env), secret: CHALLENGE_SECRET,
    async newChallenge() { return (await issueChallenge({ secret: CHALLENGE_SECRET, now: world.now })).challenge; },
    /** Builds the signed request the app would send. Options override single parts to test one failure at a time. */
    async request(path, body, opts = {}) {
      const bytes = body instanceof Uint8Array ? body : enc(typeof body === "string" ? body : JSON.stringify(body));
      const challenge = opts.challenge ?? await world.newChallenge();
      const counter = opts.counter ?? ++device.counter;
      const assertion = opts.assertion ?? await makeAssertion({
        device, appId: opts.appId, body: opts.signedBody ?? bytes, challenge, counter, signWith: opts.signWith,
      });
      return new Request(`${ORIGIN}${path}`, {
        method: "POST",
        headers: {
          "content-type": opts.contentType ?? "application/json",
          "x-finalier-key-id": opts.keyId ?? device.keyId, "x-finalier-challenge": challenge, "x-finalier-assertion": b64(assertion),
        },
        body: bytes,
      });
    },
    handle: (request, deps = {}) => handle(request, world.env, { now: world.now, fetcher: bedrock.fetcher, ...deps }),
    async send(path, body, opts = {}) { return world.handle(await world.request(path, body, opts), opts.deps); },
    check: (body = validBody(), opts = {}) => world.send("/v1/subtitle/context-check", body, opts),
  };
  return world;
}

// MARK: StoreKit JWS with a test certificate chain (adapted from BOKKI trip-relay test/app-store.test.mjs)

export const oidBytes = (text) => {
  const [a, b, ...rest] = text.split(".").map(Number);
  const out = [a * 40 + b];
  for (const n of rest) {
    const stack = [n & 0x7f];
    for (let v = n >> 7; v > 0; v >>= 7) stack.unshift((v & 0x7f) | 0x80);
    out.push(...stack);
  }
  return tlv(0x06, out);
};
export const utc = (ms) => {
  const d = new Date(ms), p = (n) => String(n).padStart(2, "0");
  return tlv(0x17, [...enc(`${p(d.getUTCFullYear() % 100)}${p(d.getUTCMonth() + 1)}${p(d.getUTCDate())}${p(d.getUTCHours())}${p(d.getUTCMinutes())}${p(d.getUTCSeconds())}Z`)]);
};
const YEAR = 365 * 86_400_000;
const curve = (name) => ({ name: "ECDSA", namedCurve: name });

async function certificate({ subjectKey, issuerKey, marker, from = NOW - YEAR, to = NOW + YEAR }) {
  const sigOid = "1.2.840.10045.4.3.3";
  const spki = new Uint8Array(await crypto.subtle.exportKey("spki", subjectKey.publicKey));
  const extensions = marker ? [tlv(0xa3, seq(seq(oidBytes(marker), tlv(0x04, [0x05, 0x00]))))] : [];
  const tbs = seq(tlv(0xa0, int([2])), int([7]), seq(oidBytes(sigOid)), seq(), seq(utc(from), utc(to)), seq(), spki, ...extensions);
  const raw = new Uint8Array(await crypto.subtle.sign({ name: "ECDSA", hash: "SHA-384" }, issuerKey.privateKey, tbs));
  return seq(tbs, seq(oidBytes(sigOid)), tlv(0x03, cat([0], rawToDer(raw))));
}

export async function chain(options = {}) {
  const root = await crypto.subtle.generateKey(curve("P-384"), true, ["sign", "verify"]);
  const middle = await crypto.subtle.generateKey(curve("P-384"), true, ["sign", "verify"]);
  const leaf = await crypto.subtle.generateKey(curve("P-256"), true, ["sign", "verify"]);
  const rootCert = await certificate({ subjectKey: root, issuerKey: root });
  const middleCert = await certificate({ subjectKey: middle, issuerKey: root, marker: options.middleMarker ?? "1.2.840.113635.100.6.2.1" });
  const leafCert = await certificate({ subjectKey: leaf, issuerKey: options.leafIssuer === "root" ? root : middle, marker: options.leafMarker ?? "1.2.840.113635.100.6.11.1" });
  const rootSha256 = Buffer.from(await crypto.subtle.digest("SHA-256", rootCert)).toString("hex");
  return { leaf, x5c: [leafCert, middleCert, rootCert].map(b64), rootSha256 };
}

export async function jws(made, payload, { signWith } = {}) {
  const head = b64url(enc(JSON.stringify({ alg: "ES256", x5c: made.x5c })));
  const body = b64url(enc(JSON.stringify(payload)));
  const sig = new Uint8Array(await crypto.subtle.sign({ name: "ECDSA", hash: "SHA-256" }, (signWith ?? made.leaf).privateKey, enc(`${head}.${body}`)));
  return `${head}.${body}.${b64url(sig)}`;
}

export const subscription = (extra = {}) => ({
  bundleId: BUNDLE_ID, productId: PRODUCT_ID, type: "Auto-Renewable Subscription", transactionId: "2000000000000001",
  environment: "Production", expiresDate: NOW + 20 * 86_400_000, ...extra,
});
