# Taption 00.01.33 (134)

- Release app version: `00.01.33`
- Document version: `00.01.33-ios`
- App build number: `134`
- Engine contract: `01.16.00`
- Waveform library: `TaptionWaveformRuntime 01.09.00`
- Cut-analysis runtime: `TaptionCutAnalysisRuntimeV1_1`
- Avatar policy package: `TaptionAvatarPolicy 01.00.00`
- Bottom-menu policy package: `TaptionBottomMenuKit`
- Speech policy package: `TaptionSpeechPolicy 01.02.00`

## Changes

- Keeps clip reordering active for projects that have the source-subtitle
  structure marker but no source-subtitle assets by reordering the visible
  frame-exact subtitle timeline.
- Preserves fail-closed source-subtitle projection when source truth exists or
  appears during a reorder session, including cancel, confirm, undo and redo
  boundaries.
- Renders cut-order thumbnails at the active display scale for sharper iPad
  presentation and removes the touch-widget outer border only while cut-order
  mode is active.

## Evidence status

- Static version and documentation validation pass, and the release checkpoint
  executes `1/1` test with zero failures and zero skips:
  `ios/Reports/TestResults/RL7P4D9K2M-version-r2.xcresult`.
- The focused thumbnail and chrome policy lane passes `3/3` tests, and the
  combined clip-reorder, document-bridge, touch-widget and input-visibility
  regression lane passes `48/48` tests with zero failures and zero skips:
  `ios/Reports/TestResults/CR8V2N5Q4L-focused-r2.xcresult` and
  `ios/Reports/TestResults/CR8V2N5Q4L-related-r2.xcresult`.
- Source SHA, physical-device build, install, launch and installed-app identity
  readback are separate candidate gates and are reported only after each
  corresponding operation completes.
- Owner-finger verification of clip movement, subtitle synchronization,
  thumbnail sharpness and touch-widget chrome remains a separate physical
  interaction gate.
