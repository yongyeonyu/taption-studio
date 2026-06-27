# NLE C74 Global Canvas Overview Diagnostic Checkpoint - 2026-06-27

## Scope

- Close the remaining Final Cut Pro-style drag skimming cleanup item.
- Make the global canvas mini-overview mapping name explicit and route it
  through `NLEDragSkimmingPolicy`.
- Keep visible UI/UX unchanged.

## Change

- Added `NLEDragSkimmingPolicy.globalCanvasOverviewFrame(...)`.
- `SubtitleGlobalCanvasSnapshot.frame(atViewportX:width:)` now delegates to that
  policy helper.
- Global canvas scrub interaction logs now include:
  - `nle_drag_surface=global_canvas_mini_overview`
  - `frame_mapping=overview_fraction`

## Validation

- `git diff --check`
  - passed
- `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -parallel-testing-enabled NO -only-testing:TaptionTests/NLEDragSkimmingPolicyTests -only-testing:TaptionTests/SubtitleGlobalCanvasSnapshotTests -quiet`
  - passed
- `cd ios && xcodebuild -project taption.xcodeproj -scheme Taption -configuration Release -destination 'generic/platform=iOS' build -quiet`
  - passed with the existing `appStoreReceiptURL` deprecation warning

## Proof Boundary

- C74 completes the shared naming and policy ownership cleanup for the current
  drag-skimming lane.
- Manual connected-iPad visual proof remains tracked separately under
  `real-device visual proof`.
