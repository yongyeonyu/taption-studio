# Taption 00.02.07 (209)

- Release app version: `00.02.07`
- Document version: `00.02.07-ios`
- App build number: `209`
- Candidate scope: owner-requested Internal TestFlight editor checkpoint, not a stable public release or completion of the full integration batch.
- Candidate source: `76b853dd0215e6d3e02860f8e0ef911a76087d03`; subsequent documentation-only commits are not the app source. Exact archive provenance is recorded under `ios/Reports/RFR908A001/`.
- Later editor/filter/help development on main is a source checkpoint, not this installed candidate. Its outstanding implementation and verification gates remain in `temp.md` and `test.md`; cut a new version before installing or distributing that changed source.

## Changes

- Clip body taps select without a redundant clip-start seek; normal and landscape layouts route the exact touched frame through the existing scrub owner.
- Stopped-position navigation reaches Clip Edit selection and native filmstrip centering synchronously. Playback preserves interaction selection; duplicate deferred centering observers are removed.
- Card anchor/resize geometry belongs to the existing layout policy. Native scrolling and existing view construction are reused without a new library or factory layer.
- Independent review findings were fixed and covered by playback/stop, reselection, invalid-ID and layout regression tests.

## Evidence status

- Pre-cut focused simulator tests: 165 executed, 165 passed, 0 failed, 0 skipped; xcodebuild exit 0 (`ios/Reports/RFR908A001/review-fixed.xcresult`).
- Cut review-source XCTest: 13 executed, 13 passed, 0 failed; exit 0. This source is not the app's linked sealed runtime.
- Candidate version checkpoint: 1 executed, 1 passed, 0 failed, 0 skipped; xcodebuild exit 0 (`ios/Reports/RFR908A001/candidate-checkpoint.xcresult`).
- Clean-source Release archive, embedded candidate SHA, strict/deep codesign verification and Internal-only IPA export: PASS. Archive executable SHA-256: `1ff0fcd666a31dec0945831d297c836f8619a1a5f90307c50cf2cbef9d5f6ab5`.
- Upload and Apple processing: PASS, delivery/build UUID `69cd0e80-d14b-4813-963c-ec06591079b0`, `VALID / INTERNAL_ONLY / IN_BETA_TESTING / IS-ON-APP-STORE-CONNECT=true`.
- Internal group `bd60bcb3-e583-4915-b605-6b1deb16712b` automatically includes 209; API and browser build-row readback PASS. Newer tester-device dialog readback identifies iPad209 and iPhone207 separately (`ios/Reports/SYN908B001/testflight-device-readback.md`).
- Physical iPad readback: `com.taption.studio / 00.02.07 / 209`; launch PASS (PID 7404). The newer Apple TestFlight iPad-specific installation record agrees with local version readback. The download-button interaction was not observed; `builtByDeveloper=true` alone was not used to infer channel. No developer install command was used in this cycle.
- Independent device-side embedded SHA/executable hash and current-session runtime behavior remain unproved. The copied app log was empty; it does not establish warning-free execution.
- Physical touch/render, full 240 Hz synchronization, thermal and VoiceOver: unproved; see `test.md`.

## Known unfinished work

- The app still links the immutable Cut Analysis 1.3.3 XCFramework. The tracked detector-source experiment is unsealed, still has real-video false positives and is not shipped as the cut correction.
- Full clip-session prepared topology, real row hit targets, waveform provenance/prewarming and confirm/cancel handoff remain unfinished in `temp.md`.
- Uncertain word-time realignment and a separate recovered project remain unfinished. Preserve original media and projects; use copies for editing checks.
- Do not describe this Internal checkpoint as stable-public ready or treat install success as feature/performance verification.
