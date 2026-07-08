# RELEASE v01.00.69

Release date: 2026-07-08
Phase: IOS_EDITOR_RELEASE_V01_00_69
Base branch: `main`
Immediately previous release: `v01.00.68`
Release app version: `01.00.69`
Document version: `01.00.69-ios`
App build number: `126`

## Summary

v01.00.69 packages the editor transport follow-up: S2 subtitle display-row
memoization, scissors transport visibility fixes, and landscape playback
transport geometry tuning for iPad device verification.

## Changes

### Performance
- Adds `SubtitleTimelineDisplayRowsCache` in `SubtitleFrameTrackView` so scroll,
  pan, and playback ticks reuse split-preview display rows when subtitles,
  split preview, and FPS are unchanged.

### Editor Transport
- Widens Pad, Phone, and landscape transport reserved widths for the seventh
  scissors button.
- Enlarges the landscape editing `.mainPlayback` slot so the widened transport
  is not clipped by the frame slot.
- Adds `landscape_main_playback_frame` logging to capture slot width, reserved
  transport width, resolved transport width, and video-overlap status in
  iCloud diagnostic logs.

## Validation

- `git diff --check` passed.
- Focused simulator tests passed:
  `EditorFrameLayoutTests`, `EditorPlayheadSliceActionPolicyTests`,
  `SubtitleFrameTrackCacheGenerationTests`, and `SubtitleTimelineRowsTests`.
- Generic iOS build passed.
- Archive succeeded:
  `ios/Reports/Archives/Taption-01.00.69-126.xcarchive`.
- Export succeeded:
  `ios/Reports/TestFlightExport/01.00.69-126/Taption.ipa`.
- TestFlight upload succeeded and processed as `VALID` / `INTERNAL_ONLY`.
  Delivery UUID: `a18d4f57-c3ef-4612-95f4-c176ba6e0cbe`.
  Upload log: `ios/Reports/Logs/testflight-upload-01.00.69-126.log`.
