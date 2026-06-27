# Edit-Mode Subtitle-Boundary Playback Stutter Review

This document contains the review findings, root cause analysis, target ownership, and focused test candidates for the playback stutter issue observed when crossing subtitle boundaries in edit mode.

---

## 1. Issue Description & Root Cause Analysis

### Description
During active video playback in edit mode, the playhead crossing subtitle boundaries causes noticeable audio/video stutter, layout churn, and text focus loss.

### Root Cause
1. **Selection Update**: During playback, `syncPlaybackActiveSubtitleIfNeeded(currentFrame:)` in `ContentViewModel+Playback.swift` updates `selectedSubtitleID` as the playhead moves across segments.
2. **Focus Observer**: In `EditorCanvasView.swift`, the `.onChange(of: selectedSubtitleID)` observer detects this change.
3. **Unconditional Focus Transfer**: When the editor is in editing mode (`editorMode.isEditing == true`), the observer unconditionally calls `prepareTextEditingTransferIfNeeded(to: id)` and updates the session's editing target state to `.transferring`.
4. **Focus Acquisition and UIKit Churn**: This triggers a text editing focus transition, which blurs the current text view, commits its text, and shifts focus to a hidden keyboard retention text field. Since `subtitleEditTextFocusTargetID` is not updated during this automated playhead transition, the next text view is never refocused, leaving the keyboard visible but no text view active. Committing text on every boundary cross triggers `subtitles` array updates, causing layout passes and cache invalidations that block the main thread.
5. **Redundant Scroll Animation**: The playhead selection update triggers a scroll follow in `SubtitleEditorPanelView`. Since the source is `.none` or `.editorSelection`, it tries to animate the scroll, piling up overlapping animations during active playback.

---

## 2. Proposed Solution (Conceptual)

- **Selection Suppression**: In `syncPlaybackActiveSubtitleIfNeeded(currentFrame:)`, if `isPlaying` is true AND `editorMode.isEditing` is true, bypass updating `selectedSubtitleID`. Let the computed `activeSubtitleID` update for the overlay, but leave `selectedSubtitleID` on the segment currently being edited.
- **Scroll Animation Suppression**: Ensure `shouldAnimateSelectionFollow` returns `false` if `isPlaying` is true.

---

## 3. Modification Owners (수정 Owner)

- **Coordinator/Observer**: `EditorCanvasView.swift` &rarr; `.onChange(of: selectedSubtitleID)` block.
- **Focus Controller**: `EditorCanvasView+Keyboard.swift` &rarr; `prepareTextEditingTransferIfNeeded(to:)` logic.
- **Playback Sync Controller**: `ContentViewModel+Playback.swift` &rarr; `syncPlaybackActiveSubtitleIfNeeded(currentFrame:)` logic.

---

## 4. Focused Test Candidates (Focused Test 후보)

- **Test Target**: `TaptionTests`
- **Test File**: `ContentViewModelTests+Edit.swift`
- **Test Cases**:
  - `playbackActiveSubtitleSyncBypassesSelectionUpdateWhenEditing`: Assert that `selectedSubtitleID` remains unchanged while `activeSubtitleID` updates during playback when `isPlaying == true` and `selectedSubtitleID` is set (editing is active).

---

DEX_REVIEW_READY
