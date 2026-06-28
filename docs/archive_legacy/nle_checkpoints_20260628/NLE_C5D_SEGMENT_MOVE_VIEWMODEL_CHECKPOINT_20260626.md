# NLE C5d Segment Move ViewModel Checkpoint - 2026-06-26

## NLE_EXECUTION_CHECKPOINT

```text
id: C5d
phase: Interaction Transaction / Document Commit
lane: segment move ViewModel update helper removal
branch: main
baseline_tag: v01.00.15
baseline_commit: ce0c2c5b
current_start_commit: abce701c
device_id: not used for this focused simulator checkpoint
dirty_state_classification:
  - segment move document update helper removal
  - focused transaction suite proof
rollback_point: abce701c
owner_exception: none
```

## Problem

After C5a-C5c, selection move respected the NLE transaction rule: live drag
updates preview state, while document mutation happens at release. Segment move
still had a legacy ViewModel helper, `updateSubtitleSegmentMove`, that mutated
`subtitles` during preview. The live timeline UI did not call this helper, but
keeping it as a public direct path kept the old preview-as-document contract
alive in tests.

## Change

- Removed `ContentViewModel.updateSubtitleSegmentMove`.
- Updated existing ContentViewModel tests that called the helper so begin keeps
  document rows stable and finish performs the commit.
- Added `ContentViewModelDragTransactionTests` as a focused proof suite for the
  document-stable-until-release contract.

## Validation

Static reference check:

```text
PASS rg -n "updateSubtitleSegmentMove\(" ios/Taption ios/TaptionTests
```

The command exits with no matches after this checkpoint.

Focused transaction test:

```text
PASS /Users/u_mo_c/Documents/taption/ios/Reports/Logs/nle-c5d-segment-viewmodel-transaction.log
```

Generic iOS build:

```text
PASS /Users/u_mo_c/Documents/taption/ios/Reports/Logs/nle-c5d-generic-ios-build.log
```

## Non-Goals

This checkpoint does not claim:

- boundary direct update helper semantics have been converted;
- C5 is complete across every drag type;
- real iPad drag smoothness, CPU, or keyboard/focus behavior is proven.

## Next Checkpoint

Continue C5 with boundary direct update helper conversion/removal, or split to
C6 text focus if fresh device evidence makes keyboard/focus the next critical
path.
