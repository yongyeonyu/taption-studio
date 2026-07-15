# RELEASE v01.02.61

Release app version: `01.02.61`
Document version: `01.02.61-ios`
App build number: `293`

## Changes

- Treats the displayed `0...50%` zoom range as a lightweight overview that
  keeps ruler, waveform, playhead and navigation behavior while suppressing
  subtitle and NLE clip blocks, text, handles and highlights.
- Skips subtitle block-collection, retained spine-segment and clip-block cache
  construction in that range, removing work that cannot produce an editable
  or legible block.
- Uses one shared logarithmic zoom-percent conversion for the visible zoom
  label, render policy and device-performance diagnostics.
- Adds a launch-frozen A/B escape hatch and an `LZ1` 120Hz device probe for the
  low-zoom viewport-drag path.

## Validation

- Version validation, `git diff --check`, beta-device flag tests `12/12`,
  generic iOS app+test build and generic Release PASS.
- Connected-iPad focused policy/cache tests `107/107 PASS`; install, launch and
  metadata readback PASS at `01.02.61 (293)` Debug.
- The v290 A/B-off baseline captured the existing 50% Tier-B stall, but
  CoreDevice did not return the candidate runtime JSON/PNG. Candidate timing,
  Mac-side visual review and owner finger-drag feel are not claimed.
- No TestFlight upload is claimed.
