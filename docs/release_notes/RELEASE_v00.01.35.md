# Taption 00.01.35 (136)

- Release app version: `00.01.35`
- Document version: `00.01.35-ios`
- App build number: `136`
- Engine contract: `01.16.00`
- Waveform library: `TaptionWaveformRuntime 01.09.00`
- Cut-analysis runtime: `TaptionCutAnalysisRuntimeV1_1`
- Avatar policy package: `TaptionAvatarPolicy 01.00.00`
- Bottom-menu policy package: `TaptionBottomMenuKit`
- Speech policy package: `TaptionSpeechPolicy 01.02.00`

## Changes

- Rejects transient non-finite clip-thumbnail geometry and malformed media
  aspect ratios before they can reach SwiftUI or Core Animation during clip
  reordering.
- Settles cancelled clip drags before a new selection and enables the valid
  left or right move button whenever a non-dragging thumbnail is selected.
- Starts subtitle movement edge scrolling in the left `0...10%` and right
  `90...100%` bands of the current viewport, including the far-left state
  where no insertion cursor is available.
- Allows a silence-segment body long press to enter the same whole-segment
  movement lifecycle as a regular subtitle, including the low-zoom path.

## Evidence status

- The candidate regression executes `889/889` tests in 15 suites with zero
  failures and zero skips, including the exact release checkpoint:
  `ios/Reports/RLS8P3V6N2/candidate-regression-r1.xcresult`.
- In that synthetic lane, clip-reorder synchronous input p95 is `0.052 ms`;
  coalesced document work p95 is `3.387 ms` and max is `3.483 ms`, within the
  `4.167 ms` work budget. This is not physical-motion evidence.
- Static version agreement and documentation validation pass in
  `ios/Reports/RLS8P3V6N2/validate-version-pretest.log` and
  `ios/Reports/RLS8P3V6N2/validate-documentation-pretest.log`.
- Exact candidate SHA, physical-device build/install/launch and installed-app
  identity readback remain gates to be recorded after each corresponding
  operation completes.
- Owner-finger verification of clip movement, subtitle edge scrolling, silence
  movement and sustained physical motion remains a separate interaction gate.
