# Taption 01.04.04 (436)

- Release app version: `01.04.04`
- Document version: `01.04.04-ios`
- App build number: `436`

## Clip trim regression fix

- Unified clip-arrow tap/drag ownership so a stationary touch arms the handle
  and a moving touch enters the same trim stream.
- Corrected scrub-overlay exclusion coordinates and prevented an adjacent
  unselected clip arrow from stealing the selected seam's touch.
- Added bounded diagnostics for handle arm and the first real drag sample.
- Added a physical-device XCUI regression gate covering clip selection, arrow
  activation, and trailing-edge shortening. It currently reproduces the
  remaining synthetic-drag failure and must pass before this release is closed.

## Validation

- Connected-iPad build/install/readback and arrow activation passed. Focused
  clip/subtitle synchronization tests passed. XCUI synthesized drag and
  owner-visible real-finger trimming remain open behavior gates.
