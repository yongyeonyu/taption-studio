# Taption 00.01.37 (138)

- Release app version: `00.01.37`
- Document version: `00.01.37-ios`
- App build number: `138`
- Engine contract: `01.18.00`
- Waveform library: `TaptionWaveformRuntime 01.09.00`
- Cut-analysis runtime: `TaptionCutAnalysisRuntimeV1_1`
- Avatar policy package: `TaptionAvatarPolicy 01.00.00`
- Bottom-menu policy package: `TaptionBottomMenuKit`
- Speech policy package: `TaptionSpeechPolicy 01.02.00`

## Changes

- Adds frame-exact clip dissolve transitions with optional equal-power audio,
  managed-project persistence, FCPXML interchange, and matching player/export
  composition.
- Adds the transition boundary editor and improves clip reorder selection,
  theme contrast, animation continuity, transition-conflict confirmation, and
  240 Hz input-path performance.
- Replaces bottom-menu text with theme-aware accessible icons and unifies the
  Chapter, Subtitle, Auto Caption, and Settings popup frames and footer actions.
- Keeps subtitle styling visually fixed across canvas ratios and resolutions,
  makes canvas resolution/reset previews immediate, and aligns the requested
  editor overlay radius and sound-control spacing.

## Evidence status

- TaptionCoreEngine package tests execute `153/153` with zero failures.
- Candidate-focused simulator regression executes `1103/1103` with zero
  failures; the final theme/canvas and popup/footer reruns execute `100/100`
  and `108/108` respectively with zero failures.
- Clip reorder input measures p95 `0.050 ms`, maximum `0.075 ms`; coalesced
  document preview work measures p95 `3.123 ms`, maximum `3.147 ms`, below the
  `4.167 ms` work budget.
- Localization, documentation, version validation, and a generic iOS device
  build pass for the source batch. The version-cut checkpoint and signed
  candidate build are rerun before device installation.
- Physical iPad/iPhone interaction, installed version/build/SHA readback,
  TaptionCoreEngine XCFramework generation, TestFlight processing, and final
  merge state are recorded separately when completed.
