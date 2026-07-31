# Taption 01.06.61 (693)

- Release app version: `01.06.61`
- Document version: `01.06.61-ios`
- App build number: `693`

This candidate makes the newly requested touch-widget and subtitle-timing
interactions visible on the responsible input frame while preserving exact
source frames, subtitle timing, project data, undo and save contracts.

## Touch widget and transport

- A stationary long press on the touch widget invokes the same marker-memo
  flow as a long press on the main playhead without changing short taps or
  drags.
- A two-finger double tap invokes the existing inward-boundary `I` action, and
  the transport renders that action as the custom `→ I ←` vector icon.
- Double-tap shuttle mode advances in 0.5x steps through 6.0x and shows the
  active multiplier beside the red playhead knob.

## Immediate subtitle presentation

- Subtitle boundary drags publish the terminal input sample synchronously and
  retain that exact preview until the committed subtitle revision is visible.
- Split and delete mutations publish their committed rows before the input
  command returns instead of waiting for a later drag or tap.
- Subtitle-editor centering is aligned to the physical display-pixel grid so
  active-segment changes do not move the surface by one visible pixel.
- Visible gesture state updates on every input frame; document, undo and save
  commits remain coalesced at interaction completion.

## Localization

- Chapter-menu titles, descriptions and icon labels follow the language chosen
  in Settings through the repository `Language/` catalog.
- Localized Help in all supported languages documents the two-finger
  double-tap action.

## Required gates

- Pass version, localization and documentation validation.
- Execute the focused touch-widget, shuttle, transport, subtitle editor,
  chapter and Help suites with nonzero execution.
- Execute the immediate split/delete publication tests with nonzero execution.
- Pass the release checkpoint test and a serialized signed iOS Release build.
- Commit and push the complete candidate before connected-iPad installation.
- Install, launch and read back `01.06.61 (693)` on the connected iPad.
- Keep install/readback separate from direct physical touch observation.

## Evidence status

- Version, localization and documentation validation pass for `01.06.61
  (693)`.
- The focused simulator regression executes 332 tests with 332 passed, 0
  failed and 0 skipped. Evidence:
  `ios/Reports/2026-08-01-live-input-batch-focused-rerun.xcresult`.
- The synchronous split/delete publication tests execute 2 tests with 2
  passed, 0 failed and 0 skipped. Evidence:
  `ios/Reports/2026-08-01-immediate-split-delete.xcresult`.
- The release checkpoint executes 1 test with 1 passed, 0 failed and 0 skipped.
  Evidence: `ios/Reports/20260801-693-release-checkpoint.xcresult`.
- Signed Release build, connected-device install and installed-app readback
  remain separate candidate gates from direct owner-observed behavior.
