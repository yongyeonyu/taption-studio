# Handoff Report — Normal Playback selectedSubtitleID Fast Path & EditorMode Sync Review

- **Date**: 2026-06-23
- **Author**: Antigravity (Jammini bounded support delegate)
- **Roles Involved**: 한결 (Architecture & Logic), 서린 (QA & False-Confidence Guard), 유진 (Interaction Clarity)
- **Status**: DONE (Review-only analysis packet, no code modifications applied)

---

## 1. Recommendation: 보류 (Defer / Reject)
We recommend **deferring (rejecting)** the proposal to avoid mutating `editorMode = .normal(selectedID: newValue)` during active normal playback. While avoiding this state change theoretically eliminates double-invalidation overhead on the `EditorCanvasView` state pipeline, it introduces high-risk architectural regressions in focus transition, shortcut routing, and hotkey editing during playback.

---

## 2. Key Findings & Code Inspection

### A. The Double-Invalidation Pipeline
In `EditorCanvasView+Keyboard.swift`:
1. When playback is active, the view model periodically publishes changes to `@Published var selectedSubtitleID`.
2. This publishes a change through SwiftUI, scheduling a redraw for `EditorCanvasView` and its subviews.
3. Simultaneously, `handleSelectedSubtitleIDChange(oldValue:newValue:)` is triggered, calling `applyNormalPlaybackSelectionChangeWithoutTrace(newValue)`:
   ```swift
   private func applyNormalPlaybackSelectionChangeWithoutTrace(_ newValue: UUID?) -> Bool {
       guard isPlaying, !editorMode.isEditing, !voiceScriptState.isActive else { return false }
       if editorMode.selectedSubtitleID != newValue {
           editorMode = .normal(selectedID: newValue)
       }
       return true
   }
   ```
4. This mutates the local `@State var editorMode` inside `EditorCanvasView`, scheduling a **second** layout invalidation cycle in SwiftUI within the same frame.

---

## 3. Concrete Risk Points of Bypassing editorMode Sync

If we bypass this sync during normal playback (i.e. leaving `editorMode` with the stale `selectedID` at playback start), the following critical regressions will occur:

### Risk 1: Playback-to-Edit Transition Target Mismatch (UX Breakdown)
- **Scenario**: A user is playing back a video. They see a typo and directly double-tap or click a subtitle row to edit it while the player is running.
- **The Bug**: Since `editorMode` was not synced and points to a stale `selectedID`, the tap handler or keyboard focus system will initialize an editing session (`.editing(...)`) targeting the stale subtitle block instead of the currently active row. This results in the wrong subtitle editor popping up.

### Risk 2: Shortcut / Hotkey Navigation Inconsistencies
- **Scenario**: During active playback, a user presses a keyboard shortcut (e.g., arrow keys or tab navigation via Magic Keyboard).
- **The Bug**: Keyboard navigation policies rely on `editorMode.selectedSubtitleID` to evaluate the relative transition targets. Bypassing the sync will cause keyboard commands to jump relative to the playback start point, teleporting focus away from the playhead.

### Risk 3: Playback Stop Focus Restoration Regression
- **Scenario**: Playback stops, and the editor needs to restore focus to the row at which playback halted (e.g., `handlePlaybackStateChangedForTimelineTextFocus`).
- **The Bug**: If `editorMode` remains stale, the stop handler will restore focus to the old row, forcing the editor list to jump backward to the playback start location.

---

## 4. Alternate Optimization Seam (If Option is Forced)
If this fast-path optimization must be pursued for extreme performance metrics, it cannot be a simple bypass. It requires a **"Late Binding Sync on Playback Stop or Mode Exit"**:
- **Mechanism**: Skip `editorMode` changes during `isPlaying == true`. However, the moment `isPlaying` transitions to `false`, or any user-tap triggers editing, force-synchronize `editorMode = .normal(selectedID: viewModel.selectedSubtitleID)` in a single transaction before processing the action.
- **Why it is not recommended**: This introduces high complexity and a high probability of timing race conditions between touch events and playback state teardown.
