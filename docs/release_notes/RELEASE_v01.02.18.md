# RELEASE v01.02.18

Release app version: `01.02.18`
Document version: `01.02.18-ios`
App build number: `250`

## Changes

- Keeps Auto Caption background-compatible by loading WhisperKit mel, audio
  encoder and text decoder with CPU + Neural Engine compute instead of GPU.
- Publishes cut-aligned subtitle timing as each Clip Analysis boundary is
  resolved, including the case where the clip boundary already exists.
- Enables subtitle editing only from the triangle preset through maximum zoom;
  wider zoom levels remain read-only overview surfaces.
- Keeps external-keyboard editing in the normal layout, makes Escape exit
  editing, and closes the empty-document keyboard-hide focus loop.
- Adds adaptive editor presentation, cooperative cut decoding and pressure-aware
  waveform/VAD cache shedding while preserving device-maximum refresh and
  original media/export truth.
- Consolidates the remaining runtime optimization queue into
  `docs/planning_queue/ACTION_ITEMS.md`.

## Validation

- `git diff --check`: PASS.
- Version validation: `Version OK: 01.02.18`.
- Active release snapshot audit v2: PASS; audit unit tests `7/7 PASS`. The audit
  preserves separate source/TestFlight, installed-app and device-validated
  behavior checkpoints.
- Focused version/background-compute tests: `3/3 PASS`, failures `0`, skipped
  `0`; `ios/Reports/XCResult/testflight-01.02.18-250-focused.xcresult`.
- Generic Release iOS build: PASS,
  `ios/Reports/Logs/testflight-generic-release-build-01.02.18-250.log`.
- Archive: PASS,
  `ios/Reports/Archives/Taption-01.02.18-250.xcarchive`.
- Export: PASS,
  `ios/Reports/TestFlightExport/01.02.18-250/Taption.ipa`.
- IPA metadata: `01.02.18 (250)`, iPhone+iPad family `[1,2]`, Apple
  Distribution signed; SHA-256
  `47145063fa434de4a8853672c96f1a59b65ef1dbe4ce9314e1023c7d3f7b29a8`.
- Upload: PASS, delivery UUID
  `238ecfd0-82b0-4b4a-bd81-c0fad2839561`,
  `ios/Reports/Logs/testflight-upload-01.02.18-250.log`.
- App Store Connect: `VALID` / `INTERNAL_ONLY`, errors `0`.

## Proof boundary

- TestFlight distribution does not close physical Home/lock background
  completion, external/software keyboard behavior, large-project Clip Analysis,
  touch/Pencil latency or oldest-supported-iPad performance gates.
