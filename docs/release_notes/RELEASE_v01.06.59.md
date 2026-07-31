# Taption 01.06.59 (691)

- Release app version: `01.06.59`
- Document version: `01.06.59-ios`
- App build number: `691`

This candidate completes the queued immediate-edit, video-input, Home preview,
split-theme and popup-style refinements without changing source frame, subtitle
timing, project-data or export contracts.

## Immediate editing and touch routing

- Two-finger subtitle split and delete publish their visible result in the same
  input callback instead of waiting for another drag, timer or UX event.
- Two-finger slice preview no longer waits on the old dwell promotion path and
  stays within the 240 Hz synchronous input budget contract.
- Subtitle-split mode keeps trackpad, pinch and viewport writes isolated to the
  split preview playhead; normal-mode trackpad behavior remains unchanged.
- Eraser mode changes use the same centered confirmation treatment as the
  subtitle scissors mode.

## Video, Home and appearance

- Video-surface drags are owned by the player instead of leaking into the
  subtitle editor, and taps on the usable video surface toggle playback.
- Recent projects without a saved playhead request the exact first video frame
  and recover legacy FCPXML media references when a sidecar is unavailable.
- Split themes keep the editing canvas light while the bottom menu, transport,
  zoom and special-button control islands use the dark touch-widget material.
- Marker previews can appear for warnings without a marker, and marker editing
  uses the requested 50 percent modal scrim.
- Settings, subtitle tools, learning, search, marker, Help, export, analysis and
  touch-action popups share the Home card surface, subtle hairline and shallow
  shadow while preserving semantic warning and destructive colors.

## Required gates

- Pass version, localization and documentation validation.
- Pass the focused popup, theme, video-input, recent-project, subtitle-row,
  trackpad-routing and immediate-edit suites with nonzero execution.
- Pass the release checkpoint test and a serialized generic iOS Release build;
  read back `01.06.59 (691)` from the built app bundle.
- Commit and push the complete candidate before connected-iPad installation.
- Install, launch and read back `01.06.59 (691)` on the connected iPad.
- Keep install/readback separate from direct physical visual or touch
  observation.

## Evidence status

- Version, localization and documentation validation pass.
- The scoped simulator regression executes 234 tests across 15 suites with
  234 passed, 0 failed and 0 skipped, including the `1/1` release checkpoint.
  Evidence: `ios/Reports/20260801-005452-691-scoped-regression.xcresult`.
- The serialized generic iOS Release build passes and the built app bundle
  reads back `01.06.59 (691)`. Build log:
  `ios/Reports/Logs/20260801-691-generic-release-build.log`.
- Committed-SHA, connected-iPad install and installed-app readback remain to be
  run.
- Direct physical visual and touch behavior remains owner-observed evidence.
