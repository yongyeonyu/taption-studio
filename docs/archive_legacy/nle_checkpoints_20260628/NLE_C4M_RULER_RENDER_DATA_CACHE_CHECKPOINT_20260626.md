# NLE C4m Ruler Render Data Cache Checkpoint

- date: `2026-06-26`
- branch: `main`
- lane: `C4. Render Surface / Static-Dynamic Split`
- base commit: `ae945d48`
- goal: move timeline ruler tick/label render-data calculation behind an
  explicit render signature cache.

## Change

- Added `TimelineRulerRenderDataCache`.
- `TimelineRulerView` now consumes cached `TimelineRulerRenderData` instead of
  recomputing visible frame range, tick positions, second marks, and resolved
  labels directly in the view body.
- The cache signature includes visible frame range, total frames, FPS, viewport
  width, content width, content offset, and display scale.

## Why

Playback-follow still re-enters the waveform/ruler subtree when the local render
clock publishes a visible movement. Ruler tick and label data are stable for a
given render signature, so this checkpoint makes that owner explicit and avoids
duplicate recompute on same-signature re-entry. It also prepares the ruler for a
later retained/tiled timeline surface without changing the visible ruler policy.

## Validation

- focused ruler render-data/cache tests passed:
  `ios/Reports/Logs/nle-c4m-ruler-render-data-cache-tests.log`
- generic iOS build passed:
  `ios/Reports/Logs/nle-c4m-generic-ios-build.log`

## Remaining Proof

- Ruler data still legitimately rebuilds when playback-follow moves to a new
  physical-pixel/content-offset signature.
- Fresh physical iPad CPU and visual proof is still required.
