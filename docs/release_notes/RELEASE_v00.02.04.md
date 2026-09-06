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
  `hasAccessToAllBuilds=true`, one tester. Browser UI shows
  `00.02.04 (206) / 내부 / 테스트 중` on both the iOS build list and group
  build tab.
- The tester screen still reports installed build `00.01.90 (192)`.
  Developer-direct iPad installation is PASS; TestFlight-client download,
  installation, readback and launch of build 206 remain unproved.
- Full evidence: `ios/Reports/TF7I9P2D4V/` and
  `handoff/00.02.04-206-20260906T170833Z-TF7I9P2D4V/`.
