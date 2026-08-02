# Taption 00.00.11 (12)

- Release app version: `00.00.11`
- Document version: `00.00.11-ios`
- App build number: `12`

This candidate preserves source FPS, frame boundaries, subtitle timing,
project data, and export output while extending the local engine boundary and
repairing subtitle-editor presentation paths.

## Fixed

- `TaptionCoreEngine` now owns the UI-free playback refresh-rate cadence
  policy; the app retains only the platform display reader and CoreMedia
  adapter.
- Moving subtitle segments now suppress their canonical source chrome as well
  as text and fill, restore it on cancellation, and keep preview replacements
  on the retained moving surface.
- Marker and warning popups size to their text within their bounded readable
  width, deprecated asterisk field labels are removed, edit entry seeds the
  current frame before the first retained draw, software keyboard appearance
  follows the editor palette, and waveform opacity stays stable across the
  drag renderer handoff.

## Evidence status

- Release-version contract validation: pending candidate run.
- Automated tests: skipped by owner request.
- Serialized connected-device build: pending candidate run.
- Connected-iPad install and bundle readback: pending.
- Physical-device subtitle interaction observation: unproved; installation and
  readback alone do not establish motion or keyboard behavior.
