# Taption 01.06.57 (689)

- Release app version: `01.06.57`
- Document version: `01.06.57-ios`
- App build number: `689`

This candidate completes the Taption Studio Soft visual-system migration while
preserving exact timeline geometry and editor interaction behavior.

## Shared visual system

- Non-timeline chrome uses the shared 18/14/14/11/12-point hierarchy. General
  copy uses the system face, while timecodes, frames and numeric readouts retain
  monospaced styling.
- Settings, VAD, video-information and auxiliary popups share the same control,
  card and popup radii, hairlines and shadows.
- True modal work uses the semantic 26% scrim. Subtitle split and other
  surrounding-control workflows remain undimmed.

## Home and subtitle presentation

- The Home project-browser empty state uses an icon, title and short guidance
  without adding a nested perimeter panel.
- A normal selected subtitle-editor row uses a soft accent fill and a
  three-point leading accent bar. Gap, overlap, warning, focus and keyboard
  states retain their established behavior.
- Timeline clips, subtitle segments, trim boundaries and precision grids keep
  their hard-edged geometry.

## Required gates

- Pass version and documentation validation.
- Pass the release checkpoint and Taption Studio Soft focused source/layout
  suites with nonzero execution proved from the xcresult.
- Run the existing Home, theme, popup, subtitle-row and subtitle-style
  regression suites and classify any failure against `origin/main`.
- Pass a serialized generic iOS Release build and read back `01.06.57 (689)`
  from the built app bundle.
- Commit and push the complete `01.06.57 (689)` candidate before installation.
- Install, launch and read back `01.06.57 (689)` on the connected iPad.
- Keep install/readback separate from direct physical visual or touch
  observation.

## Evidence status

- Version, release-note, checkpoint-literal and documentation validation pass.
- The release checkpoint and focused Taption Studio Soft suites pass `44/44`;
  execution is recorded in
  `ios/Reports/taption-studio-soft-689-focused.xcresult`.
- The existing Home, theme, popup, subtitle-row and subtitle-style suites pass
  `120/121`. The remaining source-string assertion sees `ZStack` in the
  explanatory comment that prohibits that layout; the inspected source blob is
  identical to `origin/main`, so this is a pre-existing baseline test defect
  rather than a candidate regression.
- The serialized generic iOS Release build passes and its app bundle reads back
  `01.06.57 (689)`.
- Commit, push, connected-iPad install, launch and installed-app readback remain
  post-commit gates.
