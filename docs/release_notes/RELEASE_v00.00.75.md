# Taption 00.00.75 (76)

- Release app version: `00.00.75`
- Document version: `00.00.75-ios`
- App build number: `76`
- Engine contract: `01.09.00`
- Waveform library: `TaptionWaveformRuntime 01.09.00`
- Cut-analysis runtime: `TaptionCutAnalysisRuntimeV1_1`
- Avatar policy package: `TaptionAvatarPolicy 01.00.00`

## Changes

- Normalizes popup margins, rounded clipping, model rows, subtitle-style
  controls, speaker cards and editor chrome placement across supported themes.
- Improves global-canvas segment contrast, viewport/playhead visibility,
  fullscreen controls, video-volume placement and subtitle/avatar alignment.
- Packages touch-widget tap, pinch, shuttle, pan and boundary-crossing behavior,
  including quick pinch-to-fit, double-tap `I`, safe two-finger boundary detach
  and subtitle/clip haptic detents.
- Makes video-canvas adjustment continuous within the 240 Hz input budget and
  emits a distinct detent when the drag moves between snapped grid lines.
- Rejects stale source-subtitle projections and prevents trackpad boundary
  alignment from trimming, merging, pushing or deleting an overlapping cue.

## Evidence status

- The reviewed pre-cut source passed TaptionCoreEngine 93/93, TaptionThemeKit
  8/8, the focused iPad simulator selection 230/230 and engine import-boundary
  validation 13/13, with zero failures or skips.
- The arm64 iPad simulator Debug build, documentation validation, diff checks,
  version agreement and the four-literal release-checkpoint contract passed.
  The named checkpoint command reached exit status 0, but its result-bundle
  summary could not be retained after the disk filled; a clean evidence retry
  was blocked while linking for the same capacity reason. The serialized
  Release device build passed.
- Candidate source revision:
  `9a5486f29dc30820343c0553de1cb1a2d094679e`; embedded build tag:
  `main@9a5486f29dc3`. No app source changed before the physical install.
- USB-connected iPad build, install, launch and installed-app readback passed:
  `00.00.75 (76)` on iPad Pro 12.9-inch (6th generation), iPadOS 26.5.2
  (`23F84`). Current-session app and input logs were preserved in the handoff
  cycle.
- Physical 240 Hz latency, trackpad haptics, gesture behavior and all-theme
  visual inspection remain unproved until directly observed on representative
  media; installation alone does not close these gates.
- Archive, TestFlight/App Store upload and processing are not requested for this
  candidate and remain unproved.
- Public-release blockers in `docs/planning_queue/ACTION_ITEMS.md` remain open.
