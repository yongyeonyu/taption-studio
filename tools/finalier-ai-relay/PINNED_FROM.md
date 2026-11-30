# Pinned from BOKKI trip-relay

`finalier-ai-relay` shares no dependency with BOKKI (owner decision 2026-11-29,
`ios/Reports/AIASST1128/result.md` decision 4). The modules below were copied
once and are maintained here from now on. A later change in BOKKI does not
reach this folder unless someone copies it again and updates this file.

- Source folder: `taption plan/server/trip-relay/` (a separate repository).
- Source commit at copy time (repository `HEAD`): `2cd2bf188fb659718321cbf32e4a81eb551dcfab` (2026-11-30).
  The last commit that touched the five reference files is
  `9b039a36546a220c5947ebc03ce63836b2d5f0fa` (2026-11-29). The five files had
  no uncommitted change when they were read.
- Copied 2026-11-30 (`RELAY1130`).

## Copied without change (`src/pinned/`)

| File here | Source file | SHA-256 (source and copy are identical) |
|---|---|---|
| `src/pinned/bedrock.js` | `src/bedrock.js` | `9aeb089067a483e9fc0ae062ea70f0042c5be3463f88d4e063975ff78db578e5` |
| `src/pinned/ai-pricing.js` | `src/ai-pricing.js` | `3b9620ec7d851319ab2725746b328ce0622fc440dda4540f65a09a3848944b4d` |
| `src/pinned/app-store.js` | `src/app-store.js` | `58be8a38a4225be74012a17643ec7fce842e8ac89d69b7a949154e34a8418010` |

Do not edit these three in place. `app-store.js` still carries BOKKI's bundle
and product constants and its one-time-purchase rule `grantsPro`; FINALiER
does not use them. The FINALiER subscription rule is `src/entitlement.js`,
which calls only `verifySignedTransaction`.

## Adapted (rewritten here, the source was the model)

| File here | Source file (SHA-256 at copy time) | What was kept | What changed |
|---|---|---|---|
| `src/ai-gate.js` | `src/ai-gate.js` (`5c3d2e6ea62d8d6c4460c59a0da018945f3789a1964aeb6614c2339e9776de4f`) | An earlier refusal never reaches the model or a later counter; 6 per minute; one in-flight lock with a 60 second expiry and a 5 second busy retry; `settleSuccess` / `settleFailure` (a daily slot only on success, billed tokens of a failed answer still go to the spend ledger) | The rules are FINALiER's (StoreKit entitlement instead of trial, per-device daily limit instead of week/lifetime quota, input size and output cap added); storage is injected instead of `ai-core.js` + Durable Object calls; no beta notice, no route counters |
| `src/store-d1.js` | `src/api-usage.js` (`68d828d0238b30e0142882634f047c44eebc9415dc2e21fe64026f1d99d72ed0`) and the spend ledger in `src/ai-core.js` (`budgetState`) | Numbers only (no key, token or user text in storage); spend in integer micro-dollars per UTC month; an unknown price is counted as unknown, never guessed | No code was copied from `api-usage.js`: its metering, admin console and device report are tied to BOKKI's tables and providers. No admin usage route exists here |

## Tests

`test/pinned.test.mjs` re-runs the module-level cases of the source tests
(`test/bedrock.test.mjs` `06b34a26…f0781`, `test/app-store.test.mjs`
`5298ca8c…73c3`) against the copies. The certificate-chain builder in
`support/helpers.mjs` is adapted from `test/app-store.test.mjs`. BOKKI's
route-level cases were not copied.
