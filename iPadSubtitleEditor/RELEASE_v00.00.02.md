# RELEASE v00.00.02

Release date: 2026-05-31
Phase: IOS_EDITOR_HOTFIX_v00_00_02
Base branch: `pr-upstream-upgrade`
Immediately previous release: `v00.00.01`
Release app version: `00.00.02`
Document version: `00.00.02-ios`
TestFlight build number: `1`

## Summary

v00.00.02 is a focused hotfix checkpoint for the current Taption iPad editor.
It stabilizes touch-widget timeline dragging, restores paired video + subtitle
opening on device with iOS document permissions, lowers waveform density toward
the desktop app feel, and tightens several editor visual/voice-input details
found during hands-on device review.

## Changes Since v00.00.01

- Reconnected touch-widget dragging to the same frame navigation behavior as
  the global canvas path, then reduced sensitivity so drag distance feels less
  twitchy.
- Removed the drag-release jump by keeping the last moved timeline frame rather
  than rolling the playhead back to the center immediately.
- Restored paired video + subtitle opening for same-folder, same-stem files.
  When iOS grants only the selected video scope and blocks the sibling `.srt`,
  Taption now asks for the containing folder and finishes loading the pair.
- Added companion-folder bookmark reuse and safer folder URL normalization for
  document-picker URLs that do not carry a directory hint.
- Reduced waveform point density from the over-amplified mobile setting toward
  the desktop-style display balance.
- Kept voice-recognition mode active when moving with previous/next segment
  controls, while committing the current transcript before navigation.
- Aligned imported subtitle quantization so short frame gaps can be absorbed
  without creating overlapping segments; remaining overlaps stay flagged as
  subtitle errors.
- Adjusted playhead and subtitle-row visuals so handles render in front and row
  frames match the subtitle segment height.

## Code Review Notes

- Reviewed the high-risk release surfaces: file import security scope handling,
  companion folder fallback, touch-widget drag completion, waveform extraction,
  subtitle import quantization, and release/version consistency.
- Fix applied during review: folder picker URLs can arrive without
  `hasDirectoryPath`; storing those as files would persist the parent folder and
  make paired subtitle recovery unreliable. The store and active import scope
  path now confirm directory status via resource values/file metadata.
- The iOS permission model still means MP4-only selection cannot silently read a
  sibling SRT unless the folder scope has already been granted. The app now
  handles that by requesting the folder once and reusing the grant.

## Verification

- `Scripts/validate_version.sh`
- `git diff --check`
- Generic iOS app build:
  `xcodebuild -project iPadSubtitleEditor.xcodeproj -scheme iPadSubtitleEditor -configuration Debug -destination 'generic/platform=iOS' build`
- Generic iOS test build, without simulator execution:
  `xcodebuild -project iPadSubtitleEditor.xcodeproj -scheme iPadSubtitleEditor -sdk iphoneos -configuration Debug -destination 'generic/platform=iOS' build-for-testing`
- Connected iPad install/launch was used during the paired-import permission
  investigation before release closure; default simulator execution was kept
  out of the final release validation per project preference.

## Remaining Risk

- If a user selects only an MP4 from a provider that refuses folder access, iOS
  can still prevent sibling SRT loading. Selecting both files together or
  granting the containing folder resolves this.
- TestFlight/App Store export remains dependent on Apple account/profile
  readiness outside this source release checkpoint.
