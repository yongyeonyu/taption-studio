# Taption 00.00.62 (63)

- Release app version: `00.00.62`
- Document version: `00.00.62-ios`
- App build number: `63`
- Engine contract: `01.09.00`
- Waveform library: `TaptionWaveformRuntime 01.09.00`

## Changes

- Corrected the editor palette so an injected theme catalog now owns its
  surfaces, semantic accents, state colors, playhead colors, direct-control
  accents and contrast ink consistently instead of mixing in bundled defaults.
- Updated the focused theme source contracts to match the packaged catalog's
  current zoom badge, help badge and scissors tint ownership.
- Added a regression test that mutates an injected catalog and verifies every
  affected palette path resolves from that catalog.

## Evidence status

- `TaptionThemeKit` package tests passed `5/5`.
- The focused palette and theme source suites passed `19/19` with no failures
  or skips on the arm64 iPad simulator.
- The complete `TaptionTests` suite executed `6,218` tests: `6,200` passed,
  `16` failed and `2` skipped. None of the remaining failures are in the theme
  owner changed by this candidate; they remain separate timeline, speech,
  media, export and architecture evidence gaps.
- The candidate version checkpoint passed `1/1`, and the arm64 iPad simulator
  build-for-testing completed successfully.
- Physical-device build/install and installed-app readback are pending for this
  exact commit. No physical interaction result is claimed.
