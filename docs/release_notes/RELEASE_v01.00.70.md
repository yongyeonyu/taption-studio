# RELEASE v01.00.70

Release date: 2026-07-08
Phase: IOS_EDITOR_RELEASE_V01_00_70
Base branch: `main`
Immediately previous release: `v01.00.69`
Release app version: `01.00.70`
Document version: `01.00.70-ios`
App build number: `127`

## Summary

v01.00.70 packages the editor bug batch and KPD PR #1 merge: playhead slice
gesture semantics, boundary-jump selection sync, and low-zoom frame-X cache
optimization.

## Changes

### Editor Interaction
- Moves the playhead pill handle between clip and subtitle segments.
- Updates two-finger trackpad slice gestures so upward motion targets clip
  split/delete and downward motion targets subtitle/silence split/delete.
- Adds 50% split and 100% delete guide semantics with distinct guide colors.
- Treats exact clip/subtitle/silence boundaries as no-op split/delete targets.
- Preserves silence segment editing: split silence into silence rows, merge
  adjacent silence rows on delete, and distribute a deleted single silence gap
  across neighboring subtitles.

### Boundary Selection
- Merges KPD PR #1 for boundary-jump selection sync.
- Adds `PlaybackSubtitleSync.boundaryJumpSelectionID` so `<<` / `>>` boundary
  jumps select the half-open right-hand active subtitle and clear gap targets.

### Performance
- Merges KPD PR #1 low-zoom frame-X cache optimization.
- Replaces the materialized per-frame X coordinate table with O(1) analytic
  content-X calculation while preserving the existing reverse lookup contract.

## Validation

- `git diff --check` passed.
- Focused simulator tests passed for the changed playhead/slice paths:
  `SubtitleSegmentSliceGestureTests`, `TimelineTrackpadGesturePolicyTests`,
  `PlayheadVisualStateTests`, `NLEClipStripTimelineLayoutTests`, and the
  silence split/delete `ContentViewModelTests` cases.
- KPD PR #1 merge validation:
  `PlaybackSubtitleSyncTests` passed; boundary-jump `ContentViewModelTests`
  focused cases passed. `TimelineViewportLayoutTests` execution was blocked by
  CoreSimulator launch `Busy`, while generic simulator and generic iOS builds
  passed.
- Generic iOS build passed.
- Generic iOS Simulator build passed.
- Archive succeeded:
  `ios/Reports/Archives/Taption-01.00.70-127.xcarchive`.
- Export succeeded:
  `ios/Reports/TestFlightExport/01.00.70-127/Taption.ipa`.
- TestFlight upload succeeded and processed as `VALID` / `INTERNAL_ONLY`.
  Delivery UUID: `e53ede49-81c2-4070-bbf8-e740fc4bb1b0`.
  Upload log: `ios/Reports/Logs/testflight-upload-01.00.70-127.log`.

## Remaining Device Proof

- Connected-iPad proof is still required for boundary-jump visual single
  highlight and 0% zoom frame-time/log improvement.
