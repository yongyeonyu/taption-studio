# NLE C5c Selection Move ViewModel Checkpoint - 2026-06-26

## NLE_EXECUTION_CHECKPOINT

```text
id: C5c
phase: Interaction Transaction / Document Commit
lane: selection move ViewModel update helper removal
branch: main
baseline_tag: v01.00.15
baseline_commit: ce0c2c5b
current_start_commit: ff349b20
device_id: not used for this focused simulator checkpoint
dirty_state_classification:
  - selection move document update helper removal
  - build/static-reference proof
rollback_point: ff349b20
owner_exception: none
```

## Problem

After C5a and C5b, selection move preview no longer flowed through the live
timeline UI update callback. One ViewModel-side direct helper still existed:
`ContentViewModel.updateSubtitleSelectionMove`. It mutated `subtitles` during
preview and existed only as a legacy direct API/test surface.

## Change

- Removed `ContentViewModel.updateSubtitleSelectionMove`.
- Updated the selection-move ViewModel regression test so begin keeps the
  document rows stable and release remains the single commit point.
- Verified no remaining production/test caller for `updateSubtitleSelectionMove`
  exists.

## Validation

Static reference check:

```text
PASS rg -n "updateSubtitleSelectionMove\(" ios/Taption ios/TaptionTests
```

The command exits with no matches after this checkpoint.

Generic iOS build:

```text
PASS /Users/u_mo_c/Documents/taption/ios/Reports/Logs/nle-c5c-generic-ios-build.log
```

Attempted but not accepted as proof:

```text
PARTIAL /Users/u_mo_c/Documents/taption/ios/Reports/Logs/nle-c5c-selection-viewmodel-transaction.log
```

The full `ContentViewModelTests` suite still fails on unrelated
playback/recent-project cases:

- `togglePlaybackClearsStaleScrubPreviewSoObservedPlaybackTimeCanAdvancePlayhead`
- `loadingSRTThenPhotoVideoRecordsMixedMediaSessionAsRecent`
- `openingRecentMixedMediaSessionDoesNotFallbackToOlderAISSProject`
- `missingRecentProjectIsRemovedAndReportsEnglishStatus`

The exact single-test `xcodebuild -only-testing` selector executed 0 Swift
Testing tests and is also not accepted as proof.

## Non-Goals

This checkpoint does not claim:

- every ContentViewModel direct preview helper has been removed;
- boundary resize or single-segment move direct update helpers are pure;
- C5 is complete;
- real-device behavior has improved.

## Next Checkpoint

Continue C5 by addressing boundary and single-segment direct update helpers, or
split to C6 text-focus ownership if the next device evidence points there.
