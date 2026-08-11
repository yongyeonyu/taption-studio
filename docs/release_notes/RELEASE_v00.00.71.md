# Taption 00.00.71 (72)

- Release app version: `00.00.71`
- Document version: `00.00.71-ios`
- TestFlight build number: `72`
- Engine contract: `01.09.00`
- Waveform library: `TaptionWaveformRuntime 01.09.00`
- Cut-analysis runtime: `TaptionCutAnalysisRuntimeV1_1`
- Avatar policy package: `TaptionAvatarPolicy 01.00.00`

## Changes

- Added monotonic cut-analysis stages, precision-specific estimated time and a
  detailed Auto Caption progress log. The app reports whether a real boundary
  model produced a decision; otherwise final VAD gaps use the deterministic
  30:70 fallback before the exact-cut override.
- Removed the retained subtitle-follow main-queue hop at playback boundaries,
  fixed the highlighted-row warning popup anchor, rejected sub-threshold
  long-press moves and kept the selected subtitle's boundary arrows visible
  during live movement.
- Added the clip-segment row and active highlight to the global canvas, restored
  Canvas reset semantics, added 30% out-of-guide dimming in adjust mode and
  localized the Korean Canvas label as `화면`.
- Added the player fullscreen handle, bold zoom values, compact 5 x 5 avatar
  expression grid, speaking-avatar preview and current-cue expression override.
  Avatar template export continues to use the system Files destination picker.
- Kept the clip-boundary delete control anchored to its canonical seam while
  slowly scrubbing across a clip boundary.
- Optimized the review-source `TaptionCutAnalysisKit` gradual-transition scan,
  cancellation and frame/FPS timestamp truth. This candidate continues to ship
  the immutable `TaptionCutAnalysisRuntimeV1_1`; adopting the optimized source
  requires a separately sealed runtime and app-reference change.

## Evidence status

- Candidate-specific version agreement and documentation validation passed.
- Package tests passed: `TaptionCoreEngine` 87/87,
  `TaptionSubtitlePolicy` 14/14, `TaptionSpeechPolicy` 5/5,
  `TaptionAvatarPolicy` 9/9 and `TaptionCutAnalysisKit` 112/112.
- The iPad-simulator release checkpoint passed 1/1; its xcresult
  zero-execution gate confirmed that the selected test executed.
- Serialized archive, export, upload acceptance and App Store Connect processing
  are separate distribution evidence and must be reported independently.
- Physical iPad interaction remains required for clip-boundary playback,
  long-press subtitle movement, Canvas adjustment, fullscreen playback, Auto
  Caption completion and final 30:70/model boundary evidence.
- The optimized cut-analysis source is not the app's active v1.1 binary, and no
  v1.2 runtime or physical-device performance claim is made by this candidate.
- This upload is for internal TestFlight testing. Public-release blockers in
  `docs/planning_queue/ACTION_ITEMS.md` remain open.
