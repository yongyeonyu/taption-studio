# Taption 00.01.24 (125)

- Release app version: `00.01.24`
- Document version: `00.01.24-ios`
- TestFlight build number: `125`
- Engine contract: `01.14.00`
- Waveform library: `TaptionWaveformRuntime 01.09.00`
- Cut-analysis runtime: `TaptionCutAnalysisRuntimeV1_1`
- Avatar policy package: `TaptionAvatarPolicy 01.00.00`
- Bottom-menu policy package: `TaptionBottomMenuKit`
- Speech policy package: `TaptionSpeechPolicy 01.02.00`

## Changes

- Gives a split clip one subtitle-style black/white/red move preview, suppresses
  the stale retained source copy, removes the extra insertion guide and keeps
  the move active through edge auto-scroll at every zoom ratio.
- Lets whole-subtitle and multi-segment moves consume actual viewport edge
  scrolling into their live frame target while preserving one document, undo
  and save commit on release.
- Keeps outward pinch release at its continuously measured zoom and removes the
  obsolete triangle-preset fling destination; the explicit triangle control
  remains available.
- Restores project-bundled waveform peaks off the main actor and reuses exact
  memory or disk cache hits without scheduling a duplicate full-media decode.

## Evidence status

- Frozen pre-cut source base:
  `23c00dd644fce87c1c767f7e5c3c19b074807009`.
- Pre-cut focused Simulator regression passed `224/224`, split/move model
  regression passed `3/3`, and waveform restore/cache/offload regression passed
  `9/9`, all with zero failures or skips.
- Pre-cut CoreEngine pinch-fling policy test passed `1/1`; the retained
  subtitle live-surface proxy measured p95 `0.030 ms` and max `0.086 ms`, below
  the `4.167 ms` synchronous-work budget.
- Version agreement, final checkpoint, serialized Release device build,
  signing, install, launch and bundle/version/build/source-SHA readback must
  pass for the clean candidate revision.
- Connected-iPad split-clip movement, clip and subtitle edge auto-scroll,
  continuous outward-pinch release, explicit triangle zoom, touch-widget drag
  across zoom ratios and current-session console/iCloud logs must be captured
  as distinct physical evidence.
- Owner-finger gesture feel remains separate from device automation and must
  not be inferred from a passing runner or simulator result.
- TestFlight/App Store upload is not authorized for this cycle.
