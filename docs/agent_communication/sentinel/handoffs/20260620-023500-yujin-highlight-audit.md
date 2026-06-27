# Handoff Report — Highlight Audit: Double Selection and Highlighting in Edit Mode

## 1. Observation
- During static log analysis and investigation of `/Users/u_mo_c/Documents/taption/ios/Reports/Automation/20260620-022830-4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E-input.jsonl` (focusing on events after `2026-06-20T02:27:00` KST / `2026-06-19T17:27:00Z` UTC), a double highlight issue was identified.
- Specifically, while editing a middle subtitle segment in edit mode (where the middle segment's text editing layout is active), scrubbing the playhead to the leading silence gap (frame 0 / before first segment) or the trailing silence gap (after the last segment) causes the first or last segment to remain highlighted alongside the middle segment.
- Scrubbing the playhead to a middle silence gap correctly avoids any secondary highlights (only the editing segment is highlighted).

## 2. Logic Chain
- **FrameClockSync.activeSegmentID** (`FrameClockSync.swift`):
  When resolving the active segment under the playhead, this function checks if the current frame falls within any segment's range. If not, it applies boundary fallbacks: returning `firstSegment.id` if the frame is before the first segment's start, or `lastSegment.id` if the frame is after the last segment's end. For middle silence gaps, it correctly returns `nil`.
- **PlaybackSubtitleSync.resolvedActiveSubtitleID** (`PlaybackSubtitleSync.swift`):
  In edit mode (`isPlaying == false`), this resolves to `selectedSubtitleID`. However, during a playhead scrub, `selectedSubtitleID` is updated to the ID returned by `activeSegmentID`.
  - When scrubbing to a middle gap, `activeSegmentID` returns `nil`, resetting `selectedSubtitleID` to `nil` (no highlight).
  - When scrubbing to the leading or trailing gap, `activeSegmentID` returns `first.id` or `last.id`, resetting `selectedSubtitleID` to `first.id` or `last.id` (highlighting the edge segment).
- **SegmentTimelineChromeStyleResolver.resolve** (`SegmentTimelineChromeStyleResolver.swift`):
  A segment is resolved as `active = true` if `segment.id == activeSubtitleID || segment.id == selectedSubtitleID || segment.id == editingSubtitleID`.
  When the playhead is scrubbed to the leading gap while editing a middle segment:
  - The first segment is marked active because `activeSubtitleID` or `selectedSubtitleID` points to `first.id`.
  - The middle segment remains active because `editingSubtitleID` points to the middle segment.
  - Consequently, both segments draw their active fills and strokes, causing a double highlight in the UI.

## 3. Caveats
- This review is purely analytical. No code modifications or commits have been applied to the codebase.
- The proposed solution assumes standard playhead and selection behaviors for normal playback.

## 4. Conclusion
- The double highlight is caused by out-of-bounds boundary fallbacks inside `FrameClockSync.activeSegmentID` and `SubtitleTimelineNavigationFocus.focusedSubtitleID` returning edge segment IDs when the playhead is in silence.
- **Smallest Safest Path**:
  1. In `FrameClockSync.activeSegmentID` (`FrameClockSync.swift`), remove the fallbacks returning `first.id` and `last.id` when the frame is out-of-bounds.
  2. In `ContentViewModel+Playback.swift` (inside `syncTimelineNavigationSelection`), disable `allowEdgeFallback` if the editor is currently in edit mode (`isEditing == true`).
- Marked as `DEX_REVIEW_READY`.

## 5. Verification Method
- Perform compilation build:
  ```bash
  xcodebuild -project taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' build -quiet
  ```
- Run the unit test suite:
  ```bash
  xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -quiet
  ```
