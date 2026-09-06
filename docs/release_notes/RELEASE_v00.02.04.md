# Taption 00.02.04 (206)

- Release app version: `00.02.04`
- Document version: `00.02.04-ios`
- App build number: `206`
- Engine source contract: `TaptionCoreEngine 01.24.01`
- Video-output source contract: `TaptionVideoOutputKit 01.00.00`
- Speech-server source contract: `TaptionSpeechServerCore 01.00.00`
- Frozen full-engine binary artifact: `01.18.00`
- WebM codec bridge: `TaptionWebMCodecs 1.1.0`
- AV1 encoder: official `libaom 3.14.1`
- Waveform library: `TaptionWaveformRuntime 01.09.00`
- Cut-analysis runtime: `TaptionCutAnalysisRuntime 1.3.3`
- Bottom-menu library: `TaptionBottomMenuKit 01.01.00`
- Project-format package: `TaptionProjectFormatKit 01.00.00`
- VAD runtime package: `TaptionVADRuntime 01.00.00`

## Changes

- Fits the read-only theme preview to an iPad portrait canvas using the real
  editor UI, including when the editor itself is in landscape.
- Routes concurrent automatic-caption cut detection through the sealed 1.3.3
  single-level runtime instead of the low-recall legacy detector.
- Publishes confirmed cut boundaries and clip splits immediately while
  deferring subtitle timing alignment until both cut analysis and automatic
  caption generation complete successfully for the same run.
- Rejects stale, cancelled, failed, project-switched and manually edited runs
  before deferred timing alignment can mutate subtitles.

## Evidence status

- Frozen app-source candidate: `f8230173b6521530070579cd4cbed6f382dd9338`
  (`TF7I9P2D4V`). Later evidence-only commits are not new app candidates.
- Focused cut/alignment Simulator tests: 49 executed, 49 passed, zero failed or
  skipped (`ios/Reports/TF7I9P2D4V/cut-alignment-focused-r2.xcresult`).
- Final integrated Simulator validation: 62 executed, 62 passed, zero failed or
  skipped, xcodebuild exit 0
  (`ios/Reports/TF7I9P2D4V/final-integrated-r5.xcresult`).
- Physical iPad comparison: sealed 1.3.2 and 1.3.3 returned identical frame
  arrays for 30 paired fixtures. On the 34-cut real-video truth set, the sealed
  runtime recalled 32/34 boundaries within one frame (94.1%) versus 14/34
  (41.2%) for the former concurrent legacy route.
- The selected sealed single-level path produced the same 42 detected frames
  and 94.1% recall as sealed all-level analysis, with median runtime reduced
  from 13.237 seconds to 12.512 seconds (5.477%). Physical XCTest: 7/7 passed
  (`ios/Reports/CUT907C001/summary.md`).
- Exact-source Release build, strict signature verification and embedded
  provenance all pass. Developer-direct iPad installation/readback/launch also
  pass for `com.taption.studio / 00.02.04 / 206`; launch PID is `6035` and the
  current-session `app_launched` identity matches.
- Archive and exported IPA preserve `00.02.04 (206)` and the exact candidate
  provenance. Archive executable SHA-256 is
  `747b215e78d8a6f6ca0ba5ff61208b9d0d51ea24027b02293aeb5f90ec46fbd7`;
  IPA SHA-256 is
  `646bbaa0158805746dfb1e2f82df6ea0ada8af256c5b19cf8edfa5f186f9b8f4`.

## Distribution gate

- Upload and processing: PASS. Delivery/build ID
  `afd26798-c27b-49df-ac58-081ab22dac43`, Apple ID `6797375445`, `VALID`,
  `INTERNAL_ONLY`, `IN_BETA_TESTING`, and present on App Store Connect.
- Internal group `bd60bcb3-e583-4915-b605-6b1deb16712b`: build 206 attached,
  `hasAccessToAllBuilds=true`, one tester. Action-time browser readback on
  2026-09-07 shows `00.02.04 (206) / 내부 / 테스트 중` with 90 days remaining.
- iPad TestFlight-client lane: PASS. TestFlight showed build 206 and 91.1 MB,
  completed `설치` -> replacement confirmation -> `열기`, and launched Taption
  from that `열기` button. The installed bundle remains
  `com.taption.studio / 00.02.04 / 206`, its bundle-container UUID changed from
  the developer-direct installation, the saved project remained visible, and a
  separate `devicectl` launch returned PID `6402`.
- The Internal tester screen now reports `설치됨 00.02.04 (206)` on iPad Pro
  12.9-inch (6th generation), iOS 26.6.1. CoreDevice still reports
  `builtByDeveloper=true`, so that flag is not used as an install-origin
  discriminator; TestFlight's client transaction, new bundle location and ASC
  tester readback provide the TestFlight-client evidence. The iPhone client
  install/readback/launch lane remains open.
- Full evidence: `ios/Reports/TF7I9P2D4V/` and
  `ios/Reports/REL907E001/`,
  `handoff/00.02.04-206-20260906T170833Z-TF7I9P2D4V/` and
  `handoff/00.02.04-206-20260906T225355Z-REL907E001-IPAD/`.
