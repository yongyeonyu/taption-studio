# RELEASE v01.02.19

Release app version: `01.02.19`
Document version: `01.02.19-ios`
App build number: `251`

## Changes

- Reduces editor hot-path work by reusing immutable boundary-drag context and
  snap indexes, equality-gating unchanged SwiftUI surfaces, and using indexed
  playhead subtitle/clip lookup.
- Bounds AV1 and cut-analysis transient image memory with target-size decode,
  autorelease scoping and reusable feature scratch storage.
- Ports AI Subtitle Studio's dense visual grouping only to read-only overview
  surfaces. The triangle-to-maximum editing range keeps every interactive
  subtitle segment separate and preserves text, order, timing and cut edges.
- Adds an internal downloadable Whisper Large-v3 Turbo 632 MB STT2 lane with
  `Use STT2` and explicit full-comparison controls.
- Shows STT1 progressively, selectively rechecks only omissions, speech-backed
  long gaps and low-confidence rows, and publishes one final mobile subtitle
  track. iPhone remains selective-only; high-tier iPad full comparison is
  power, thermal and memory gated.
- Loads STT1 and STT2 sequentially and releases each Core ML cache at the lane
  boundary to avoid retaining both models on mobile.

## Validation

- `git diff --check`: PASS.
- Version validation: `Version OK: 01.02.19`.
- Optimize2 focused simulator suites: `156/156 PASS`, failures `0`.
- Version plus selective STT2 policy/menu/catalog tests: `10/10 PASS`, failures
  `0`, skipped `0`;
  `ios/Reports/XCResult/testflight-01.02.19-251-focused.xcresult`.
- Generic Release iOS build: PASS,
  `ios/Reports/Logs/testflight-generic-release-build-01.02.19-251.log`.
- Archive: PASS,
  `ios/Reports/Archives/Taption-01.02.19-251.xcarchive`.
- Export: PASS,
  `ios/Reports/TestFlightExport/01.02.19-251/Taption.ipa`.
- IPA metadata: `01.02.19 (251)`, iPhone+iPad family `[1,2]`, Apple
  Distribution signed; SHA-256
  `f988cdbe8730df2ffec36bb5df9687d174c8b1a5176c86f25c874e7904bd969a`.
- Upload: PASS, delivery UUID
  `ed9f54cd-039e-4c96-a03f-8f2b66afbfbd`,
  `ios/Reports/Logs/testflight-upload-01.02.19-251.log`.
- App Store Connect: `VALID` / `INTERNAL_ONLY`, errors `0`.

## Proof boundary

- TestFlight distribution does not close physical editor performance, real
  Turbo download/recognition, Home/lock completion, large-project Clip
  Analysis, touch/Pencil latency or oldest-supported-device behavior gates.
