# RELEASE v01.00.17

Release date: 2026-06-25
Phase: IOS_EDITOR_RELEASE_V01_00_17
Base branch: `main`
Immediately previous release: `v01.00.16`
Release app version: `01.00.17`
Document version: `01.00.17-ios`
TestFlight build number: `73`

## Summary

v01.00.17 build 73 is the TestFlight checkpoint for restoring the subtitle
timeline visual contract while keeping the Metal timeline backend active, plus
the latest edit-mode handle parity and playback CPU-p95 stabilization patches.

This release keeps Metal for the dense timeline surface work, but moves subtitle
segment fill, border chrome, resize dashes, move guides, and the subtitle-track
playhead tail back to a 2D renderer path so the iPad editing surface matches the
sharp 01.00.15-style behavior.

## Highlights

- **Hybrid timeline ownership**
  - Keeps `metal` as the default timeline backend.
  - Adds an explicit subtitle-track 2D renderer policy for the default Metal
    fallback path.
  - Leaves full Metal subtitle chrome as a candidate path only.

- **Subtitle segment clarity**
  - Draws subtitle segment fill and stroke through the 2D Canvas path instead
    of duplicating Metal segment primitives.
  - Pre-composites subtitle segment fill over the panel background so the
    segment body is rendered as a solid, non-blurred interior.
  - Restores dense red resize dash styling with the `[4, 3]` dash contract and
    2pt stroke width.

- **Editing guide visibility**
  - Restores the red segment-move boundary guide on the Metal default path.
  - Moves the subtitle-track playhead tail out of Metal primitive rendering and
    back to the 2D overlay path.
  - Adds timeline diagnostics for subtitle 2D renderer ownership and Metal
    subtitle primitive ownership.
- **Build 73 follow-up fixes**
  - Matches edit-mode corner handle hit area to the normal-mode policy.
  - Keeps subtitle segment body identity stable across edit/normal mode.
  - Coalesces duplicate async text-focus acquisition requests.
  - Adds a visible subtitle-layout cache for playhead-only playback ticks.
  - Pixel-aligns subtitle segment fill/stroke Canvas rects to avoid fractional
    edge blur.
  - Draws the subtitle-track playhead tail as a 1-physical-pixel opaque line.
  - Disables VAD speech-range snap candidates for `singleEdgeMove` subtitle
    movement while preserving VAD snapping for playhead/subtitle-boundary work.
  - Caches visible render rects with the visible-layout cache so playhead-only
    ticks reuse both layout and render-block geometry.

## Validation

- `git diff --check` passed.
- `Scripts/validate_version.sh` passed with `Version OK: 01.00.17`.
- Focused unit tests passed on `iPad Air 11-inch (M4)`:
  - `SubtitleFrameTrackGestureManagerTests`
  - `SubtitleFrameTrackBlockCacheTests`
- Generic iOS build passed:
  `xcodebuild -project ios/taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' build -quiet`.
- TestFlight archive / export / upload passed:
  - archive: `ios/Reports/Archives/Taption-01.00.17-73.xcarchive`
  - export: `ios/Reports/TestFlightExport/01.00.17-73/Taption.ipa`
  - upload log: `ios/Reports/Logs/testflight-upload-01.00.17-73.log`
  - App Store Connect: `BUILD-STATUS: VALID`, `IMPORT-STATUS: VALID`,
    `BUILD-AUDIENCE-TYPE: INTERNAL_ONLY`, delivery UUID
    `6b67b988-8b88-444c-9a28-22330ac1a8d7`

## Notes

- The connected iPad and iPhone were visible but unavailable during local proof,
  so build 73 does not include fresh physical install or screenshot proof.
- Owner will install the TestFlight build and upload iCloud logs for behavior
  proof.
