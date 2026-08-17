# Taption 00.01.39 (140)

- Release app version: `00.01.39`
- Document version: `00.01.39-ios`
- App build number: `140`
- Engine contract: `01.18.00`
- Waveform library: `TaptionWaveformRuntime 01.09.00`
- Cut-analysis runtime: `TaptionCutAnalysisRuntimeV1_1`
- Avatar policy package: `TaptionAvatarPolicy 01.00.00`
- Bottom-menu policy package: `TaptionBottomMenuKit`
- Speech policy package: `TaptionSpeechPolicy 01.02.00`

## Changes

- Recalculates clip starts, project duration, subtitles, waveform, ruler,
  playhead, playback, and export from one frame-exact transition projection
  whenever a dissolve is added, resized, removed, or affected by reordering.
- Preserves subtitle identity and count across transition remapping, restores
  exact subtitle boundaries after dissolve removal, and renders dissolve
  endpoints as deterministic `100/0` through `0/100` opacity.
- Adds the 21 pt bottom-aligned transition handle, 50% overlap dimming,
  transition-only resize arrows, arrow-priority hit testing, scrim cancellation,
  dissolve snap points, and clip-cut disabling inside the overlap.
- Allows signed-frame subtitle time editing and optional ripple movement with
  live timeline preview, negative-time preservation, and black/silent project
  tail extension when subtitles move beyond the source video.
- Restores stable-ID clip reordering and atomic canvas-setting undo, and reduces
  the bottom-menu icon stroke weight while retaining its layout and touch areas.

## Evidence status

- The frozen app source at `2c81be78cdec3fea1c9ae8b1367cec90ec808666`
  executes the focused app regressions `102/102`, export regressions `54/54`,
  writer regressions `8/8`, and TaptionCoreEngine package tests `154/154`, with
  zero failures and zero skips in the recorded result sets.
- Static version, localization, documentation, and diff validation plus the
  serialized arm64 iPad simulator build pass for the frozen app source.
- Connected-iPad Release build, install, launch, installed identity, and
  embedded-SHA readback are pending for this candidate.
- Owner-finger verification and TestFlight/App Store distribution remain
  separate, unrequested gates.
