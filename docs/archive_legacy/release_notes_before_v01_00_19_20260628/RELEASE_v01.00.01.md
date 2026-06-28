# RELEASE v01.00.01

Release date: 2026-06-13
Phase: IOS_EDITOR_RELEASE_v01_00_01
Base branch: `main`
Immediately previous release: `v01.00.00`
Release app version: `01.00.01`
Document version: `01.00.01-ios`
TestFlight build number: `26`

## Summary

v01.00.01 is the first post-`01.00.00` release-candidate patch line. It carries
the recent subtitle editor stability fixes, AV1 direct playback policy cleanup,
and the verified timeline regression hardening into the next TestFlight upload.

## Highlights

- **Subtitle Editor Stability**:
  - Preserves edit mode during floating keyboard navigation and keeps subtitle
    segment editing lifted above the iPad software keyboard.
  - Keeps floating navigation touch-safe areas active before text input blur can
    dismiss the active editing session.
- **Timeline / Gap Merge Hardening**:
  - Suppresses stale overwrite popups when a boundary drag only closes a single
    silence gap.
  - Restores `singleEdgeMove` gap-closing carry-over behavior while preventing
    moving-arrow overwrite popup creation.
  - Ensures body moves push overlapping neighbors instead of clamping against
    their current edges.
- **AV1 Playback / Export Separation**:
  - Keeps AV1 preview/playback on the original asset path.
  - Keeps burned subtitle video export on the HEVC/H.265 policy path.

## Verification

- `Scripts/validate_version.sh`
- `xcodebuild test -project ios/taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/SubtitleTimelineRowsTests -quiet`
- Focused AV1, keyboard overlay, runtime override, gap overwrite, and moving-arrow tests.
- `xcodebuild -project ios/taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' build -quiet`
- TestFlight archive/export/upload to be executed for build `26`.
