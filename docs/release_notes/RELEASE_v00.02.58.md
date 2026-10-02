# Taption 00.02.58 (262)

- Release app version: `00.02.58`
- Document version: `00.02.58-ios`
- App build number: `262`
- Delivery request: `ALL002E290` / `QUE002S289`; local main commit and iPad development install. Help, iPhone and TestFlight are deferred.
- Source: exact frozen revision recorded before device build in `ios/Reports/QUE002S289/candidate-source.json`.

## Changes

- File/queue import cards use the same header icon, close control, divider, command rows, width and theme adapters as the project menu.
- Start, resume, failed-only retry and automatic foreground recovery capture the current main Auto Caption configuration, frozen for that run.
- Item settings fingerprints and optional artifact generations prevent stale stage/output reuse. Legacy records retain their old paths; changed settings retain earlier native results, derivatives and Photos journals.
- Completed cards and output-name reservations remain intact. External replacement requires the exact proof of this item's previous delivery; user-edited or unrelated files are preserved.

## Evidence status

- Focused simulator tests:65 executed/passed,0 failed/skipped. Four owner suites and two exact menu UI selectors are present in focused-r2.xcresult. Six new regression selectors PASS; missing0. See ios/Reports/QUE002S289/selector-readback.json.
- First focused attempt stopped before execution due to a new test macro's throwing expression; repaired test then passed. This was a test compilation issue, not runtime product evidence.
- Import menu actual screenshots and outside-dismissal input regression PASS on the owned iPad simulator. Physical rendering remains separate.
- Candidate version checkpoint/build/signing/install/launch/installed identity: pending this cycle; record each separately.
- Original LRF20/0085, AUDI_A6 and Photos project selection requires owner participation. Original-source/output hashes, physical queue retry, listening, editing, background expiration, memory/thermal and240Hz input/120Hz presentation remain OPEN.
- Prior UI/queue/atomic-staging proofs and deferred gates are retained in test.md. No public-release readiness claim.
- App Store state:262 not uploaded; no push or TestFlight delivery in this cycle.
