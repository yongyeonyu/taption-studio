# RELEASE v01.02.27

Release app version: `01.02.27`
Document version: `01.02.27-ios`
App build number: `259`

## Changes

- Retains subtitle-track static preparation across playback-only SwiftUI body
  reevaluations while keeping playhead, selection and edit overlays dynamic.
- Preserves frame-native subtitle timing through add, manual edit and ripple
  write-back paths without cumulative seconds-domain drift.
- Corrects the minimum-one-frame acceptance test to compare the authoritative
  integer frame domain instead of a bit-exact floating-point seconds delta.

## Validation

- Connected-iPad preparation and frame-grid focused tests PASS.
- The identical 30-minute HEVC/AAC fixture with 1,000 subtitles is used for
  baseline/candidate playback A/B; detailed CPU/RSS evidence is retained under
  `ios/Reports/Instruments/`.
- Generic iOS and Release builds PASS. Connected-iPad Release
  install/launch/readback PASS at `01.02.27 (259)`.
- TestFlight archive/export/upload PASS. App Store Connect is
  `VALID / INTERNAL_ONLY`; delivery UUID
  `103bdd08-70d5-48ee-b45a-718a1cc43b9f`.
- TestFlight remains internal-only; public App Store distribution remains on
  the existing legal/product HOLD.
