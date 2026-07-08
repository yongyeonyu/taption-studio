# NLE C90 Snap Candidate Cache Checkpoint

Date: 2026-06-28

## Scope

- Owner files:
  - `ios/Taption/UX/Release/SubtitleBoundarySnapping.swift`
  - `ios/Taption/UI/Release/SubtitleBoundarySnapFeedback.swift`
  - `ios/Taption/UI/Release/SubtitleFrameTrackGestureManager+Drag.swift`
  - `ios/TaptionTests/UX/SubtitleBoundarySnappingTests.swift`
- Goal: reduce repeated subtitle-boundary snap candidate construction on the
  drag hot path without changing visible resize/move behavior.

## Change

- Added `SubtitleBoundarySnapCandidateCache`, a pure per-resolution cache for
  sorted/deduplicated snap candidates.
- `SubtitleBoundarySnapFeedback.resolve(...)` now accepts an optional cache and
  reuses it only when the cache `resolvedTotalFrames` matches the current
  resolution. Mismatches fall back to direct candidate construction so timeline
  end snapping does not regress.
- `SubtitleFrameTrackGestureManager` now creates one optional cache per boundary
  drag update/release after the paired-boundary reject guard and only when
  magnetic snapping is enabled.
- The cache is not `@Published` and does not touch playback clock, layout,
  viewport rendering, document commit, or publisher/coalescing owners.

## Verification

- `git diff --check`
- `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -parallel-testing-enabled NO -only-testing:TaptionTests/SubtitleBoundarySnappingTests -only-testing:TaptionTests/SubtitleFrameTrackGestureManagerTests -quiet`
- `cd ios && xcodebuild -project taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' build -quiet`
- Connected iPad basic proof:
  - `ios/Reports/BetaDeviceTest/20260628T-c90-snap-cache-basic/`
  - `test_plan=basic_features`
  - `assertion_count=21`
  - `assertion_failure_count=0`
  - `visual_snapshot_count=4`
- Connected iPad dense NLE snap-on proof:
  - `ios/Reports/BetaDeviceTest/20260628T-c90-snap-cache-nle-snap-on/nle-device-timeline-analysis.txt`
  - dense paired SRT subtitle count `48`
  - boundary crossings `70`
  - magnet state `on`
  - `display_fps_max=120.0`
  - `observer_fps_max=30.0`
  - `display_observer_decoupled=true`
  - `frame_drop_count=0`
  - `playback_cache_rebuild_event_count=0`
  - `swiftui_publish_event_count=0`
  - `cpu_p95_percent=95.0`
  - `failures=[]`
- Connected iPad dense NLE snap-off proof:
  - `ios/Reports/BetaDeviceTest/20260628T-c90-snap-cache-nle-snap-off/nle-device-timeline-analysis.txt`
  - dense paired SRT subtitle count `48`
  - boundary crossings `70`
  - magnet state `off`
  - `display_fps_max=120.0`
  - `observer_fps_max=30.0`
  - `display_observer_decoupled=true`
  - `frame_drop_count=0`
  - `playback_cache_rebuild_event_count=0`
  - `swiftui_publish_event_count=0`
  - `cpu_p95_percent=96.7`
  - `failures=[]`

## Remaining Risk

- This is a focused hot-path reduction, not the full subtitle-boundary playback
  hitch fix.
- Connected-iPad dense NLE snap on/off proof preserves current cadence and
  frame-drop gates, but CPU p95 remains high enough that this should not be
  described as the full performance fix.
- `SubtitleBoundaryAdjustment.adjustedFrameRanges(...)` still computes its own
  adjustment state and is a later NLE slice.
