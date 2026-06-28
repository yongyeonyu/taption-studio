# NLE C5a Selection Move Transaction Checkpoint - 2026-06-26

## NLE_EXECUTION_CHECKPOINT

```text
id: C5a
phase: Interaction Transaction / Document Commit
lane: selection move preview callback isolation
branch: main
baseline_tag: v01.00.15
baseline_commit: ce0c2c5b
current_start_commit: a8454ac3
device_id: not used for this focused simulator checkpoint
dirty_state_classification:
  - selection move high-frequency preview callback isolation
  - gesture-manager focused regression proof
rollback_point: a8454ac3
owner_exception: none
```

## Problem

C5 requires drag interactions to update preview transactions during touch while
document mutation, undo, autosave, index rebuild, and cache rebuild happen only
at semantic commit points.

Boundary resize, diamond drag, overwrite popup, and single-segment move already
route visible preview through `SubtitleFrameTrackGestureManager` preview state.
The remaining live risk in this slice was selection move: its high-frequency
`updateSelectionMove` path still called the ViewModel update callback during
drag, which could mutate document rows and invalidate timeline caches before
release.

## Change

- `SubtitleFrameTrackGestureManager.updateSelectionMove` no longer calls
  `onUpdateSubtitleSelectionMove` during drag.
- Selection move preview still updates:
  - `boundaryDragPreviewFrameRanges`
  - `segmentMoveInsertionCursorFrame`
  - `segmentMoveInsertionCursorRange`
  - snap feedback and preview diagnostics
- `finishSelectionMove` remains the semantic commit point and still calls
  `onFinishSubtitleSelectionMove` once.

## Validation

Focused gesture-manager test:

```text
PASS /Users/u_mo_c/Documents/taption/ios/Reports/Logs/nle-c5a-selection-preview-gesture-manager.log
```

Generic iOS build:

```text
PASS /Users/u_mo_c/Documents/taption/ios/Reports/Logs/nle-c5a-generic-ios-build.log
```

Command shape:

```bash
cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption \
  -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' \
  -parallel-testing-enabled NO \
  -only-testing:TaptionTests/SubtitleFrameTrackGestureManagerTests \
  -quiet
```

## Non-Goals

This checkpoint does not claim:

- every legacy `ContentViewModel.updateSubtitle*` helper has been converted to
  a pure transaction adapter;
- boundary resize and single-segment move ViewModel helper tests have been
  rewritten to preview-only semantics;
- real iPad CPU, blur, or stutter behavior has improved;
- C5 is complete across every edit gesture.

## Next Checkpoint

Continue C5 by moving legacy ViewModel preview-update helpers behind explicit
transaction state or retiring them from live routing, then run focused
ContentViewModel boundary/segment/selection tests and simulator drag smoke.
