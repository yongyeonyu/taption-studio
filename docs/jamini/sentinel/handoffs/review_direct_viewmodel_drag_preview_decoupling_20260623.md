# DEX_REVIEW_READY: ContentViewModel Subtitle Drag Preview Decoupling Design (2026-06-23)

This document outlines the architectural review and design for Phase 7: Decoupling direct `ContentViewModel` drag updates to be render-preview-only. The design is gated behind a feature flag, preserving all existing snap, merge, overwrite, and undo registration behaviors.

---

## 🔍 The Bottleneck: Direct Source-of-Truth Mutations
Currently, inside `ContentViewModel+SubtitleDrag.swift`, the active dragging update helpers (`updateSubtitleSegmentMove`, `updateSubtitleSelectionMove`, and `updateSubtitleBoundaryDrag`) mutate the `@Published var subtitles` array directly on every drag event:
```swift
let rows = movedSubtitleRows(...) // or adjustedSubtitleRows(...)
subtitles = rows // Triggers global SwiftUI view invalidation
```
- **Consequence**: Modifying the main `subtitles` array during a drag triggers full SwiftUI rendering passes, forcing the subtitle text editor list, ruler, and export pipelines to redraw on every drag frame. This causes UI lag and potential keyboard focus resets in edit mode.

---

## 🛠 Proposed Safe Decoupling Design

### 1. Feature Flag Integration
Add a new flag inside `TimelineRenderPerformanceTuning.swift` to toggle this behavior:
```swift
nonisolated static var decouplesSubtitleDragPreview: Bool {
    boolValue(name: "AISS_DECOUPLE_DRAG_PREVIEW", defaultValue: false)
}
```
This guarantees that if the flag is `false`, the legacy behavior remains completely untouched.

### 2. Isolated Preview State (`dragPreviewSubtitles`)
Introduce a dedicated preview array in `ContentViewModel.swift`:
```swift
@Published var dragPreviewSubtitles: [SubtitleSegment]? = nil
```
Modify `timelineSourceSubtitles()` to prioritize this preview-only state during active dragging:
```swift
private func timelineSourceSubtitles() -> [SubtitleSegment] {
    let base = dragPreviewSubtitles ?? subtitles
    return base.isEmpty && previewMode ? SubtitleSegment.examples : base
}
```
Since the timeline views render using `timelineSubtitles` (which derives from `timelineSourceSubtitles()`), the timeline will display the dragged state. Crucially, the main `subtitles` publisher does **not** fire, isolating the drag rendering workload.

### 3. Update Helpers Refactoring
Refactor the three active drag update helpers to write to `dragPreviewSubtitles` instead of `subtitles` when the flag is enabled:
- **`updateSubtitleSegmentMove`**:
  ```swift
  let rows = movedSubtitleRows(...)
  if decouplesSubtitleDragPreview {
      dragPreviewSubtitles = rows
  } else {
      subtitles = rows
  }
  selectedSubtitleID = segmentID
  ```
- **`updateSubtitleSelectionMove`**:
  ```swift
  let rows = movedSubtitleRows(...)
  if decouplesSubtitleDragPreview {
      dragPreviewSubtitles = rows
  } else {
      subtitles = rows
  }
  selectedSubtitleID = selection.anchorSegmentID
  ```
- **`updateSubtitleBoundaryDrag`**:
  ```swift
  let rows = adjustedSubtitleRows(...)
  if decouplesSubtitleDragPreview {
      dragPreviewSubtitles = rows
  } else {
      subtitles = rows
  }
  selectedSubtitleID = segmentID
  ```

### 4. Finish / Cancel Decoupling & Undo Registration
When the drag ends or cancels, we clean up the preview state and commit the final state to the source of truth, registering undo actions based on the original pre-drag state captured in `originalSubtitles`:
- **For Finish (`finishSubtitleSegmentMove`, `finishSubtitleSelectionMove`, `finishSubtitleBoundaryDrag`)**:
  ```swift
  if decouplesSubtitleDragPreview {
      dragPreviewSubtitles = nil
  }
  timelineDragSession = nil
  lastSubtitleDragModelPreviewSignature = nil
  selectedSubtitleID = segmentID

  guard rows != before else {
      subtitles = before
      return
  }
  subtitles = rows // Commit to the source of truth
  registerSubtitleEdit(before: before) // Safely registers undo history using captured original state
  ```
- **For Cancel (`cancelSubtitleBoundaryDrag`)**:
  ```swift
  if decouplesSubtitleDragPreview {
      dragPreviewSubtitles = nil
  }
  timelineDragSession = nil
  lastSubtitleDragModelPreviewSignature = nil
  ```
  Since `subtitles` was never mutated during the drag, the timeline immediately reverts to the pre-drag state.

---

## ⚠️ Regression Analysis

### 1. Snap, Merge, and Overwrite Behavior
- **Analysis**: The mathematical calculation of drag adjustments (`adjustedSubtitleRows`, `movedSubtitleRows`) reads the original state from the session's static `originalSubtitles` (retrieved via `subtitleBoundaryDragSource`).
- **Verdict**: Completely safe. The snapping/merging arithmetic is pure and does not depend on whether the intermediate previews are held in `subtitles` or `dragPreviewSubtitles`.

### 2. Normal & Edit Mode Sync
- **Analysis**: In edit mode, the editor focuses on a specific `segmentID`. Keeping `subtitles` untouched during dragging prevents SwiftUI from rebuilding the text input views.
- **Verdict**: Safely preserved. Once the drag finishes, the final state is committed to `subtitles`, re-syncing the timeline and the text editor.

---

## 덱스 확인 포인트 (Verification Guide)
- **Compile Verification**: Verify that the project compiles with the new `@Published var dragPreviewSubtitles` variable.
- **Undo/Redo Verification**: Perform a drag boundary adjustment, verify that undo/redo works correctly, and check that the edit history captures the correct original state.
- **Flicker check**: Verify that there is no visual flicker in the timeline when transitioning from `dragPreviewSubtitles` to the final committed `subtitles` array on drag completion.
