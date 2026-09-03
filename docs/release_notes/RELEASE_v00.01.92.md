# Taption 00.01.92 (194)

- Release app version: `00.01.92`
- Document version: `00.01.92-ios`
- App build number: `194`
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

- Adds complete AV1 import/edit/preview and WebM output using the pinned
  permissive libaom fallback, bounded frame delivery, Opus audio, independent
  mux readback and selectable Main 8/10-bit SDR, Main 10-bit HLG/PQ and
  separately labelled Professional 12-bit profiles.
- Adds the persistent Noise Filter tab with WebRTC APM and first-party Taption
  Clear Voice, explicit Run/Apply/Bypass/A-B controls and a validated lossless
  ALAC derivative shared by playback, waveform, VAD, recognition, speaker,
  project reopen, NLE and video export routes.
- Keeps original video/audio immutable and excludes DeepFilterNet and its
  unresolved model artifact from product scope.

## Evidence status

- AV1/audio focused Simulator suites pass `59 / 59` in
  `ios/Reports/FULLAV1AUDIO01-focused-final.xcresult`.
- AV1 high-bit profile, capability and output-policy suites pass `17 / 17` in
  `ios/Reports/FULLAV1AUDIO01-highbit-r7.xcresult`.
- The current source compiles for the iOS Simulator through those named-test
  runs; localization generation and catalog checks pass.
- Physical iPad build, install, independent `00.01.92 (194)`/source-SHA
  readback and launch are pending until the connected iPad becomes available.
- Physical AV1 output pixels/readback/performance/thermal and Clear Voice
  listening, save/reopen, routing, VoiceOver and thermal checks remain separate
  gates in `test.md`.

## Distribution gate

- `00.01.92 (194)` has not been archived, exported, uploaded or attached to a
  TestFlight group. Earlier TestFlight evidence is not inherited.
