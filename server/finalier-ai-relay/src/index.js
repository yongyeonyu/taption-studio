// FINALiER AI relay (Cloudflare Worker).
//
// One app-owned endpoint for the provider calls FINALiER makes on the owner's
// credits. This first route is speech recognition: the app uploads the audio it
// extracted (16 kHz mono WAV, no video) and the Worker forwards it to Deepgram
// with the Worker secret. No key, SDK or long-lived credential ships in the app.
//
// Rules this file enforces in order, and stops at the first failure:
//   size cap → device token + signed assertion → per-device day/minute →
//   month budget stop → provider call → charge only on a real result.
// It logs nothing about the request or the response body, and stores no audio.
//
// Deploy, secrets and real calls need the owner's direct approval (README.md).

import { attestRoute, authorize, challengeRoute } from "./attest.js";
import { chargeBudget, checkBudget, checkDeviceLimits, spendSnapshot } from "./gate.js";
import { STT_LIMITS, sttLimits, transcribeRoute } from "./deepgram.js";

const json = (body, status = 200) =>
  new Response(JSON.stringify(body), {
    status,
    headers: { "content-type": "application/json", "cache-control": "no-store" },
  });

async function readJSON(request) {
  try {
    const text = await request.text();
    if (!text) return null;
    return JSON.parse(text);
  } catch {
    return null;
  }
}

async function readAudio(request, maxBytes) {
  const declared = Number(request.headers.get("content-length") ?? "0");
  if (declared > maxBytes) return { error: "audio_too_large" };
  const buffer = await request.arrayBuffer();
  if (buffer.byteLength > maxBytes) return { error: "audio_too_large" };
  return { bytes: buffer };
}

export default {
  async fetch(request, env) {
    const url = new URL(request.url);
    switch (url.pathname) {
      case "/healthz":
        return json({ ok: true, route: "finalier-ai-relay" });

      case "/v1/attest/challenge":
        return challengeRoute(request, env);

      case "/v1/attest":
        return attestRoute(request, env, { readJSON });

      case "/v1/stt/transcribe": {
        if (request.method !== "POST") return json({ error: "method_not_allowed" }, 405);
        const limits = sttLimits(env);
        const body = await readAudio(request, limits.maxBodyBytes);
        if (body.error) return json({ error: body.error }, 413);

        const identity = await authorize(request, env, body.bytes);
        if (!identity.ok) return json({ error: identity.error }, identity.status);

        const device = await checkDeviceLimits(env, identity.deviceId, limits);
        if (!device.ok) return json({ error: device.error }, device.status);

        return transcribeRoute(request, env, body.bytes, identity.deviceId, {
          fetcher: fetch,
          checkBudget,
          chargeBudget,
          json,
        });
      }

      case "/v1/usage": {
        const identity = await authorize(request, env, new ArrayBuffer(0));
        if (!identity.ok) return json({ error: identity.error }, identity.status);
        const spend = await spendSnapshot(env);
        return json({
          month_usd: spend.usd,
          month_requests: spend.requests,
          monthly_budget_usd: sttLimits(env).monthlyBudgetUSD,
        });
      }

      default:
        return json({ error: "not_found" }, 404);
    }
  },
};

export { STT_LIMITS };
