# NLE C3b Active Subtitle Index Checkpoint - 2026-06-26

## NLE_EXECUTION_CHECKPOINT

```text
id: C3b
phase: Playback Clock / Timeline Hot Path
lane: cached active subtitle lookup
branch: main
baseline_tag: v01.00.15
baseline_commit: ce0c2c5b
current_start_commit: c847fc3e
device_id: not used for this focused unit/build checkpoint
dirty_state_classification:
  - narrow hot-path code change in playback subtitle lookup
  - focused tests in PlaybackSubtitleSyncTests
rollback_point: c847fc3e
owner_exception: none
```

## Problem

The NLE protocol requires active subtitle lookup to avoid per-frame full scans.
Before this checkpoint, playback active subtitle sync called
`PlaybackSubtitleSync.activeSubtitleID(in:currentFrame:fps:)`, which delegated
to `FrameClockSync.activeSegmentID` and recomputed segment frame ranges while
iterating the subtitle array. The playback sync log path then did another
`first(where:)` scan to resolve the active segment.

## Change

- Added `FrameClockSegmentIndex`.
  - Precomputes frame ranges and ID lookup once per timeline cache build.
  - Uses lower-bound binary search plus prefix max-upper pruning for active
    frame lookup.
  - Preserves existing source-order semantics for overlapping subtitle ranges.
- Added index overloads to `PlaybackSubtitleSync`.
- Added cached indexes to `ContentViewModel.TimelineCache`:
  - `displayedSubtitleFrameIndex`
  - `timelineSubtitleFrameIndex`
- Changed `ContentViewModel.activeSubtitleID` and `activeSubtitleText` to use
  the displayed index.
- Changed `syncPlaybackActiveSubtitleIfNeeded` to use
  `timelineSubtitleFrameIndex` and avoid the extra active-segment `first(where:)`
  scan.

## Validation

Focused index test:

```text
PASS /Users/u_mo_c/Documents/taption/ios/Reports/Logs/nle-c3b-playback-subtitle-index.log
```

Focused C3b playback suite:

```text
PASS /Users/u_mo_c/Documents/taption/ios/Reports/Logs/nle-c3b-playback-focused.log
```

Command shape:

```bash
cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption \
  -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' \
  -parallel-testing-enabled NO \
  -only-testing:TaptionTests/LightweightVideoPlayerViewTests \
  -only-testing:TaptionTests/VideoPlaybackUXControllerTests \
  -only-testing:TaptionTests/PlaybackPerformanceMonitorTests \
  -only-testing:TaptionTests/PlaybackRefreshClockTests \
  -only-testing:TaptionTests/PlaybackSubtitleSyncTests \
  -quiet
```

## Non-Goals

This checkpoint does not change:

- visual timeline frame-to-X coordinate math;
- timeline layout or viewport following behavior;
- subtitle segment chrome;
- gesture semantics;
- keyboard/focus owner behavior;
- codec/export behavior.

## Remaining C3/C4 Follow-Up

- Add a small frame geometry or frame-to-X cache for repeated
  `TimelineViewportLayout` coordinate math.
- Add runtime/device metrics for source anchor count, visual tick count,
  `videoState` publish count, and static cache rebuild count.
- Prove on a current iPad log that active subtitle boundary crossing no longer
  drives full editor invalidation or keyboard focus churn.
