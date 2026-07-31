# Taption 01.06.64 (696)

- Release app version: `01.06.64`
- Document version: `01.06.64-ios`
- App build number: `696`

This candidate moves the touch widget's Marker & Memo shortcut from a
stationary long press to a completed one-finger double tap.

## Touch widget gesture contract

- A simple one-finger double tap opens Marker & Memo when the second tap is
  released.
- A cancelled second tap performs no marker action.
- Holding the second tap and crossing the horizontal shuttle threshold starts
  shuttle playback and suppresses Marker & Memo for that sequence.
- The existing short hold for frame-precise playhead movement remains
  unchanged.
- A subtitle-split draft retains its existing double-tap confirmation meaning.

## Localization and regression coverage

- The touch-widget hint and help slide describe the one-finger Marker & Memo
  shortcut in English and Korean; the fully translated help slide is updated
  in every supported language.
- Policy and source-contract tests pin release-only marker activation, shuttle
  arbitration, cancellation, split confirmation and removal of the old
  marker long-press route.

## Required gates

- Pass localization, version and documentation validation.
- Execute the focused trackpad policy, shuttle, knob and help suites with
  nonzero execution.
- Pass the release checkpoint and a serialized signed iOS Release build.
- Commit and push the complete candidate before connected-iPad installation.
- Install, launch and read back `01.06.64 (696)` on the connected iPad.
- Keep install/readback separate from direct physical interaction observation.

## Evidence status

- Localization generation and catalog validation pass.
- The focused simulator regression executes 138 tests with 138 passed, 0
  failed and 0 skipped. Evidence:
  `ios/Reports/20260801-stage3-marker-double-tap.xcresult`.
- The release checkpoint executes 1 test with 1 passed, 0 failed and 0
  skipped. Evidence: `ios/Reports/20260801-696-release-checkpoint.xcresult`.
- The signed Release build and connected-iPad install/readback remain pending.
