# RELEASE v01.00.18

Release date: 2026-06-27
Phase: IOS_EDITOR_RELEASE_V01_00_18
Base branch: `main`
Immediately previous release: `v01.00.17`
Release app version: `01.00.18`
Document version: `01.00.18-ios`
TestFlight build number: `74`

## Summary

v01.00.18 is the NLE migration planning cleanup and drag-skimming policy
checkpoint. It keeps the `v01.00.15` visible editing contract as the UI/UX
baseline while moving active NLE planning into `docs/nle_engine/optimize.md` and adding a small
policy seam for Final Cut Pro-style drag preview behavior.

## Highlights

- Consolidates `implementation_plan.md` into `docs/nle_engine/optimize.md` so the active NLE
  migration plan has one source of truth.
- Trims `docs/planning_queue/ACTION_ITEMS.md` down to live queue items only.
- Adds `NLEDragSkimmingPolicy` for drag-time preview ownership:
  - global canvas drag bypasses VAD snapping;
  - touch-widget playhead drag keeps the VAD-bypass path;
  - subtitle segment movement removes VAD speech ranges from movement snap
    candidates;
  - subtitle boundary resize keeps the existing VAD snap contract.
- Documents the cut-boundary candidate direction:
  - exact stitched/render sidecar boundaries as `cut_exact`;
  - background low-resolution content detection candidates as `cut_detected`;
  - no optical-flow or frame analysis on the iPad drag hot path.

## Validation

- `git diff --check`
- `cd ios && Scripts/validate_version.sh`
- `python3 ios/Scripts/audit_nle_current_snapshot.py --repo-root .`
- `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/NLEDragSkimmingPolicyTests -quiet`
- `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/ContentViewModelTests/playheadScrubSnapsToVADSpeechRanges -quiet`
- `cd ios && xcodebuild -project taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' build -quiet`

## TestFlight

- Archive/export/upload passed:
  - archive: `ios/Reports/Archives/Taption-01.00.18-74.xcarchive`
  - export: `ios/Reports/TestFlightExport/01.00.18-74/Taption.ipa`
  - upload log: `ios/Reports/Logs/testflight-upload-01.00.18-74.log`
  - App Store Connect: `BUILD-STATUS: VALID`, `IMPORT-STATUS: VALID`,
    `BUILD-AUDIENCE-TYPE: INTERNAL_ONLY`, delivery UUID
    `11e1256d-8626-4b49-9ba6-8f31fff38e65`

## Notes

- TestFlight upload proof is package/delivery proof only. NLE runtime behavior,
  120Hz smoothness, CPU p95, visual sharpness, and keyboard/focus behavior still
  require current iPad logs and screenshots before they can be called proven.
