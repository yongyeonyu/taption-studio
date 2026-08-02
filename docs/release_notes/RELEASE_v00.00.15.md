# Taption 00.00.15 (16)

- Release app version: `00.00.15`
- Document version: `00.00.15-ios`
- App build number: `16`

This candidate completes the queued timeline, subtitle-editor, marker,
keyboard, popup, transport-control and boundary-release responsiveness changes
without changing source FPS, frame boundaries, subtitle timing, project data or
export output.

## Fixed

- Reorder previews suppress the complete canonical source body, text and
  outline, then present a single black/red replacement with white text for
  every affected segment until release or cancel.
- Normal/editing timeline hosts share logical frame geometry during the mode
  handoff; retained subtitle, waveform, marker and playhead surfaces avoid a
  branch-wide implicit animation and keep live input updates local.
- Boundary release reuses the gesture's snapped target, materializes only the
  changed timing rows when the edit is non-structural, and removes its terminal
  preview as soon as the committed retained packet is applied.
- Timeline markers are clip-bottom anchored and follow shared snapping through
  transient drag and release without forcing a full clip surface repaint.
- Pointer-only editing requests the full iPad software keyboard, editor
  keyboard appearance follows the active theme, and subtitle filtering publishes
  one combined result count in its filter control.
- Project, Auto Caption and marker/warning popups use content-aware Canvas
  layouts; detail-search rate is configured in Settings, and the interval
  control renders numeric seconds without the triangle glyph.
- `TaptionCoreEngine` exposes a documented public API contract with an
  independent `01.00.00` engine version and client-facing API checks.

## Evidence status

- Static diff validation and release-version contract: pending for this
  candidate.
- Focused simulator tests: skipped by owner direction; no simulator is used
  for this install.
- Serialized signed generic iOS build: pending for this candidate.
- Connected-iPad install, launch and bundle readback: pending for
  `com.taption.app`, `00.00.15 (16)` on iPad Pro 12.9-inch (6th generation).
- Physical-device interaction observation: unproved until the owner performs
  the requested iPad session; installation/readback alone does not prove
  subtitle, keyboard, popup, marker, waveform or timeline behavior.
