# Taption 00.01.41 (142)

- Release app version: `00.01.41`
- Document version: `00.01.41-ios`
- App build number: `142`
- Engine contract: `01.18.00`
- Waveform library: `TaptionWaveformRuntime 01.09.00`
- Cut-analysis runtime: `TaptionCutAnalysisRuntimeV1_1`
- Avatar policy package: `TaptionAvatarPolicy 01.00.00`
- Bottom-menu policy package: `TaptionBottomMenuKit`
- Speech policy package: `TaptionSpeechPolicy 01.02.00`

## Changes

- Standardizes app toggle switches on the shared Taption control style while
  preserving their existing commands, accessibility labels, and theme state.
- Corrects bottom-menu icon foreground contrast across the seven split themes,
  including the Pastel Sky lower-bar treatment.

## Evidence status

- Admitted app-behavior source is
  `045a892e828bb581d8a78df41376110bb2631251`; this candidate cut changes only
  the complete version/build owners and this active release note.
- Version agreement, signed device build, install, launch, and installed-app
  readback are pending for this candidate.
- Owner-finger interaction verification and TestFlight/App Store distribution
  remain separate gates.
