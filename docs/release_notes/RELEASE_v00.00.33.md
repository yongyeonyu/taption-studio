# Taption 00.00.33 (34)

- Release app version: `00.00.33`
- Document version: `00.00.33-ios`
- App build number: `34`
- Engine contract: `01.03.00`

This candidate completes the directional waveform refill shipped in build
33: the retained content layer's placement and clip now follow the same
direction-biased window the waveform rasterizes with, so the full
ahead-of-scroll runway reaches the screen instead of being clipped away.
Source FPS, frame boundaries, subtitle timing, project data and export
output remain unchanged.

## Changed

- The retained content layer geometry reads the shared directional refill
  window instead of the symmetric pad, at the single point that both
  places and clips the layer — placement, clip and direction can never
  disagree, and the biased runway is no longer rasterized-then-clipped.
  When idle or direction-unknown the geometry is byte-identical to the
  previous symmetric page, and a structural containment proof plus a
  3,948-combination test guarantee the visible viewport stays inside the
  window in every direction and capacity, including an instant reversal.

## Evidence status

- Static version, diff and Swift parse validation: required for this
  candidate.
- App battery 238/238 including seven new geometry cases, package swift
  test 32/32: required for this candidate.
- Serialized signed archive and TestFlight upload with delivery state:
  required for this candidate.
- Physical observation remains unproved: waveform runway ahead of a fast
  scroll on device, plus every deferred build-31/32/33 item still
  awaiting the owner's pass.
