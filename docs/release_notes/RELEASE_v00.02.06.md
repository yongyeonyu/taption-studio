# Taption 00.02.06 (208)

- Release app version: `00.02.06`
- Document version: `00.02.06-ios`
- App build number: `208`
- Candidate scope: owner-requested developer iPad checkpoint, not a stable public release.
- Candidate source: the commit introducing this version set; exact SHA is recorded in the device handoff.

## Changes

- Leading-silence I/ripple and ordinary shrink preserve distinct edit meanings, with focused save/reopen coverage.
- Clip navigation/Move controls, subtitle browsing and relocated canvas pan; repeat-input cancellation and background thermal pacing.
- Word/VAD-aware subtitle projection avoids full-sentence duplication in supported mappings; combined automatic-caption/cut remaining-time estimates.
- Retained subtitle/waveform presentation APIs and focused tests. The new clip-map/topology producer is deliberately not active yet.

## Evidence status

- Pre-cut focused results: 201/201 and latest renderer/save-reopen 78/78 passed, zero failed/skipped in their respective xcresults under `ios/Reports/SYN907K001/`. These are not physical performance proof.
- Candidate focused simulator tests: executed 255, passed 255, failed 0, skipped 0; xcodebuild exit 0. Includes the version checkpoint and integration policy/renderer suites (`ios/Reports/DEP908A001/candidate-focused.xcresult`).
- Signed device build, install, bundle/SHA readback and launch: pending this cycle; final evidence belongs in the device handoff.
- Physical touch, pixels, complete 240 Hz synchronization, thermal and VoiceOver: unproved; see `test.md`.
- TestFlight upload, processing, Internal visibility and client installation: not performed for this candidate.

## Remaining implementation and device gates

- Full clip-session producer, same-session hit targets, complete waveform cache provenance/prewarming and confirm/cancel handoff remain open in `temp.md`.
- Cut over-detection correction, uncertain word-time realignment and separate recovered project output remain open. The cut runtime is unchanged; this candidate must not be described as the completed cut fix.
- Preserve original projects. Use a copy for physical editing checks and verify Undo/save/reopen independently.
