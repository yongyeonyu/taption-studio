# Taption 00.01.25 (126)

- Release app version: `00.01.25`
- Document version: `00.01.25-ios`
- TestFlight build number: `126`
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
- Reserves two direct timeline touches for pinch across both the window gesture
  owner and the waveform raw-touch scrub overlay, preventing an inward pinch
  from publishing a simultaneous playhead move or restoring stale zoom width.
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
- Connected-iPad pinch regression passed `1/1`: projected width changed
  `1366 -> 1562.306 -> 1366`, the playhead stayed `0 -> 0`, and measured
  retained pinch work peaked at `2.391 ms` zooming in and `1.594 ms` zooming
  out against the `4.167 ms` budget.
- Connected-iPad touch-widget drag passed `1/1` across minimum, middle and
  maximum zoom, and clip drag reorder passed `1/1` with post-release visual
  evidence.
- Version agreement, final checkpoint, serialized Release device build,
  signing, install, launch and bundle/version/build/source-SHA readback must
  pass for the clean candidate revision.
- Subtitle edge auto-scroll remains covered by focused interaction/source
  regression; an exact owner-finger edge-crossing observation remains open.
- Owner-finger gesture feel remains separate from device automation and must
  not be inferred from a passing runner or simulator result.
- TestFlight/App Store upload is not authorized for this cycle.
