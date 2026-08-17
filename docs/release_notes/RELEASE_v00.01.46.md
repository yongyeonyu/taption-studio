# Taption 00.01.46 (147)

- Release app version: `00.01.46`
- Document version: `00.01.46-ios`
- App build number: `147`
- Engine source contract: `01.19.00`
- Waveform library: `TaptionWaveformRuntime 01.09.00`
- Cut-analysis runtime: `TaptionCutAnalysisRuntimeV1_1`
- Avatar policy package: `TaptionAvatarPolicy 01.00.00`
- Bottom-menu policy package: `TaptionBottomMenuKit`
- Speech policy package: `TaptionSpeechPolicy 01.02.00`

## Changes

- Routes subtitle preview, player and export geometry through one canonical
  render plan and rejects non-finite or overflowing layout inputs safely.
- Routes real video opacity and equal-power audio ramps through the transition
  effect dispatcher so future transition effects share one materialization path.
- Makes circular touch arbitration deterministic for dense candidate sets and
  rejects malformed touch coordinates without selecting a target.
- Saturates subtitle-drag edge scrolling for extreme frame values while keeping
  the selected segment attached to the live touch coordinate.
- Saves STT1 and STT2 raw subtitle snapshots beside the managed project using
  the displayed media name, cancellable utility-priority file I/O and safe
  timestamp conversion.

## Evidence status

- TaptionCoreEngine: 171 passed, 0 failed.
- TaptionSubtitlePolicy: 28 passed, 0 failed.
- Focused simulator validation: 247 passed, 0 failed, 0 skipped across subtitle,
  transition, speech and interaction suites.
- Localization, documentation, version and whitespace validation passed.
- Physical-device build, install, launch and readback are the requested
  candidate handoff gate; owner-finger interaction remains separately tracked.
