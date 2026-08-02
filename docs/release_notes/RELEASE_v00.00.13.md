# Taption 00.00.13 (14)

- Release app version: `00.00.13`
- Document version: `00.00.13-ios`
- App build number: `14`

This candidate completes the queued timeline, subtitle-editor, marker,
keyboard, popup and transport-control source changes without changing source
FPS, frame boundaries, subtitle timing, project data or export output.

## Fixed

- Reorder previews now hide the canonical source body, text and blue outline,
  then render one black/red replacement with white text for every affected
  segment until release or cancel.
- Normal/editing timeline hosts no longer use a branch-wide implicit animation;
  retained geometry, continuous subtitle LOD, waveform presentation and marker
  projection stay on one shared frame path during drag, playback and zoom.
- Timeline markers are bottom-anchored on clip segments and use the shared
  subtitle/VAD/cut snap policy for transient drag previews and release commits.
- Pointer-only editing requests the full iPad software keyboard, while editor
  keyboard appearance follows the active theme. Speaker filtering and search
  now publish one combined result count in the filter control.
- Auto Caption and marker/warning popups measure wrapped content and constrain
  only the safe viewport axis. Detail-search rate is configured in Settings,
  defaults to x0.5, and the interval control displays numeric seconds without
  the triangle glyph.

## Evidence status

- Localization catalog/resource check: passed.
- Changed Swift frontend parse: passed.
- Focused unit/simulator tests: skipped per owner instruction.
- Serialized generic iOS build: passed for source commit `d703b0180`.
- Connected-iPad install, launch and bundle readback: passed on iPad Pro
  12.9-inch (6th generation), `com.taption.app`, `00.00.13 (14)`.
- Physical-device interaction observation: unproved until the owner performs
  the requested iPad session; installation/readback alone is not behavior proof.
