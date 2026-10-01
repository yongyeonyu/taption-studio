# Taption 00.02.55 (259)

- Release app version: `00.02.55`
- Document version: `00.02.55-ios`
- App build number: `259`
- Delivery request: `QUE001F282` / `IPD001V281`; owner requested continuation of queue correction and physical retry. Development-device candidate only; no new TestFlight upload in this cycle.
- Source: frozen checkpoint policy correction and focused regression tests; exact admitted revision will be recorded in `ios/Reports/IPD001V281/`. Previous installed candidate is 258; distributed TestFlight remains 257.

## Changes

- Compare canonical asset-directory paths rather than directory URLs when excluding owned atomic staging files. Writer/enumerator trailing directory slash differences must not turn transient waveform data into durable checkpoint results.
- Exclude the source-subtitle-structure writer's UUID temporary file; handle owned transient enumeration failures consistently. Keep required project/manifest, durable-file corruption, nested assets and escaping-path checks intact.
- Retain completed queue items, reserved output names and original media. Recovery of older transient proof entries uses the same narrow policy.

## Evidence status

- Exact `BatchCaptionQueueStoreTests` selectors: 27/27 matched/PASS, missing 0, failed 0, skipped 0 in `checkpoint-fix.xcresult` and `checkpoint-selector-readback.json`. Tests include directory URL hints, nested/outside paths, marker staging, legacy proofs and durable corruption.
- Actual source host capture probe FAIL before -> PASS after; durable corruption is rejected. Independent host deletion stress did not reproduce prefetch errorHandler failures, so that hypothesis is not an established cause.
- Previous 258 physical queue ended with 13 captioned, 2 noSpeech, 5 failed. Its actual retained SRT 15/MOV 13 hashes and 13 duration/cue/sample-alpha checks match. These are 258 evidence, not proof of 259 installation or retry success.
- Candidate checkpoint: exact `TaptionTests/versionMatchesCurrentReleaseCheckpoint()` 1/1 matched/PASS; static version/documentation/whitespace validation PASS. Canonical device build/signature, physical install/version/full SHA readback and failed-five retry are pending.
- OPEN: external Files/Photos bytes, original media hashes, 0085 listening/language, reopen, background expiration, memory/thermal, 240Hz/120Hz, UIX001V279/280 and all other existing physical gates. Sampled alpha is not an all-frame proof.
- App Store state: 259 is not uploaded; TestFlight remains 257.
