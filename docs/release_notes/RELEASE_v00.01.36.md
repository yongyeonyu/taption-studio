# Taption 00.01.36 (137)

- Release app version: `00.01.36`
- Document version: `00.01.36-ios`
- App build number: `137`
- Engine contract: `01.17.00`
- Waveform library: `TaptionWaveformRuntime 01.09.00`
- Cut-analysis runtime: `TaptionCutAnalysisRuntimeV1_1`
- Avatar policy package: `TaptionAvatarPolicy 01.00.00`
- Bottom-menu policy package: `TaptionBottomMenuKit`
- Speech policy package: `TaptionSpeechPolicy 01.02.00`

## Changes

- Makes a repeated stationary touch-widget hold leave x0.5 precise-search mode
  and restore ordinary x1.0 navigation without treating the release as a tap.
- Makes a repeated held one-finger double-tap drag leave fast-search mode and
  restore ordinary x1.0 navigation.
- Shows the canvas movement grid at the actual 10-point movement interval,
  allows fine positioning when the source is smaller than the canvas, uses a
  2-point frame border for reduced content, and publishes retained-player
  movement before the input callback returns.
- Highlights a clip-reorder thumbnail immediately on touch-down while keeping
  tap selection, long-press drag, cancellation, and confirmation behavior.

## Evidence status

- Candidate-focused simulator regression executes `1042/1042` tests in 23
  suites with zero failures and zero skips:
  `ios/Reports/REL8P2K6M4/candidate-focused-r2.xcresult`.
- The source-package contract executes `145/145` tests in 17 suites with zero
  failures: `ios/Reports/REL8P2K6M4/core-engine-package-tests.log`.
- Static version agreement and documentation validation pass in
  `ios/Reports/REL8P2K6M4/validate-version-precommit.log` and
  `ios/Reports/REL8P2K6M4/validate-documentation-precommit.log`.
- Exact candidate SHA and physical-device build/install/launch plus installed
  identity readback remain gates to record after commit and push.
- Owner-finger verification of the changed touch-widget, canvas-adjustment, and
  clip-reorder interactions remains a separate physical interaction gate.
- TestFlight or App Store distribution is not requested for this candidate.
