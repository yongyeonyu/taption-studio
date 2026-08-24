# Taption 00.01.61 (162)

- Release app version: `00.01.61`
- Document version: `00.01.61-ios`
- App build number: `162`
- Engine source contract: `TaptionCoreEngine 01.21.00`
- Frozen full-engine binary artifact: `01.18.00`
- Waveform library: `TaptionWaveformRuntime 01.09.00`
- Cut-analysis runtime: `TaptionCutAnalysisRuntime 1.2.0`
- Bottom-menu library: `TaptionBottomMenuKit 01.01.00`
- Help dependency catalog: `24` repository-owned packages and linked libraries

## Changes

- Keeps directly dragged subtitle segments attached to the original point under
  the fingertip while crossing silence, with insertion-slot preview separate
  from the single release commit.
- Ends Voice transcription after one second without acoustically active VAD;
  partial transcript callbacks and inactive microphone samples do not extend
  the deadline.
- Restores the red duration zoom button without the experimental inner triangle
  and preserves the established zoom action and touch target.
- Aligns the five Settings slider/value columns and keeps trackpad sensitivity
  displayed as its effective multiplier.
- Fixes the three Subtitle Style speaker-preview toggles to equal top-left
  geometry while retaining localized text direction and direct state changes.
- Splits Detailed Version dependencies into English `Libraries` and `Packages`
  sections with deterministic classification and alphabetical ordering.
- Adds future Cut Analysis source APIs for level-qualified preparation and
  recovery diagnostics without a gradual scan. The shipping app remains on the
  sealed `TaptionCutAnalysisRuntime 1.2.0`; the future source is not relabeled,
  sealed or claimed as physically adopted by this candidate.

## Evidence status

- Source implementation commit `b7ccdad7c` is frozen beneath this version cut.
  The exact `00.01.61 (162)` application candidate is
  `3cc32a0286bceb4d64ba172b2e2d34cce14300e1`; the archive provenance records
  that full SHA and `main@3cc32a0286bc`.
- Cut-analysis package tests pass `115 / 115 / 0 / 0`; Help and timeline focused
  tests pass `109 / 109 / 0 / 0`. Both changed Voice inactivity tests pass in
  the serialized `ContentViewModelTests` suite.
- The fresh serialized broad regression executed `6,875` tests: `6,848` passed,
  `25` failed and `2` skipped. The prior `23` admitted identifiers remain, and
  two additional simulator export tests report the explicit unmet prerequisite
  `hardwareEncoderUnavailable`; physical hardware export remains unproved.
- Version consistency, localization generation, dependency catalog,
  documentation validation and diff checks pass before the candidate cut.
- Both registered iOS devices are unavailable. Install/readback, launch,
  Cut Analysis on the long Audi source, direct touch, Voice, Files picker,
  style rendering and 4K hardware export remain open for the owner's company
  TestFlight verification and iCloud-log return.
- Installation, bundle readback, launch, automated runtime and direct touch are
  reported separately from the TestFlight upload and processing state.
- The owner explicitly authorized `main` push and TestFlight upload on
  `2026-08-24` while the physical gates remain open. Upload or processing
  acceptance must not be reported as physical admission PASS.
- The matching `49,075,036`-byte IPA has SHA-256
  `26dd475e07f97c2620946dfa29f536ec6c5edce3c6a8ee02b36b606972b58df7`.
  Its distribution signature is valid, `get-task-allow` is false,
  `beta-reports-active` is true and the iCloud environment is Production.
- App Store Connect accepted and processed build `162` as `VALID` for the
  internal TestFlight audience. Delivery UUID:
  `b898ecd2-5520-4bd9-a9be-e1bd615dae2b`. Tester visibility and physical
  installation or behavior are not established by that processing result.
