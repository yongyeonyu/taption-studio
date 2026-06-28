# NLE C97 Playback Projection Reuse Checkpoint - 2026-06-28

## Scope

- Reduce playback-boundary hot-path work by reusing the active subtitle frame
  projection while playback remains inside the same subtitle segment.
- Keep the optimization inside playback/model owners; no view-layer NLE schema
  expansion and no per-frame log stream.
- Preserve correctness around gaps, subtitle mutation, pending playback selection
  overrides, and active timeline drag sessions.

## Implementation

- `FrameClockSegmentProjection` exposes the active segment id, frame bounds, and
  source segment from `FrameClockSegmentIndex`.
- `PlaybackSubtitleSync.activeSubtitleProjection(...)` keeps active projection
  lookup centralized.
- `ContentViewModel.syncPlaybackActiveSubtitleIfNeeded(currentFrame:)` now takes a
  fast path when the current frame is still inside the cached active subtitle
  projection, no pending playback selection override exists, no timeline drag is
  active, and the selected/last playback ids still match the cached projection.
- `ContentViewModel.logPlaybackSwiftUIPublishBudgetSample()` adds compact
  `active_subtitle_projection_reuse_count` evidence to the existing playback
  publish budget record, then resets the counter.

## Proof

- `git diff --check`
- Focused simulator tests:
  - `PlaybackSubtitleSyncTests/frameIndexReturnsActiveSubtitleProjectionRange`
  - `ContentViewModelTests/playbackActiveSubtitleProjectionReusesWithinSameSegment`
  - `ContentViewModelTests/playbackActiveSubtitleProjectionDoesNotReuseAcrossGapOrOverride`
  - `ContentViewModelTests/playbackActiveSubtitleProjectionInvalidatesAfterSubtitleMutation`
  - `ContentViewModelTests/playbackActiveSubtitleProjectionDoesNotReuseDuringBoundaryDrag`
- Adjacent playback/selection regression set:
  `PlaybackSubtitleSyncTests`, `timelineNavigationSelectionDoesNotRepublishSameFocusedSubtitle`,
  `timelineNavigationSelectionPublishesOnceWhenFocusedSubtitleChanges`, and
  `timelineNavigationSelectionRefreshesLoopRangeForSameFocusedSubtitle`.
- Generic iOS build passed.
- Connected iPad install/launch passed on
  `4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E`.
- Connected iPad dense NLE snap-on proof:
  `ios/Reports/BetaDeviceTest/c97-projection-reuse-snap-on/` passed with
  `failures=[]`, dense paired subtitle count `48`, boundary crossings `70`,
  display `120.0`, source/observer `30.0`, frame drops `0`, playback cache
  rebuilds `0`, SwiftUI publish events `0`, and CPU p95 `95.1`.
  Current-session `active_subtitle_projection_reuse_count` summary:
  `records=10`, `sum=236`, `max=34`.
- Connected iPad dense NLE snap-off proof:
  `ios/Reports/BetaDeviceTest/c97-projection-reuse-snap-off/` passed with
  `failures=[]`, dense paired subtitle count `48`, boundary crossings `70`,
  display `120.0`, source/observer `30.0`, frame drops `0`, playback cache
  rebuilds `0`, SwiftUI publish events `0`, and CPU p95 `95.0`.
  Current-session `active_subtitle_projection_reuse_count` summary:
  `records=10`, `sum=239`, `max=35`.

## Follow-Up

- This checkpoint proves projection reuse and existing cadence/cache/publish gates.
  It does not close the final dense playback CPU p95 budget.
- A future analyzer gate can summarize projection reuse/count budgets directly
  from `swiftui_playback_publish_budget`, but this slice keeps analyzer scope
  unchanged to avoid widening the proof surface.
