# Taption 00.00.12 (13)

- Release app version: `00.00.12`
- Document version: `00.00.12-ios`
- App build number: `13`

This candidate preserves source FPS, frame boundaries, subtitle timing,
project data, and export output while completing the queued timeline, keyboard,
popup, theme, chapter, marker, Auto Caption, and transport-scrub work.

## Fixed

- Moving subtitle segments now suppress every affected canonical segment until
  commit or cancel, render replacements with black fill, red chrome and
  all-white text, and never reveal an original blue outline during a live move.
- Timeline markers, clip-centre marker projection, waveform brightness,
  vertical detail-scrub rate guidance, and retained-surface reuse now preserve
  the same frame geometry throughout drag and release.
- Edit entry and exit retain the single mode-transition path, target the
  correct subtitle geometry, force the full software keyboard for pointer-only
  input, and apply the selected editor palette to keyboard appearance.
- Project and chapter navigation now use the Canvas popup treatment, support
  staged chapter edit/delete navigation, keep popup anchoring stable, and size
  Auto Caption and marker/warning content to readable text width.
- Accent themes provide three progressive warm-white options plus a deep-gray
  and warm-white split treatment; touch-widget styling carries through to the
  software keyboard.

## Evidence status

- Release-version contract validation: passed for `00.00.12 (13)`.
- Focused automated tests: 275 selected checks passed in the initial matrix;
  the two corrected owner suites then passed 38/38 on rerun.
- Serialized connected-iPad build: passed for source commit `6a1347967`.
- Connected-iPad install, launch, and bundle readback: passed on iPad Pro
  12.9-inch (6th generation), `com.taption.app`, `00.00.12 (13)`.
- Physical-device subtitle interaction observation: unproved; installation and
  readback alone do not establish motion, keyboard, popup or drag behavior.
