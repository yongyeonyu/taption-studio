# NLE C5e Boundary ViewModel Checkpoint - 2026-06-26

## NLE_EXECUTION_CHECKPOINT

```text
id: C5e
phase: Interaction Transaction / Document Commit
lane: boundary resize ViewModel update helper removal
branch: main
baseline_tag: v01.00.15
baseline_commit: ce0c2c5b
current_start_commit: 18cb97cb
device_id: not used for this focused simulator checkpoint
dirty_state_classification:
  - boundary document update helper removal
  - focused transaction and gesture preview proof
rollback_point: 18cb97cb
owner_exception: none
support_agent:
  - 019f015b-2c37-7751-af96-52e2aab93d26 / Poincare / read-only owner-path inspection
```

## Problem

After C5d, selection move and segment move no longer exposed direct ViewModel
helpers that mutate `subtitles` during touch preview. Boundary resize still had
the legacy `ContentViewModel.updateSubtitleBoundaryDrag` helper. Current
production routes already preview through `SubtitleFrameTrackGestureManager`,
then commit through `finishSubtitleBoundaryDrag`, but tests still preserved the
old preview-as-document contract.

That old seam was risky for the NLE transition because it allowed high-frequency
drag updates to mutate the document array, rebuild undo/autosave-facing state,
and re-enter SwiftUI document publishing during touch.

## Change

- Removed `ContentViewModel.updateSubtitleBoundaryDrag`.
- Converted ContentViewModel boundary tests so begin keeps document rows stable
  and finish performs the commit.
- Extended `ContentViewModelDragTransactionTests` with a boundary proof that
  document rows stay stable until release and undo is registered once.
- Kept production UI/gesture routing unchanged. Preview remains owned by
  `SubtitleFrameTrackGestureManager` state; document mutation remains owned by
  `finishSubtitleBoundaryDrag`.

## Validation

Static reference check:

```text
PASS rg -n "updateSubtitleBoundaryDrag\(" ios/Taption ios/TaptionTests
```

The command exits with no matches after this checkpoint.

Focused transaction test:

```text
PASS /Users/u_mo_c/Documents/taption/ios/Reports/Logs/nle-c5e-boundary-transaction.log
```

Focused gesture preview owner test:

```text
PASS /Users/u_mo_c/Documents/taption/ios/Reports/Logs/nle-c5e-gesture-manager.log
```

Generic iOS build:

```text
PASS /Users/u_mo_c/Documents/taption/ios/Reports/Logs/nle-c5e-generic-ios-build.log
```

## Known Non-Proof

`ContentViewModelTests` as a broad suite still fails on pre-existing unrelated
playback/recent-project tests in
`/Users/u_mo_c/Documents/taption/ios/Reports/Logs/nle-c5e-content-view-model-tests.log`.
Those failures are not accepted as C5e proof and were not introduced as a
successful validation claim.

## Non-Goals

This checkpoint does not claim:

- complete C5 interaction conversion across every future multi-track operation;
- real iPad drag smoothness, CPU, or keyboard/focus behavior proof;
- any visible UI/UX change from the `v01.00.15` contract.

## Next Checkpoint

Continue toward the full NLE transaction surface by auditing remaining direct
preview mutation seams and then move to C6 text focus split or C7 static/dynamic
surface owner consolidation, depending on the next highest-risk proof gap.
