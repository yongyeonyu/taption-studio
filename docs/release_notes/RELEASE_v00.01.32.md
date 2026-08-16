# Taption 00.01.32 (133)

- Release app version: `00.01.32`
- Document version: `00.01.32-ios`
- App build number: `133`
- Engine contract: `01.16.00`
- Waveform library: `TaptionWaveformRuntime 01.09.00`
- Cut-analysis runtime: `TaptionCutAnalysisRuntimeV1_1`
- Avatar policy package: `TaptionAvatarPolicy 01.00.00`
- Bottom-menu policy package: `TaptionBottomMenuKit`
- Speech policy package: `TaptionSpeechPolicy 01.02.00`

## Changes

- Adds the bottom-touchpad cut-order editor with video-aspect thumbnails,
  tap-and-arrow movement, long-press drag reordering, horizontal overflow, and
  explicit cancel or confirm behavior in portrait and landscape layouts.
- Applies confirmed cut ordering to project clips and connected subtitle timing
  while suppressing unrelated touchpad input during the reorder session.
- Makes silence segments follow subtitle-segment highlight, long-press movement,
  cancellation, boundary, and add-button interaction rules.
- Keeps cut-order controls, help text, and accessibility copy synchronized in
  the English and Korean localization catalogs.

## Evidence status

- Static version, documentation, localization, and diff checks pass. The
  clip-reorder engine policy passes `6/6` package tests, and the candidate
  iPad Simulator run passes `893/893` tests across 17 suites with zero
  failures and zero skips:
  `ios/Reports/TestResults/TF8K2M6R4P-candidate-r2.xcresult`.
- Source SHA, archive, export, and TestFlight delivery remain separate gates
  and are reported only after each corresponding operation completes.
- Physical iPad interaction is not part of this TestFlight upload cycle and
  remains a separate runtime verification gate.
