# Taption 01.06.58 (690)

- Release app version: `01.06.58`
- Document version: `01.06.58-ios`
- App build number: `690`

This candidate completes the queued touch-widget, subtitle-row and appearance
refinements without changing timeline timing, frame or export contracts.

## Touch and transport

- Subtitle-split mode exclusively routes horizontal trackpad drag to its
  preview divider. A single trackpad tap cancels and a double tap applies the
  split; normal-mode routing remains unchanged.
- The trackpad gesture surface extends through the empty lower-right area while
  leaving zoom and special controls as independent hit regions.
- The eraser uses one composite film/subtitle glyph. A tap runs the active mode
  and a long press switches modes without opening a popup.

## Subtitle and appearance

- Marker, warning and close actions use compact equal spacing. Marker previews
  append active diagnostics as one-line icon/message rows and open the marker
  memo with the keyboard initially hidden.
- Accent themes are grouped as five dark, five white and five split themes.
  Split themes keep only the touch widget dark.
- Settings and Subtitle use one compact equal-width segmented tab style.
  Subtitle Learning now uses the same semantic popup shell as Settings.

## Required gates

- Pass version, localization and documentation validation.
- Pass the six focused theme, split-routing, subtitle-row, eraser and Subtitle
  Learning suites with nonzero execution.
- Pass a serialized generic iOS Release build and read back `01.06.58 (690)`
  from the built app bundle.
- Commit and push the complete candidate before connected-iPad installation.
- Install, launch and read back `01.06.58 (690)` on the connected iPad.
- Keep install/readback separate from direct physical visual or touch
  observation.

## Evidence status

- Focused simulator verification passes after updating one source-contract
  assertion to the current semantic scrim token: the six suites execute 142
  tests, and the isolated split-routing retest executes 67 tests.
- The release checkpoint executes and passes `1/1`. Version, localization and
  documentation validators pass.
- The serialized generic iOS Release build passes and its app bundle reads back
  `01.06.58 (690)`.
- Committed-SHA, connected-iPad install and installed-app readback gates remain
  to be run.
- Direct physical visual and touch behavior remains owner-observed evidence.
