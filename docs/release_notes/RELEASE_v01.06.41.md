# Taption 01.06.41 (673)

- Release app version: `01.06.41`
- Document version: `01.06.41-ios`
- App build number: `673`

This candidate gives every app change after the 672 cut a new physical-device
identity.

## Settled subtitle text stays crisp

- The final retained-layer mapping offset is snapped to the device pixel grid
  without disturbing the live pinch scale.
- Subtitle and clip surfaces consume the same mapped translation instead of
  reintroducing a fractional pixel phase after the content window moves.
- Three-times text baking rounds the physical width before returning to points,
  avoiding a one-pixel rescale that softened otherwise sharp text.

## Maintenance without intended behavior change

- Unreferenced editor, speech, utility and presentation declarations were
  removed after static review and isolated compile checks.
- Repeated numeric status updates now share one stable operation key, avoiding
  needless status-timer resets as counts change.
- Repository procedures were consolidated into focused skills; this changes
  development guidance, not the shipping interface.

## Evidence status

- Run the version and documentation validators, then record the generic iOS
  Release build separately from installation.
- Install the exact 673 bump commit on the connected iPad and read back
  `01.06.41 (673)` from the installed bundle.
- On the physical iPad, compare settled subtitle text with the pinch state at
  the mint 67% / 25:14 reference and confirm that blocks, text and selection
  remain aligned.
- Smoke-test project open, timeline playback, subtitle editing, bottom-status
  updates and speaker presentation after the dead-code removal.

## Not proved by a build or install

Compilation, transfer and bundle readback do not prove touch behavior, subtitle
sharpness or regression-free playback. Any unobserved gate remains unproved.
