# Taption 01.06.60 (692)

- Release app version: `01.06.60`
- Document version: `01.06.60-ios`
- App build number: `692`

This candidate expands the editor appearance system and keeps the established
project canvas stable when media is appended, without changing source frame,
subtitle timing, project-data or export contracts.

## Theme system

- Settings now presents six distinct dark palettes, six distinct light
  palettes and six split palettes.
- Three split palettes use a light upper editor with dark lower controls; the
  other three use a dark upper editor with light lower controls.
- Bottom navigation, transport, zoom, special controls and touch surfaces all
  follow the lower split-palette surface instead of the upper editor surface.
- Every palette owns semantic surface, text, accent, warning, playhead and
  subtitle-boundary colors, with contrast and persistence coverage.

## Stable video canvas and subtitle overlay

- Appending a clip from Album no longer replaces an established project
  canvas with the dimensions of the newly selected clip.
- The timeline still refreshes its primary FPS from all clips, while canvas
  resolution remains project state.
- The obsolete largest-clip automatic canvas-resolution policy and its
  user-visible status message are removed.
- The canonical subtitle presentation remains over the video after a clip is
  appended instead of moving into a newly introduced letterbox band.

## Required gates

- Pass version, localization and documentation validation.
- Pass the focused theme, contrast, persistence, mixed-source FPS and Album
  append canvas regression suites with nonzero execution.
- Pass the release checkpoint test and a serialized generic iOS Release build;
  read back `01.06.60 (692)` from the built app bundle.
- Commit and push the complete candidate before connected-iPad installation.
- Install, launch and read back `01.06.60 (692)` on the connected iPad.
- Keep install/readback separate from direct physical visual observation.

## Evidence status

- Version, localization and documentation validation pass.
- The focused simulator regression executes 47 tests across three suites with
  47 passed, 0 failed and 0 skipped. Evidence:
  `ios/Reports/theme-canvas-focused-20260801-r3.xcresult`.
- The release checkpoint executes `1/1` and passes. Evidence:
  `ios/Reports/20260801-692-release-checkpoint.xcresult`.
- The serialized generic iOS Release build passes and the built app bundle
  reads back `01.06.60 (692)`. Build log:
  `ios/Reports/Logs/20260801-692-generic-release-build.log`.
- Source commit `d46310758` is pushed to `origin/main`, then built as a signed
  Release, installed and launched on the connected iPad Pro (12.9-inch,
  6th generation).
- Connected-device app readback reports bundle `com.taption.app`, version
  `01.06.60` and build `692`. Evidence:
  `ios/Reports/20260801-692-device-app-readback.json`.
- Direct physical visual behavior remains owner-observed evidence.
