# Taption 00.02.06 (208)

- Release app version: `00.02.06`
- Document version: `00.02.06-ios`
- App build number: `208`
- Candidate scope: owner-requested developer iPad checkpoint, not a stable public release.
- Candidate source: `f7b4a87f02eafcb8b120984b9fa374d1c7dd06dd`; later documentation-only commits are not the installed app source.

## Changes

- Leading-silence I/ripple and ordinary shrink preserve distinct edit meanings, with focused save/reopen coverage.
- Clip navigation/Move controls, subtitle browsing and relocated canvas pan; repeat-input cancellation and background thermal pacing.
- Word/VAD-aware subtitle projection avoids full-sentence duplication in supported mappings; combined automatic-caption/cut remaining-time estimates.
- Retained subtitle/waveform presentation APIs and focused tests. The new clip-map/topology producer is deliberately not active yet.

## Evidence status

- Pre-cut focused results: 201/201 and latest renderer/save-reopen 78/78 passed, zero failed/skipped in their respective xcresults under `ios/Reports/SYN907K001/`. These are not physical performance proof.
- Candidate focused simulator tests: executed 255, passed 255, failed 0, skipped 0; xcodebuild exit 0. Includes the version checkpoint and integration policy/renderer suites (`ios/Reports/DEP908A001/candidate-focused.xcresult`).
- Signed Debug device build and codesign verification: PASS from clean candidate source. Initial canonical build stopped at MLX plugin validation; unchanged-source retry passed with the existing test validation options.
- iPad Pro 12.9-inch (6th generation), iPadOS 26.6.1: developer direct install PASS; installed `com.taption.studio / 00.02.06 / 208` readback PASS; launch PASS (PID 7298).
- Built bundle provenance matches the candidate SHA. Independent device-side embedded SHA/executable hash readback is unproved; version readback is not a hash claim.
- Raw results: `ios/Reports/DEP908A001/`; completed cycle: `handoff/00.02.06-208-20260907T160929Z-DEP908A001/summary.md`.
- Physical touch, pixels, complete 240 Hz synchronization, thermal and VoiceOver: unproved; see `test.md`.
- TestFlight upload, processing, Internal visibility and client installation: not performed for this candidate.

## Remaining implementation and device gates

- Full clip-session producer, same-session hit targets, complete waveform cache provenance/prewarming and confirm/cancel handoff remain open in `temp.md`.
- Cut over-detection correction, uncertain word-time realignment and separate recovered project output remain open. The cut runtime is unchanged; this candidate must not be described as the completed cut fix.
- Preserve original projects. Use a copy for physical editing checks and verify Undo/save/reopen independently.
