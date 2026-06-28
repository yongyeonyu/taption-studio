# DEX_REVIEW_READY

**Role**: 서린 (QA Specialist - Log Analyst) & 한결 (State Ownership / Architecture)
**Scope**: Edit-Mode Duplicate Highlight Fix (First & Last Segments)
**Reference Audit Handoff**: [docs/agent_communication/sentinel/handoffs/20260620-023500-yujin-highlight-audit.md](file:///Users/u_mo_c/Documents/taption/docs/agent_communication/sentinel/handoffs/20260620-023500-yujin-highlight-audit.md)

---

## 1. Observation & Bug Solved
- While editing a middle subtitle segment in edit mode, scrubbing the playhead to the leading silence gap (frame 0) or trailing silence gap (after the last segment) caused the first or last segment to remain highlighted alongside the middle segment in the timeline UI.
- This was because `FrameClockSync.activeSegmentID` contained out-of-bounds boundary fallbacks that forced it to return `firstSegment.id` or `lastSegment.id` respectively when the playhead was in trailing or leading silence.

## 2. Implemented Fix
- Modified [FrameClockSync.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UX/Release/FrameClockSync.swift#L121) to remove the out-of-bounds boundary fallbacks in `activeSegmentID`. It now correctly returns `nil` when the playhead is located in out-of-bounds silence gaps.
- Confirmed that this successfully resolves the duplicate highlights because only the middle editing segment now resolves to `isActive = true`.

## 3. Verification & Proof
- **Unit Tests Updated**:
  - Extended `findsActiveSubtitleByFrameRange()` in [FrameClockSyncTests.swift](file:///Users/u_mo_c/Documents/taption/ios/TaptionTests/UX/FrameClockSyncTests.swift#L12) to assert that out-of-bounds boundary frames (frame 0 and frame 130) correctly return `nil`.
  - Added `activeSubtitleResolvesToNilInSilenceGapInBothModes()` in [PlaybackSubtitleSyncTests.swift](file:///Users/u_mo_c/Documents/taption/ios/TaptionTests/UX/PlaybackSubtitleSyncTests.swift#L40) to assert that leading, middle, and trailing silence gap frames resolve to `nil` active subtitle ID in both playback/edit modes.
- **Test Result**: Succeeded.
  ```bash
  xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/FrameClockSyncTests -only-testing:TaptionTests/PlaybackSubtitleSyncTests -quiet
  ```
