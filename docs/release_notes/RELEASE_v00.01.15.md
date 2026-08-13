# Taption 00.01.15 (116)

- Release app version: `00.01.15`
- Document version: `00.01.15-ios`
- TestFlight build number: `116`
- Engine contract: `01.12.00`
- Waveform library: `TaptionWaveformRuntime 01.09.00`
- Cut-analysis runtime: `TaptionCutAnalysisRuntimeV1_1`
- Avatar policy package: `TaptionAvatarPolicy 01.00.00`
- Bottom-menu policy package: `TaptionBottomMenuKit`
- Speech policy package: `TaptionSpeechPolicy 01.02.00`

## Changes

- Persists speaker-avatar choices through project save and reopen and labels
  the Core Engine product as a library in user-facing Help.
- Publishes autosave backup generations atomically, rejects stale export
  completions, reports measured VAD progress, and blocks manual analysis when
  no primary media is loaded.
- Preserves frame-cache splice identity while reducing duplicate text-route
  copies and retaining exact playback-boundary truth.
- Improves touch-widget shuttle and frame-jump behavior, global-canvas preview
  selection, subtitle styling, AV1/proxy caches, and temporary-workspace
  transaction safety.
- Advances the Core Engine contract to `01.12.00` for the public global-canvas
  preview and touch-widget long-press policies.

## Evidence status

- Frozen pre-cut app-source base:
  `bc25f81acb287f2bf99fd4de5b693eabca5edb38`.
- The exact candidate revision must be a clean version-cut commit and is read
  back from the installed app rather than inferred from this document.
- Current-source Core Engine and focused Simulator regression passed before the
  version cut; candidate version agreement, Release build, signing, install,
  launch, and installed identity must pass for this device cycle.
- This cycle is authorized for direct iPad installation and identity readback
  only. TestFlight upload and physical interaction behavior remain unproved.
