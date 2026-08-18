# Taption 00.01.47 (148)

- Release app version: `00.01.47`
- Document version: `00.01.47-ios`
- App build number: `148`
- Engine source contract: `01.19.00`
- Waveform library: `TaptionWaveformRuntime 01.09.00`
- Cut-analysis runtime: `TaptionCutAnalysisRuntimeV1_1`
- Avatar policy package: `TaptionAvatarPolicy 01.00.00`
- Bottom-menu policy package: `TaptionBottomMenuKit`
- Speech policy package: `TaptionSpeechPolicy 01.02.00`

## Changes

- Chooses the subtitle seam nearest a dissolve edit point so a cue that starts
  on the playhead's right side stays on that side after transition alignment.
- Commits the subtitle-time popup's submitted Ripple state and final frames
  instead of replacing them with a stale live-preview draft.
- Uses one player presentation width for subtitle layout and rasterization so
  enlarged subtitle backgrounds keep their text vertically centered.
- Converts subtitle-move touches into viewport coordinates, keeping the center
  60% stationary and using constant x1.0 edge scrolling only in the outer 20%.

## Evidence status

- Static version, documentation, localization and whitespace validation passed.
- `TaptionCoreEngine` passed 171 tests and `TaptionSubtitlePolicy` passed 28
  tests with no failures.
- The focused iPad simulator run passed 669 tests with 0 failures and 0 skips,
  covering transition, subtitle-time, player-overlay and timeline-gesture
  owners.
- Connected-iPad Release build, install, launch and version/SHA readback are the
  requested handoff gate; owner-finger interaction remains separate.
