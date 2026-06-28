# NLE C3c Frame Geometry Checkpoint - 2026-06-26

## NLE_EXECUTION_CHECKPOINT

```text
id: C3c
phase: Playback Clock / Timeline Hot Path
lane: frame-to-X coordinate helper
branch: main
baseline_tag: v01.00.15
baseline_commit: ce0c2c5b
current_start_commit: 92dfc6a0
device_id: not used for this focused simulator checkpoint
dirty_state_classification:
  - narrow coordinate helper in timeline viewport layout
  - visible block layout uses cached geometry per render pass
rollback_point: 92dfc6a0
owner_exception: none
```

## Problem

The NLE protocol calls for frame-to-X or equivalent O(1) coordinate lookup on
the playback/timeline hot path. Before this checkpoint, repeated visible block
layout code called `TimelineViewportLayout.xPosition(frame:totalFrames:)` for
each segment edge, recomputing total-frame guards and scale math for every
start/end coordinate.

## Change

- Added `TimelineViewportFrameGeometry`.
  - Captures `contentWidth`, `contentOffsetX`, `totalFrames`,
    `frameToContentScale`, and `contentToFrameScale`.
  - Provides `xPosition`, `viewportX`, and `frame(atViewportX:)` conversions.
- Kept existing `TimelineViewportLayout` APIs intact and routed them through the
  helper.
- Updated `SubtitleFrameTrackView` visible block layout to create one geometry
  per render pass and reuse it for segment start/end X coordinates.

## Validation

Focused geometry test:

```text
PASS /Users/u_mo_c/Documents/taption/ios/Reports/Logs/nle-c3c-frame-geometry.log
```

Focused render/layout guard:

```text
PASS /Users/u_mo_c/Documents/taption/ios/Reports/Logs/nle-c3c-render-layout-focused.log
```

Command shape:

```bash
cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption \
  -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' \
  -parallel-testing-enabled NO \
  -only-testing:TaptionTests/TimelineViewportLayoutTests \
  -only-testing:TaptionTests/PlayheadVisualStateTests \
  -only-testing:TaptionTests/SubtitleBoundaryHandleVisualPolicyTests \
  -only-testing:TaptionTests/SubtitleTrackSnapGuideFramePolicyTests \
  -only-testing:TaptionTests/SegmentTimelineChromeStyleResolverTests \
  -quiet
```

## Non-Goals

This checkpoint does not change:

- viewport follow/centering behavior;
- visual chrome drawing ownership;
- boundary/diamond/arrow gestures;
- keyboard/focus behavior;
- codec/export behavior.

## Next Checkpoint

Proceed to C4 render surface/static-dynamic split. The first C4 code slice
should focus on proof/metrics for static cache rebuilds and pixel-aligned
subtitle chrome ownership before changing visual appearance.
