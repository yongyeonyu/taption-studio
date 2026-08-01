# Taption 01.06.68 (700)

- Release app version: `01.06.68`
- Document version: `01.06.68-ios`
- App build number: `700`

This candidate completes the physical-editor follow-up after 699: a subtitle
split draft owns touchpad movement immediately, chapter presentation inherits
the selected interface language, the double-tap shuttle has a 30% longer
selectable range and an on-surface speed guide, and diamond handles share the
subtitle boundary-handle zoom gate.

## Editor interaction fixes

- Opening a subtitle split draft immediately places the touchpad in precise
  playhead/divider movement mode, so a short drag cannot be consumed by the
  ordinary pan-versus-hold arbitration.
- Chapter overlays receive the same `AppUILocalization` environment as the
  editor, including the localized Language row under the Korean setting.
- The selectable `x1...x6` shuttle ladder is exactly 30% longer while the
  marker/memo double-tap tolerance remains unchanged. The touchpad draws every
  half-step and repaints only when the discrete speed or direction changes.
- Start/end diamonds disappear with the pair of subtitle boundary handles at
  the minimum zoom threshold. A selected micro segment keeps its exterior
  boundary handles and diamonds, and neighbour-specific single-arrow hiding
  does not remove the shared-boundary diamond.

## Preserved 699 behavior

- Subtitle boundary release publishes the post-cache geometry synchronously;
  edit mode uses the normal-mode arrows, drag route and press feedback.
- One-finger touchpad double-tap opens Marker/Memo, the transport `I` stroke
  remains 30% longer, video-surface tap toggles playback, video-surface drag
  owns its gesture without scrolling the subtitle editor, and the three-line
  footer log remains vertically centered.

## Required gates

- Pass version, localization and documentation validation.
- Execute the 700 release checkpoint and the focused split, shuttle,
  localization, boundary-handle, video-surface and footer suites with nonzero
  execution.
- Pass a serialized signed iOS Release build and strict code-sign verification.
- Commit and push the complete candidate before connected-iPad installation.
- Install, launch and read back `01.06.68 (700)` on the connected iPad.
- Treat install/readback separately from representative-project physical
  observation of immediate boundary release, overwrite proposal, split drag,
  shuttle guide, localized chapter UI and video-surface ownership.

## Evidence status

- Focused simulator regression executes 190 tests in 8 suites with 190 passed,
  0 failed. Evidence:
  `ios/Reports/20260801-700-editor-controls-focused.log`.
- The retained subtitle surface and 240 Hz budget suites execute 25 tests in 2
  suites with 25 passed, 0 failed. The full text-and-diamond live-surface proxy
  delivers 240 samples at p95 0.0185 ms and maximum 0.0302 ms against the
  4.167 ms input budget. Evidence:
  `ios/Reports/20260801-700-240hz-surface-budget.log`.
- Localization generation tests execute 10 tests with 10 passed, and generated
  app resources match the language catalog. Static version validation passes
  for `01.06.68 (700)` and the independent engine contract.
- The 700 release checkpoint executes 1 test in 1 suite with 1 passed, 0
  failed. Evidence: `ios/Reports/20260801-700-release-checkpoint.log`.
- The serialized signed generic iOS Release build succeeds with 0 errors and
  69 existing compiler warnings. Bundle readback is `com.taption.app`,
  `01.06.68 (700)`, and strict code-sign verification passes. Evidence:
  `ios/Reports/20260801-700-signed-release-build.xcresult`.
- Commit/push equality, connected-iPad install/readback and physical behavior
  are separate post-build facts and are not established by the build evidence
  above.
