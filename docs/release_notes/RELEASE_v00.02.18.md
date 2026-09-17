# Taption 00.02.18 (220)

- Release app version: `00.02.18`
- Document version: `00.02.18-ios`
- App build number: `220`
- Request: ship the owner-ordered transport reordering and the captured Help tutorial media. Supersedes `00.02.17 (219)`.
- Candidate source: the 00.02.18/220 release-cut commit; archive and exported IPA provenance must be checked against its SHA.
- Shipping cut-analysis runtime remains sealed 1.3.4.

## Changes

- **Transport row: the tab-timing ("I") control now sits immediately right of play, and the pencil follows it.** Owner 2026-09-18. `FooterVideoTransportControlsView` is the single definition shared by the Pad bar, the Phone bar and the landscape edit-mode playback frame, so all three surfaces reorder together. Only the order moves: icon, size, ink, enable condition, haptics wiring and callbacks are unchanged, and the pencil remains the only bidirectional edit control (tap to edit, tap again to commit).
  - `TransportEraserAndPencilPlacementSourceTests` pinned the old order and sliced the source between the two accessibility identifiers, so both the ordering expectations and the slice boundaries move with it. Verified: 55 tests in 3 suites passed.
- **Help tutorial media ships.** Fifteen captured clips land in `HelpTutorialClips.bundle`, which is the resource `HelpTutorialMediaPolicy.clipURL(for:)` reads, and fifteen captured screenshots land in `Assets.xcassets`. Asset names follow the catalog, not the capture step ids: `screenshotName` comes from the step's first slide `imageName` (`help_tutorial_NN_*`, underscores) while `clipName` keeps the step-id form (`help-tutorial-NN-*`, hyphens). Steps with no capture keep rendering text-only, exactly as before.
  - Step 19 (trackpad gestures) had never captured. The previous attempt failed because `--output-dir` was passed as a relative path, which the app-side runner resolves against the filesystem root and rejects as read-only; with the script's default absolute staging directory it captured on the first retry, and its PNG is not a duplicate of any other step. That is 15 of 28 tutorial steps.
- **`Scripts/build_help_slide_frames.sh`** turns a recorded clip into the `Slides/<slideID>/frame-NNN.jpg` sequence `HelpRecordedEditorPlaybackPolicy` plays back, with contract tests (`Scripts/test_build_help_slide_frames.py`, 7 passed). Tooling only: it produces no shipping asset on its own. ffmpeg's image2 muxer starts numbering at 1, so `-start_number 0` is required — without it the runtime's `availableFrameCount(in:)` returns 0 for a populated directory.

## Verification before archive

- Help suites after the asset promotion: **70 tests in 4 suites passed** (`HelpTutorialTests`, `HelpContentTests`, `HelpScreenViewTests`, `HelpScreenshotScenarioRegistryTests`) on the simulator at the candidate commit.
- Transport suites after the reorder: **55 tests in 3 suites passed**.
- Frame-pipeline contract tests: **7 passed**.
- Static version agreement: `Scripts/validate_version.sh` at the candidate cut.

## Known issues carried into this candidate

- **The per-slide 12-frame real-UI captures are still missing.** Only `help-touch-widget-slide-1` has a recording (the legacy 120 frames at the bundle root); slides 2…34 still fall back to the drawn `HelpFeatureAnimationView`. Producing them needs a gesture-replay driver the app does not have — the screenshot runner stages a single forced state and cannot animate a gesture — so this is deferred rather than faked. Adding these assets later also flips `HelpScreenViewTests`, which currently asserts slides 2…34 do **not** match a recording; that expectation has to move with the assets.
- Tutorial step copy is still untranslated (`help_tutorial.json`: Korean 0 of 201), so non-English readers see English source strings for those steps.
- The pre-existing simulator failures from `00.02.17` are unchanged and not addressed here.

## Evidence status

- This is a distribution checkpoint. It is **not** proof of physical-device behaviour: no interaction, timing, thermal or install/readback gate has been executed for this candidate.
- Archive/signing: **PASS**. `ios/Reports/TestFlight220/Taption-00.02.18.xcarchive` (470 MB), `generic/platform=iOS` destination, Release configuration, automatic signing, at the release-cut commit `16fd08c0d` with a clean tree. `** ARCHIVE SUCCEEDED **`; log `ios/Reports/Logs/testflight-archive.log`.
- IPA export: **PASS**. `ios/Reports/TestFlight220/Export/Taption.ipa` (120,928,244 bytes), `app-store-connect` method. Log `ios/Reports/Logs/testflight-export.log`. It is 23 MB larger than 219 because of the tutorial clips and stills.
- App Store Connect upload: **PASS** (2026-09-18 08:25 KST). `xcrun altool` with API key `AGB82JKGT3` and the owner-supplied Issuer ID. Delivery UUID `75a4aad4-fd51-48d0-9ba2-cc2bbaf6deff`, `VERSION 220`, `PROCESSINGSTATE: VALID`, `MIN-OS-VERSION 18.0`, `UPLOAD SUCCEEDED with no errors`. Log: `ios/Reports/TestFlight220/upload.log`.
- Distribution audience: **INTERNAL_ONLY** (inherited from the previous candidate; confirm before widening).
- Physical-device install: not performed.
- Post-cut re-verification at the pushed release commit `b5f9a9d35`: **PASS**. `-only-testing:TaptionTests/TaptionTests` on the simulator — `versionMatchesCurrentReleaseCheckpoint()` passed (1 test in 1 suite), which pins `AppVersion.current == "00.02.18"`, `releaseTag == "v00.02.18"`, `documentVersion == "00.02.18-ios"` and `initialBuildNumber == "220"` against the labels in this note. `** TEST SUCCEEDED **`, 0 compile errors. Log `/tmp/S1CHECKPOINT.log`, xcresult `Test-Taption-2026.09.18_08-31-43-+0900.xcresult`.
