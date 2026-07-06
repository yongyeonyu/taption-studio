# RELEASE v01.00.63

Release date: 2026-07-06
Phase: IOS_EDITOR_RELEASE_V01_00_63
Base branch: `main`
Immediately previous release: `v01.00.62`
Release app version: `01.00.63`
Document version: `01.00.63-ios`
App build number: `120`

## Summary

v01.00.63 carries the editor interaction, clip-boundary snapping, album-project
restore, and fullscreen/global-canvas responsiveness fixes on `main` into a new
internal TestFlight build. It keeps TestFlight delivery and runtime behavior
proof as separate evidence surfaces.

## Changes

- Reserves two-finger tap for undo and moves subtitle/diamond timing alignment
  to the main playback `I` control plus the one-finger playhead-handle slice
  action.
- Snaps subtitles near a newly split NLE clip boundary to that boundary and
  includes NLE clip start/end frames in playhead snap candidates.
- Defers photo-library `.aissproj` video restore until project state is applied
  so album-backed projects can reload their runtime media.
- Keeps fit-to-view/global-canvas drag on overview seek throttle and moves
  timeline interaction state into a reference-owned NLE-style store.

## Validation

- `cd ios && Scripts/validate_version.sh` passed with `Version OK: 01.00.63`.
- `git diff --check` passed.
- Focused simulator/source tests from the editor interaction batch passed before
  the version bump:
  `ContentViewModelTests/nleClipSplitSnapsNearbySubtitleEdgesToNewClipBoundaryAndUndoRestores`,
  `ContentViewModelTests/openingRecentPhotoLibraryAISSProjectRestoresAlbumVideoRuntime`,
  `ContentViewModelTests/playheadSnapCandidateIndexIncludesNLEClipBoundaries`,
  `ContentViewModelTests/playheadSnapCandidateCacheInvalidatesWhenNLEClipBoundariesChange`,
  `EditorCanvasPopupKeyboardCleanupSourceTests/globalCanvasScrubAlwaysUsesOverviewSeekThrottle`,
  and `TimelineInteractionStateStoreTests`.
- Generic iOS build passed before the version bump:
  `xcodebuild -project taption.xcodeproj -scheme Taption -destination
  'generic/platform=iOS' build -quiet`.
- Release archive passed with signing enabled:
  `ios/Reports/Archives/Taption-01.00.63-120.xcarchive`.

## Release Delivery

- App Store Connect export passed:
  `ios/Reports/TestFlightExport/01.00.63-120/Taption.ipa`.
- TestFlight upload passed. App Store Connect processing returned
  `VALID` / `INTERNAL_ONLY` for build `120`; delivery UUID
  `11eede48-f022-43b7-83f5-6949bc34aa99`.
- IPA size: `27M` (`27.0MB`); app bundle `43.4MB`; archive `99.9MB`;
  executable `42.5MB`; IPA sha256
  `2bdaea3649de97fa4606876d9f9383908c13aaaed7671a224c7099231824cfbc`.
  Size evidence:
  `docs/validation_evidence/release_binary_size_observations_01.00.63_120.json`.

## Next Owner

Fresh connected-iPad runtime proof for the changed editor workflows remains a
separate follow-up from this TestFlight delivery proof.
