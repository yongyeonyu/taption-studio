# Edit-Mode Subtitle-Boundary Playback Stutter Review

This document contains the review findings, root cause analysis, target ownership, and focused test candidates for the playback stutter issue observed when crossing subtitle boundaries in edit mode.

---

## 1. Issue Description & Root Cause Analysis

### Description
During active video playback in edit mode, the playhead crossing subtitle boundaries causes noticeable audio/video stutter and layout churn.

### Root Cause
1. **Selection Update**: During playback, `syncPlaybackActiveSubtitleIfNeeded(currentFrame:)` in [ContentViewModel+Playback.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/ContentViewModel+Playback.swift) constantly updates `selectedSubtitleID` as the playhead moves across segments.
2. **Focus Observer**: In [EditorCanvasView.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/EditorCanvasView.swift), the `.onChange(of: selectedSubtitleID)` observer detects this change.
3. **Unconditional Focus Transfer**: When the editor is in editing mode (`editorMode.isEditing == true`), the observer unconditionally calls `prepareTextEditingTransferIfNeeded(to: id)` and updates the session's editing target state to `.transferring`.
4. **UIKit Overhead**: This triggers a text editing focus transition (resigning the current text view's first responder status and acquiring it on the next text view). Initiating UIKit focus acquisition and keyboard transitions on every boundary cross blocks the main thread, causing severe rendering stutter and layout churn during playback.

---

## 2. Proposed Solution (Conceptual)

- **Focus Suppression**: Modify the `selectedSubtitleID` observer in `EditorCanvasView.swift` to check `isPlaying`. If `isPlaying` is true, focus transitions (`prepareTextEditingTransferIfNeeded` and `.transferring` state transitions) must be suppressed.
- **Safe State Update**: The observer should only update `editorMode` with the new selected subtitle ID using `editorMode.updatingSelectedSubtitleID(id)` without resigning text focus, keeping the existing text view active or avoiding first responder cycling entirely during playback.

---

## 3. Modification Owners (수정 Owner)

- **Coordinator/Observer**: [EditorCanvasView.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/EditorCanvasView.swift) &rarr; `.onChange(of: selectedSubtitleID)` block.
- **Focus Controller**: [EditorCanvasView+Keyboard.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/EditorCanvasView+Keyboard.swift) &rarr; `prepareTextEditingTransferIfNeeded(to:)` logic.

---

## 4. Focused Test Candidates (Focused Test 후보)

- **Test Target**: `TaptionTests`
- **Test File**: [ContentViewModelTests+Edit.swift](file:///Users/u_mo_c/Documents/taption/ios/TaptionTests/UI/ContentViewModelTests+Edit.swift) or a new focus test suite.
- **Test Cases**:
  - `testSelectedSubtitleChangeDuringPlaybackSuppressesFocusTransfer`: Verify that when `isPlaying` is true, updating `selectedSubtitleID` does not change `editorMode`'s focus status to `.transferring` or trigger keyboard acquisition.
  - `testSelectedSubtitleChangeWhilePausedTriggersFocusTransfer`: Verify that when `isPlaying` is false, changing `selectedSubtitleID` still executes focus transfer normally to preserve fast arrow/trackpad navigation editing.
