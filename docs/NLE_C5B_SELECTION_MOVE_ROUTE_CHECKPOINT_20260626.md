# NLE C5b Selection Move Route Checkpoint - 2026-06-26

## NLE_EXECUTION_CHECKPOINT

```text
id: C5b
phase: Interaction Transaction / Document Commit
lane: selection move live update route removal
branch: main
baseline_tag: v01.00.15
baseline_commit: ce0c2c5b
current_start_commit: 78bc62da
device_id: not used for this focused simulator checkpoint
dirty_state_classification:
  - timeline UI selection-move update route removal
  - routing and gesture-manager focused regression proof
rollback_point: 78bc62da
owner_exception: none
```

## Problem

C5a stopped `SubtitleFrameTrackGestureManager.updateSelectionMove` from calling
the ViewModel update callback during drag, but the unused live update route was
still exposed through timeline callbacks and editor actions. That dead route was
dangerous because reconnecting it later would reintroduce document mutation on a
high-frequency drag path.

## Change

- Removed `onUpdateSubtitleSelectionMove` from:
  - `SubtitleFrameTrackGestureCallbacks`
  - `TimelineInteractionCallbacks`
  - `EditorCanvasActions`
  - `TimelineSubtitleEditActionRouting`
  - release timeline context wiring
- Kept `ContentViewModel.updateSubtitleSelectionMove` as a legacy direct helper
  for existing direct unit tests. It is no longer part of the live timeline UI
  callback route.

## Validation

Focused gesture-manager tests:

```text
PASS /Users/u_mo_c/Documents/taption/ios/Reports/Logs/nle-c5b-selection-route-gesture-manager.log
```

Focused editor-actions routing tests:

```text
PASS /Users/u_mo_c/Documents/taption/ios/Reports/Logs/nle-c5b-selection-route-editor-actions.log
```

Generic iOS build:

```text
PASS /Users/u_mo_c/Documents/taption/ios/Reports/Logs/nle-c5b-generic-ios-build.log
```

Note: the first C5b test attempt ran two Xcode tests concurrently and hit the
shared DerivedData build database lock. The same tests passed when rerun
sequentially.

## Non-Goals

This checkpoint does not claim:

- every legacy ViewModel preview-update helper is pure;
- boundary resize or single-segment move direct helper tests have been converted
  to preview-only semantics;
- physical iPad drag/CPU behavior is proven.

## Next Checkpoint

Continue C5 by introducing an explicit ViewModel-side drag transaction seam or
retiring the remaining direct preview-update helpers from any live route.
