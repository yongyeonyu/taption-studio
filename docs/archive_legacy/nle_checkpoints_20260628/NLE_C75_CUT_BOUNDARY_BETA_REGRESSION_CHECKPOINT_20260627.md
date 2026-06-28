# NLE C75 Cut Boundary And Beta Regression Checkpoint - 2026-06-27

## Scope

- Bridge desktop/project cut-boundary metadata into Taption's subtitle snap
  candidate store.
- Strengthen the beta-only connected-device regression harness so basic editor
  functions are traced, screenshotted, analyzed, and terminated after test.
- Keep visible release UI/UX unchanged.

## Change

- `AISSProjectReader` now parses confirmed and provisional cut-boundary payloads
  from project `analysis` metadata and compatible `editor_state` fallbacks.
- `AISSProjectMappedFields` carries sorted cut-boundary metadata into import
  mapping.
- `TimelineCutBoundaryCandidateStore.projectMetadata(...)` merges clip-derived
  exact boundaries with sidecar/project exact and provisional boundaries.
- Project media open now logs `project_cut_boundary_count` when sidecar metadata
  is applied.
- `BetaDeviceTestRunner` now supports:
  - `basic_features`
  - `editor_workflow`
  - `speech_recognition`
  - `nle_playback`
  - `device_regression`
- The beta runner records assertions, anomaly counts, and PNG snapshots under
  app-container `Documents/test`.
- `run_beta_device_test.sh` now copies the full `Documents/test` output folder,
  runs `analyze_beta_device_test.py`, and terminates the launched app PID after
  test with `devicectl device process terminate`.

## Connected iPad Proof

- Basic features:
  - `ios/Reports/BetaDeviceTest/20260627T071000Z-basic-features/beta-device-test-basic-features.jsonl`
  - assertion count `8`
  - assertion failures `0`
  - visual snapshots `3`
  - covered video load, launch/recovery blocking surfaces, frame display,
    playhead seek, global canvas navigation, playback start/stop, edit-mode
    probe, and subtitle boundary adjustment.
- Integrated regression with automatic termination:
  - `ios/Reports/BetaDeviceTest/20260627T072500Z-device-regression-terminate/beta-device-test-device-regression.jsonl`
  - `ios/Reports/BetaDeviceTest/20260627T072500Z-device-regression-terminate/beta-device-test-analysis.json`
  - `ios/Reports/BetaDeviceTest/20260627T072500Z-device-regression-terminate/device-terminate-status.txt`
  - assertion count `10`
  - assertion failures `0`
  - workflow failures `0`
  - visual snapshots `9`
  - termination status `terminated`
  - termination signal `SIGTERM`
- Real speech recognition proof:
  - `ios/Reports/WhisperProgressiveProof/20260627T070000Z-whisper-progressive-rerun/whisper-progressive-proof.jsonl`
  - status `ok`
  - subtitle count `60`
  - snapshot count `7`

## Validation

- `git diff --check`
  - passed
- `bash -n ios/Scripts/run_beta_device_test.sh`
  - passed
- `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -derivedDataPath build/FocusedTestDerivedData-C75 -parallel-testing-enabled NO -only-testing:TaptionTests/AISSProjectReaderTests -only-testing:TaptionTests/SubtitleBoundarySnappingTests -quiet`
  - passed with existing GoogleMobileAds umbrella-header warnings
- `cd ios && xcodebuild -project taption.xcodeproj -scheme Taption -configuration Debug -destination 'generic/platform=iOS' build -quiet`
  - passed
- `cd ios && xcodebuild -project taption.xcodeproj -scheme Taption -configuration Release -destination 'generic/platform=iOS' -derivedDataPath build/ReleaseVerifyDerivedData-C75 build -quiet`
  - passed with existing GoogleMobileAds umbrella-header warnings and the
    existing `appStoreReceiptURL` deprecation warning

## Proof Boundary

- C75 proves project/sidecar cut-boundary metadata import and exact/provisional
  candidate-store mapping.
- C75 proves the beta connected-device harness can detect basic editor failures
  and cleanly terminate the launched app process after the test.
- Background low-resolution cut detection remains open.
- Final ROI-based real-device visual parity proof remains tracked separately.
