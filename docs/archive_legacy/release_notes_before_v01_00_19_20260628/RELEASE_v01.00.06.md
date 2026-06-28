# RELEASE v01.00.06

Release date: 2026-06-15
Phase: IOS_EDITOR_RELEASE_V01_00_06
Base branch: `main`
Immediately previous release: `v01.00.05`
Release app version: `01.00.06`
Document version: `01.00.06-ios`
TestFlight build number: `31`

## Summary

v01.00.06 is a major release-hardening patch that resolves iPad-specific AV1 playback freezes and keyboard dismissal issues. It deactivates the unstable SwiftVLC-based software playback path and introduces an in-app HEVC (H.265) video transcoder for AV1 inputs. Additionally, it unifies silence segments (gaps) to render text inputs and support focus navigation without resigning the keyboard.

## Highlights

- **AV1 Codec Deactivation & HEVC Transcoding**:
  - SwiftVLC-based custom software playback is deactivated. All video formats now play via the native hardware-accelerated `AVPlayer`.
  - Added an in-app transcoding workflow that detects AV1 videos on import, prompts the user, and uses `AVAssetExportSession` to convert them to HEVC (H.265) MP4 in a background task, preserving quality and resolution.

- **Gap Text Editor Unification**:
  - Silence segments (gaps) are now treated symmetrically with regular subtitles in terms of text entry. Clicking a gap opens a text input on the timeline, preventing the keyboard from disappearing.
  - Typing in a gap automatically converts it into a normal subtitle segment.

- **Unconditional Edit Mode Exit**:
  - Exits editor modes (`.editingSubtitleEditor` or `.editingTimeline`) unconditionally on software keyboard dismissal if no active focus transfer is happening.

- **Silence Segment Deletion and Absorption Cleanup**:
  - Deleting silence gaps no longer triggers ad-hoc absorption into adjacent segments.
  - Removed collapsing of short imported silence gaps (1-3 frames) to keep import structures exact.

- **Opposite-Direction Drag Correction**:
  - Fixed opposite-direction single edge boundary adjustments (`singleEdgeMove`) to snap to the cursor target frame rather than falling back to raw pointer values.

## Verification

- `Scripts/validate_version.sh`
- `xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -quiet`
- `xcodebuild -project taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' build -quiet`
