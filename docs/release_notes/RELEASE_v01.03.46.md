# RELEASE v01.03.46

Release app version: `01.03.46`
Document version: `01.03.46-ios`
App build number: `378`

Status: `PLAYHEAD_CLIP_SELECTION_AND_THEME_READABILITY` /
`CONNECTED_IPAD_INSTALLED` / `NOT_UPLOADED`

## Scope

- Keeps the selected NLE clip synchronized with the playhead when playback or
  scrubbing crosses a clip boundary. The selected clip's trim arrows appear
  immediately without an extra tap and no longer remain on the previously
  tapped clip.
- Makes light themes readable throughout the editor: primary and subtitle-row
  text use dark ink, recent-project and project-browser surfaces follow the
  selected palette, special-button icons remain visible, and time/frame widgets
  no longer retain a dark-only background.
- Replaces harsh near-white light surfaces with subdued tinted surfaces and
  labels theme swatches as dark, light or contrast families so their appearance
  mode is distinguishable before selection.
- Retains the existing ten accent palettes and routes boundary handles, segment
  arrows, waveform roles and editor chrome through the selected palette.

## Verification

- Connected-iPad focused version, playhead/clip-selection and accent-palette
  tests: **17/17 PASS**, failures `0`, skipped `0`.
- xcresult:
  `ios/Reports/TestResults/release-01.03.46-378-focused-20260719.xcresult`.
- Generic iOS build: PASS.
- Connected-iPad device build, install and launch: PASS.
- Installed-app readback: `com.taption.app 01.03.46 (378)` PASS.
- Device logs: `ios/Reports/Logs/device-build.log`,
  `ios/Reports/Logs/device-install.log`, and
  `ios/Reports/Logs/device-launch.log`.
- `validate_version.sh`: PASS (`Version OK: 01.03.46`).
- Full `TaptionTests` is intentionally not run because the retained
  `Import.swift:677` crash is outside this release scope.
- TestFlight archive/upload was not requested or performed. Install/readback
  proof remains separate from owner-visible playback and theme review.
