# NLE C4f Playback Viewport Binding Churn Checkpoint

- date: `2026-06-26`
- branch: `main`
- lane: `C4. Render Surface / Static-Dynamic Split`
- goal: stop playback tick events from writing the parent timeline viewport
  binding on every tick while preserving stop-time viewport continuity.

## Change

- `TimelineViewportCanvas` no longer calls `syncPlaybackCenterIfNeeded` from the
  high-frequency `playTimePublisher` receive path.
- During playback, centered viewport offset remains derived from the current
  playhead render frame inside `TimelineViewportLayout`.
- When `followsPlaybackCentered` transitions to false, the canvas persists the
  current playhead-centered viewport offset once so the timeline does not jump
  back to an old parent `timelineViewportState`.

## Why

The NLE render surface path should keep playback motion local to the timeline
surface. Updating the parent `timelineViewportState` binding on every playback
tick wakes the broader editor tree and fights the static/dynamic surface split.
The parent state only needs to be persisted at transition points where the user
leaves playback-follow mode.

## Validation

- `git diff --check` passed.
- focused viewport/playhead tests passed:
  `ios/Reports/Logs/nle-c4f-viewport-binding-churn-tests.log`
- generic iOS build passed:
  `ios/Reports/Logs/nle-c4f-generic-ios-build.log`
- focused simulator UI smoke passed:
  `ios/Reports/Logs/nle-c4f-timeline-playback-text-focus-ui.log`

