# Taption 00.00.70 (71)

- Release app version: `00.00.70`
- Document version: `00.00.70-ios`
- App build number: `71`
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

## Evidence status

- Package tests passed: `TaptionCoreEngine` 87/87,
  `TaptionSubtitlePolicy` 13/13, `TaptionSpeechPolicy` 5/5 and
  `TaptionAvatarPolicy` 9/9.
- Focused iPad-simulator validation passed 333/333 with no failures or skips;
  its xcresult zero-execution gate confirmed all 333 tests ran.
- Documentation validation and generated localization consistency passed.
- Version agreement, signed device build, installation and installed
  version/source readback are required for this candidate.
- Physical iPad interaction remains required for clip-boundary playback,
  long-press subtitle movement, Canvas adjustment, fullscreen playback, Auto
  Caption completion and final 30:70/model boundary evidence. A successful
  install and launch alone do not prove those behaviors.
