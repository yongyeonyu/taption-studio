# Taption 01.06.12 (644)

- Release app version: `01.06.12`
- Document version: `01.06.12-ios`
- App build number: `644`

## Removed the remaining cold pinch full-document scan

- Build 643 physical-iPad input proved full-surface frame/scale synchronization
  on every measured pinch. Eleven of twelve gestures also stayed fully inside
  the 240Hz work budget; the first long gesture had two callbacks reach
  `5.86 ms`.
- That cold path still tested all 648 subtitle rows on every input sample even
  when only 9 vector nodes were visible. Subtitle geometry is now ordered once
  per document change and each pinch callback binary-searches the viewport
  frame range, then updates only its visible retained CALayers.
- This optimization does not coalesce, skip or defer input. Ruler, waveform,
  clips, subtitle block/text/arrows, selection chrome, mini-map and playback
  still receive the same project frame synchronously in the shared callback.

## Validation

- Focused retained-render, zoom, vector subtitle, visible-range and global
  viewport tests passed `81/81`.
- Generic iOS build, connected-iPad install/readback and observed physical
  behavior are reported as separate evidence.
