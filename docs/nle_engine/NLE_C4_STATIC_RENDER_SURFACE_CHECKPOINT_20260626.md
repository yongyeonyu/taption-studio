# NLE C4 Static Render Surface Checkpoint - 2026-06-26

## NLE_EXECUTION_CHECKPOINT

```text
id: C4
phase: Render Surface / Static-Dynamic Split
lane: subtitle static fill surface signature
branch: main
baseline_tag: v01.00.15
baseline_commit: ce0c2c5b
current_start_commit: ac58e083
device_id: not used for this focused simulator checkpoint
dirty_state_classification:
  - subtitle fill Canvas equatable static signature
  - static rebuild reason policy
  - focused tests for playback-tick cache hit vs semantic rebuild
rollback_point: ac58e083
owner_exception: none
```

## Problem

The NLE protocol requires static timeline content to stop rebuilding on every
playback tick. Current SwiftUI playback ticks still enter
`TimelineViewportCanvas.body`, recompute `SubtitleFrameTrackView` content, and
can rebuild the subtitle fill `Canvas` even when only the dynamic playhead time
changed.

The first safe C4 slice is not a visual rewrite. It must keep the 01.00.15
subtitle UI/UX contract while proving that static subtitle fill inputs can be
keyed independently from playhead-only ticks.

## Change

- Added `SegmentTimelineStaticRenderSignature`.
  - Includes visible render block id/rect/gap kind, active/selected/editing IDs,
    merge-preview IDs, and white-mode palette state.
  - Excludes playhead frame/time/content X, boundary dashed stroke state,
    overlap stroke state, and long-press selection state because those do not
    change the subtitle fill Canvas.
- Added `SegmentTimelineStaticRenderCachePolicy`.
  - `nil` means cache hit.
  - Semantic rebuild reasons are `first_render`, `geometry`, `selection`,
    `merge_preview`, and `palette`.
- Made `SubtitleSegmentTrackCanvasLayer` `Equatable` by static signature and
  mounted it with `.equatable()`.
- Kept `SegmentTimelineBlockView`, text focus, gestures, arrows, diamonds,
  dashed borders, and snap guides outside this cache slice.
- Marked `FrameClockSegmentIndex` as `nonisolated` to keep the earlier C3B
  pure value index off the main actor.

## Validation

Focused static render surface and chrome tests:

```text
PASS /Users/u_mo_c/Documents/taption/ios/Reports/Logs/nle-c4-static-render-surface-focused.log
```

Focused C4 render/playback guard:

```text
PASS /Users/u_mo_c/Documents/taption/ios/Reports/Logs/nle-c4-static-render-surface.log
```

Generic iOS build:

```text
PASS /Users/u_mo_c/Documents/taption/ios/Reports/Logs/nle-c4-generic-ios-build.log
```

Command shape:

```bash
cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption \
  -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' \
  -parallel-testing-enabled NO \
  -only-testing:TaptionTests/TimelineRenderSurfaceStaticCacheTests \
  -only-testing:TaptionTests/SegmentTimelineChromeStyleResolverTests \
  -only-testing:TaptionTests/PlaybackPerformanceMonitorTests \
  -only-testing:TaptionTests/PlaybackRefreshClockTests \
  -only-testing:TaptionTests/TimelineViewportLayoutTests \
  -quiet
```

## Non-Goals

This checkpoint does not claim:

- complete static/dynamic timeline separation;
- pixel-level blur fix on real iPad;
- playhead tail direct-layer ownership;
- border/chrome cache ownership;
- keyboard/focus lifecycle fixes;
- AV1 codec route support;
- final CPU p95 improvement.

## Next Checkpoint

Continue C4 by moving dynamic playhead-tail rendering out of each
`SegmentTimelineBlockView` and into a single overlay owner, then add static
rebuild metrics/log fields for device proof. The visual claim still requires
real iPad screenshot/log proof under the current commit.
