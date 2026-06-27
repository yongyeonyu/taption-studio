# Handoff Report — iPad Keyboard Retention Log Review (Timeline Scrubbing & Editing Seams)

## 1. Observation
- Target Log: `20260617-011410-4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E-latest.jsonl`
- Target Time Window: `16:13:24Z - 16:13:31Z` (specifically between 16:13:29.670Z and 16:13:30.268Z)
- Phenomenon: The user navigated via `edit_next` sequentially to index 9 (`BDF5EC02-1FEB-4B1C-AD57-D091669F7678`), triggering a transfer target update to index 10 (`5B3DCD07-4BC5-4FC9-98EE-D0096DA6DF09`).
- Shortly after (16:13:29.909Z), a volume slider overlay appeared, and playback synchronized to index 67 (`38F12854-FDFB-4DDB-B6DE-6F7C0D7DB23A`) at frame 5211 (16:13:30.171Z) due to timeline scrolling/scrubbing.
- During this transition, the editing session collapsed, keyboard focus was lost, and the editor session exited (`editor_session_exited`) at 16:13:31.706Z.

## 2. Logic Chain & Component-Scoped Analysis
The failure to preserve the keyboard and the subsequent collapse of the editing state occurs due to coordinate mismatches and missing callback integration across three key areas:

### A. VideoTimelinePanels.swift (Touch & Scrub Interception)
- When users scrub the timeline via `SubtitleGlobalCanvasView` (`onScrubFrame: callbacks.onScrubToFrame`), it does not call the touch-began interceptors such as `onTrackpadTouchShouldDismissEditing` (which translates to `endInlineTextEditingForTouchWidgetTouch()`).
- Since scrubbing begins without checking or clearing the active text editing mode explicitly, it causes SwiftUI selection updates to clash with UIKit first responder state lifecycle.

### B. EditorCanvasView+Keyboard.swift (Selection Sync & Focus Hijacking)
- When timeline scrubbing changes `selectedSubtitleID` to index 67 (`38F12854-...`), the `.onChange(of: selectedSubtitleID)` callback triggers.
- In `onChange`, since `editorMode.isEditing` is still `true`, it immediately calls `prepareTextEditingTransferIfNeeded(to: id)`. This sets the transfer target `pendingSubtitleEditorTransferTargetID = 38F12854-...`.
- However, scrubbing *does not* invoke text-editing setup helpers like `beginTimelineSubtitleTextEditing` for the new target. Thus, no real UITextView gains first responder status for the target ID.
- When the previous segment’s UITextView (index 9/10) is dismantled or blurred due to viewport changes, `handleTextFocusChanged(segmentID: ..., focused: false)` is called.
- Inside `handleTextFocusChanged`, the conditional check:
  ```swift
  } else if textInputNavigationController.pendingSubtitleEditorTransferTargetID != nil {
      editorMode = editorMode.updatingFocusState(.transferring)
      return
  }
  ```
  prevents the editor mode from cleanly transitioning to `.normal`. It hangs in `.transferring` with `pendingSubtitleEditorTransferTargetID` pointing to the unsaved scrub destination, which never acquires focus.

### C. EditorTextInputNavigationController.swift (Hanging Focus Shield & State Desync)
- Because `cancelPendingSubtitleEditorTransfer()` is never explicitly called at the start of scrubbing, `pendingSubtitleEditorTransferTargetID` remains non-nil.
- The 600ms delayed task `scheduleKeyboardRetentionReleaseIfNeeded()` triggers but aborts immediately:
  ```swift
  guard let self,
        self.keyboardNavigationInteractionSourceID == nil,
        self.pendingSubtitleEditorTransferTargetID == nil, // <-- Blocks release
        self.keyboardRetentionInputSegmentID == nil else {
      return
  }
  ```
  This leaves the retention manager in a permanently desynced state. The physical keyboard drops because the targeted UITextView never gained focus, leading to eventual session teardown.

## 3. Caveats & Non-Modifying Baseline
- This is a diagnostic review-only task. Absolutely no source code files have been modified.
- Resolution should involve invoking `textInputNavigationController.cancelPendingSubtitleEditorTransfer()` when scrubbing starts, and bypassing `prepareTextEditingTransferIfNeeded` in `onChange(of: selectedSubtitleID)` if selection shift is driven by non-text interactions (scrubbing/dragging).

## 4. Conclusion
- The pipeline break occurs because `onScrubTimelineNavigationToFrame` (triggered by global canvas and trackpad scrubbing) fails to notify the `EditorTextInputNavigationController` to drop the active transfer target.
- Marked as `DEX_REVIEW_READY`.

## 5. Verification Plan
### Automated Tests
- Run full suite to check for side-effects:
  ```bash
  xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -quiet
  ```
### Manual Verification
- Enter timeline text-editing, swipe/scrub the timeline, and verify that the keyboard dismisses immediately without leaving the editor canvas in a hung `.transferring` state.
