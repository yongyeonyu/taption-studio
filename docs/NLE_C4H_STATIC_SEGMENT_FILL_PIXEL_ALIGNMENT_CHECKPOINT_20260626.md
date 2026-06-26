# NLE C4h Static Segment Fill Pixel Alignment Checkpoint

- date: `2026-06-26`
- branch: `main`
- lane: `C4. Render Surface / Static-Dynamic Split`
- goal: remove subtitle segment fill blur risk from asynchronous Canvas drawing
  and fractional fill edges.

## Change

- `SubtitleSegmentTrackCanvasLayer` now draws the static subtitle fill Canvas
  synchronously.
- Static segment fill uses `SegmentTimelineStaticFillRectPolicy.pixelAlignedRect`
  before creating the fill path.
- The fill rect policy aligns min/max edges to the current display scale and is
  covered at both 3x and fractional 2.2x scale.

## Why

C4g removed asynchronous drawing from the playhead tail, but the subtitle
segment body fill still used async Canvas with raw fractional `block.rect`
edges. That can soften the segment background and top/bottom fill boundaries.
The NLE render-surface contract is explicit pixel-aligned filled primitives, so
static segment fill should not rely on delayed async Canvas rendering or
fractional fill edges.

## Validation

- `git diff --check` passed.
- focused static fill/static surface/playhead tests passed:
  `ios/Reports/Logs/nle-c4h-static-fill-pixel-alignment-tests.log`
- generic iOS build passed:
  `ios/Reports/Logs/nle-c4h-generic-ios-build.log`

## Agent Review

- Turing read-only explorer confirmed the minimal patch shape: use both
  synchronous Canvas and pixel-aligned fill rects.
- Turing recommended not changing the dynamic selected-fill overlay in this
  checkpoint; that remains a separate follow-up only if visual proof still shows
  selected-fill softness.

