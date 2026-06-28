# RELEASE v01.00.04

Release date: 2026-06-14
Phase: IOS_EDITOR_RELEASE_V01_00_04
Base branch: `main`
Immediately previous release: `v01.00.03`
Release app version: `01.00.04`
Document version: `01.00.04-ios`
TestFlight build number: `29`

## Summary

v01.00.04 is a release-hardening patch for the iPad editor and closeout tooling.
It packages the latest subtitle move-preview fixes, keyboard/edit-mode stability
work, AV1 edit-surface recovery, and Jammini routing cleanup into one clean
release checkpoint.

## Highlights

- **Subtitle move-preview stability**:
  - Tightened whole-segment move preview anchoring so the yellow preview box
    follows the approved red guide contract during left/right arrow-driven moves.
  - Kept gap-only movement previews aligned with magnet policy, including gap
    snap suppression and reordered-neighbor visibility cleanup.

- **Editor focus and AV1 recovery**:
  - Hardened subtitle editor focus retention around keyboard/double-tap entry
    and floating cursor navigation so stale hide/blur events no longer drop edit
    mode unexpectedly.
  - Recreated the AV1 software video surface when edit-mode layout transitions
    would otherwise leave the preview visually frozen.

- **Collaboration/routing closeout**:
  - Updated Jammini conversation resolution and delegation routing so the active
    Taption worker thread stays bound to the newest project conversation and
    root-thread status logging remains visible during support handoff.

- **Version/Release integrity**:
  - Synchronized `AppVersion.current`, Xcode `MARKETING_VERSION`, and
    `CURRENT_PROJECT_VERSION` (29) across app, tests, and release metadata.

## Verification

- `Scripts/validate_version.sh`
- `xcodebuild -project taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' build -quiet`
- Focused tests and connected iPad install/launch proof were rerun for this batch and recorded in `docs/quality_validation/test_result.md` plus `Reports/Logs/device-*.log`.
