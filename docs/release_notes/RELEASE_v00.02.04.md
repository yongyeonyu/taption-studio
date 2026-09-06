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

- Candidate app-source SHA: pending final validation and commit.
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
- Exact-source device build/install/readback, archive provenance and
  distribution readback are pending below.

## Distribution gate

- App Store Connect upload, processing, Internal-group attachment and browser
  tester visibility are authorized for this candidate but not yet proved.
- Developer-direct iPad installation and TestFlight-client installation remain
  separate gates.
