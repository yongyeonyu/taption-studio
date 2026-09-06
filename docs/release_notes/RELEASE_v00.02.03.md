# Taption 00.02.03 (205)

- Release app version: `00.02.03`
- Document version: `00.02.03-ios`
- App build number: `205`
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

- Uses authored Korean `실행` for Noise Filter, places its controls inside VAD,
  and prepares a local project before processing previously unsaved video.
- Fits the read-only theme preview to an iPad portrait canvas using editor UI.
- Batches automatic cut refinement requests and confirms temporally isolated
  spatial cuts while retaining fade and camera-motion vetoes.
- Clears stale source-subtitle projection after source-less restoration and
  session reset, allowing valid boundary trims without weakening source guards.
- Retains the previous continued-processing stale-task/expiration guards.

## Evidence status

- Frozen app-source candidate: `7118e01ae02484ecc84b6bf30e6e1e1442a2ecd6`
  (`MI9P7D2Q4V`). Later evidence-only commits are not new app candidates.
- Before integration: preview focused tests 27/27 and UI 1/1; noise-filter
  focused tests 64/64 and UI 1/1; cut focused tests 40/40; subtitle projection
  focused tests 37/37. Final candidate validation is recorded separately.
- Actual-video Mac pilots show improved cut timing/detection; these are not
  iPad performance, full-recall or zero-frame-error acceptance evidence.
- Integrated focused Simulator tests: 179 executed, 179 passed, zero failed or
  skipped, xcodebuild exit 0 (`ios/Reports/MI9P7D2Q4V/focused.xcresult`).
- Version, documentation and localization static checks pass. Exact clean-source
  Release build (exit 0), strict signature verification and generated provenance
  match the frozen candidate.
- Developer direct installation on iPad Pro 12.9-inch (6th generation), iOS
  26.6.1: PASS. Device app-list readback is `com.taption.studio / 00.02.03 / 205`;
  launch PID 5678 and current-session `app_launched` identity also pass.
- Evidence: `handoff/00.02.03-205-20260906T153002Z-MI9P7D2Q4V-IPAD/`.
  Independent device-side executable hash/embedded-SHA extraction remains
  unproved; generated local build provenance is recorded separately.
- Physical noise processing, portrait preview touch/render, original-project
  trim release/Undo/reopen, continued-task completion, long-video cancellation,
  memory/thermal and output parity remain open in `test.md`.
- Sealed manual cut runtime and TransNet app integration are unchanged/unadmitted.

## Distribution gate

- This build is requested for developer-signed iPad verification only.
- Archive, upload, App Store Connect processing, TestFlight-client install and
  tester visibility are not authorized and remain unproved.
