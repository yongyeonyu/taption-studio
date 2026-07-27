# Taption 01.06.10 (642)

- Release app version: `01.06.10`
- Document version: `01.06.10-ios`
- App build number: `642`

## Fixed live subtitle geometry during two-finger zoom

- Subtitle segments are no longer enlarged as one rasterized page. Every pinch
  input frame reprojects each visible segment as a retained GPU vector layer by
  changing only its position and bounds width.
- Subtitle text and boundary arrows are fixed-size child layers with identity
  transforms. Zoom changes the time-domain length of a subtitle block without
  stretching glyphs, strokes or arrow artwork.
- Ruler, waveform, clip and subtitle surfaces are re-centered from the exact
  same integer project frame in the pinch callback. Playback remains active
  while the shared frame advances.
- Clip cut-boundary delete controls remain retained inverse-scaled overlays, so
  their visual and touch sizes stay fixed without animation ghosts.
- `timeline_pinch_gpu_transform_budget` now records the live vector-node,
  fixed-text and fixed-arrow counts before the pinch geometry is reset.

## Validation

- Focused vector-geometry, retained-render and zoom tests passed `77/77`.
- Generic iOS build, connected-iPad install/readback and direct paused/playing
  physical pinch evidence are reported separately.
