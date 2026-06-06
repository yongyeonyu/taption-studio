# RELEASE v00.00.07

Release date: 2026-06-07
Phase: IOS_EDITOR_RELEASE_v00_00_07
Base branch: `main`
Immediately previous release: `v00.00.06`
Release app version: `00.00.07`
Document version: `00.00.07-ios`
TestFlight build number: `17`

## Summary

v00.00.07 is the current Taption release checkpoint on `main` advancing to build `17`.

## Highlights

- Playhead snap-centering on initial video load.
- Restored playhead time/frame badge tap callback to trigger the Video Frame Jump dialog.
- Configured fit-to-view zoom button weight override to thin stroke weight (`.light`) to match minus/plus icons pixel thickness.
- Aligned 2-segmented controls and 3-segmented controls inside settings categories to a matching maximum control width of `210` points.
- Implemented Admin Mode toggle sequence detector inside the Video Info popup scrim (Quadrant taps in order `144324122`).
- Advanced marketing version to `00.00.07` and project version to `17` across Xcode and source version controls.

## Verification

- `Scripts/validate_version.sh`
- `xcodebuild -project taption.xcodeproj -scheme Taption -destination "platform=iOS Simulator,id=4819C50A-B736-44CD-9FD6-E4D387E3B2D4" test`
