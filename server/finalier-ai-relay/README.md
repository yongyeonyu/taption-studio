# finalier-ai-relay

FINALiER-only Cloudflare Worker. It holds the provider keys and the app's
provider credits, so the app bundle carries no provider key, SDK or long-lived
relay secret. The first route is speech recognition for the 자동 자막 engine
choice (자동 / Whisper / Deepgram, owner 2026-11-30 20:02).

## What exists

| Route | What it does |
| --- | --- |
| `GET /healthz` | Liveness only. No auth, no counters. |
| `GET /v1/attest/challenge` | One single-use challenge, 5 min TTL. |
| `POST /v1/attest` | Verifies the App Attest attestation and issues a 24-hour device token. |
| `POST /v1/stt/transcribe` | Forwards extracted audio to Deepgram and returns its JSON. |
| `GET /v1/usage` | This month's spend and request count for a verified device. |

Order of checks on `/v1/stt/transcribe`, stopping at the first failure:

1. body size (`STT_MAX_BODY_BYTES`, 48 MB);
2. device token + `X-Finalier-Assertion` over `SHA-256(payloadHash ‖ nonce)`
   with a one-time nonce;
3. per-device day and minute caps (6 / 1 by default);
4. month budget stop (`STT_MONTHLY_BUDGET_USD`, $25 by default);
5. Deepgram call with `DEEPGRAM_API_KEY`;
6. charge only after a real result, using the duration Deepgram reports.

The Worker stores no audio, logs no request or response body, and returns only a
status plus a stable error code when Deepgram refuses — the provider body can
name account internals.

## What the app sends

Only extracted audio: 16 kHz mono 16-bit WAV, no video track, produced by the
existing recognition audio extractor. Request parameters are a closed set
(`model`, `language`, `language_hint`, `smart_format`, `punctuate`, `utterances`);
anything else is refused. `diarize` defaults off so the STT route never silently
enables Deepgram's paid speaker separation.

Defaults: `model=nova-3`, `language=multi` (Deepgram multilingual code
switching), `language_hint=ko`, `language_hint=en`.

## Deploy gates (none of these are done)

Deploying, entering a key and sending real audio all need the owner's approval,
and two code-level gates remain:

1. **App Attest verification** (`src/verify.js`) fails closed with
   `attest_verifier_missing`. It must be completed and reviewed before the
   production Worker can issue a token. Its file lists the exact checks
   (CBOR decode, x5c chain to Apple's root, nonce extension, rpIdHash, counter,
   aaguid, public-key export).
2. **Strict counters.** KV counters are best effort under concurrency; a
   Durable Object is the strict version of the same rules and is the
   recommended shape before a public release.

Then:

```bash
cd server/finalier-ai-relay
npm test                     # pure route and gate tests, no network
npx wrangler kv namespace create RELAY_KV   # paste the id into wrangler.toml
npx wrangler secret put DEEPGRAM_API_KEY    # owner's Deepgram key
npx wrangler deploy
```

The app reads the Worker's base URL from `FINALIER_AI_RELAY_BASE_URL`
(Info.plist / build setting) and treats an absent value as "Deepgram
unavailable", so a build without the URL keeps working on Whisper alone.

## Credit math

Deepgram pre-recorded is billed per minute; at $0.0043/min a 20-minute video
costs about $0.086 and a 1-minute video about $0.0043. The $25 month stop is
therefore roughly 290 minutes of audio, or about 5,800 one-minute runs, and it
is far below the granted $200 credit.
