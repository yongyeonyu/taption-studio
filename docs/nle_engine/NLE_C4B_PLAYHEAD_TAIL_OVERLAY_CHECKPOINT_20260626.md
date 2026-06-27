# NLE C4b Playhead Tail Overlay Checkpoint - 2026-06-26

## NLE_EXECUTION_CHECKPOINT

```text
id: C4b
phase: Render Surface / Static-Dynamic Split
lane: dynamic playhead tail overlay owner
branch: main
baseline_tag: v01.00.15
baseline_commit: ce0c2c5b
current_start_commit: 2b214268
device_id: not used for this focused simulator checkpoint
dirty_state_classification:
  - playhead tail removed from per-segment block views
  - single subtitle-track tail overlay owns dynamic tail drawing
  - tail rects pixel-aligned to display scale
rollback_point: 2b214268
owner_exception: none
```

## Problem

Before this checkpoint, each visible `SegmentTimelineBlockView` received
`playheadContentX` and rendered its own tail overlay. During playback, that made
every visible subtitle/gap block a dynamic playhead-dependent view, even though
the tail is a single moving overlay conceptually.

That mixed static text/gesture ownership with dynamic playhead rendering and was
a direct candidate for tail jitter, block invalidation, and boundary crossing
stutter.

## Change

- Added `SubtitleTrackPlayheadTailPrimitive`.
- Added `SubtitleTrackPlayheadTailOverlayPolicy`.
  - Creates a primitive only when the playhead overlaps a segment body.
  - Aligns tail rects to the current display pixel grid.
- Added `SubtitleTrackPlayheadTailOverlay`.
  - Draws all visible subtitle-tail rects from one Canvas overlay.
  - Keeps hit-testing and accessibility disabled.
- Removed playhead-tail props and rendering from `SegmentTimelineBlockView`.
- Mounted the overlay between the static fill Canvas and subtitle text/handle
  views so the visual stacking remains equivalent to the previous path.

## Validation

Focused playhead-tail/render guard:

```text
PASS /Users/u_mo_c/Documents/taption/ios/Reports/Logs/nle-c4b-playhead-tail-overlay.log
```

Generic iOS build:

```text
PASS /Users/u_mo_c/Documents/taption/ios/Reports/Logs/nle-c4b-generic-ios-build.log
```

Command shape:

```bash
cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption \
  -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' \
  -parallel-testing-enabled NO \
  -only-testing:TaptionTests/PlayheadVisualStateTests \
  -only-testing:TaptionTests/TimelineRenderSurfaceStaticCacheTests \
  -only-testing:TaptionTests/SegmentTimelineChromeStyleResolverTests \
  -only-testing:TaptionTests/TimelineViewportLayoutTests \
  -quiet
```

## Non-Goals

This checkpoint does not claim:

- real iPad tail blur/jitter is fixed;
- full border/chrome cache ownership;
- keyboard/focus boundary crossing is fixed;
- final CPU p95 improvement;
- AV1 codec route support.

## Next Checkpoint

Continue C4 by adding render rebuild diagnostics/log fields and then prepare a
real-device proof lane. Visual sharpness and 120Hz feel still require current
commit iPad logs/screenshots.
