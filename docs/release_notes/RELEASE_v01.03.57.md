# Taption 01.03.57 (389)

Release app version: `01.03.57`

Document version: `01.03.57-ios`

App build number: `389`

## Waveform first paint

- Decode the current absolute-frame window before the full composition scan so
  the waveform around the playhead appears immediately on cold NLE project
  loads.
- Keep the full sequential extraction and versioned cache as the canonical
  background result; priority decoding never stretches or substitutes source
  timing.
- Record the requested priority frame range in device automation logs.

## NLE clip geometry

- Resolve clip start, end, width and center from canonical timeline frames and
  content width only.
- Viewport pan offset cannot change the final clip's visual duration.

## Validation scope

- Focused priority-window waveform extraction.
- Final-clip geometry invariance across viewport drag offsets.
- Existing waveform absolute-frame, cache and frame-quantization suites.
