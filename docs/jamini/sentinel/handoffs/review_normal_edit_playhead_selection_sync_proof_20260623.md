# DEX_REVIEW_READY: Normal/Edit Playhead Selection Sync QA Review (2026-06-23)

This document provides a QA and interaction clarity review for optimize.md Phase 7 ('normal/edit playhead selection sync'). It identifies the smallest missing regression proof when entering text edit mode from a highlighted subtitle in normal mode, exposes a critical playback seek-jump seam, and suggests focused unit tests.

---

## 🔍 The Seam: Playhead Jumping on Edit-Mode Entry

When in normal mode and the playhead is currently playing/paused in the middle of a subtitle (e.g. at 4.5s in a 4.0s–5.0s segment), double-tapping or selecting the segment triggers text editing via `beginSubtitleTextEditingCommon`.

Within `EditorCanvasView+Keyboard.swift`:
```swift
if syncPlayback {
    onSelectSubtitleWithPlayhead(segmentID, nil) // preferredFrame is nil!
}
```
This routes to `selectSubtitleAndSyncPlayback` in `ContentViewModel+SubtitleEdit.swift`:
```swift
let targetFrame = preferredFrame.map { ... } ?? segmentRange.lowerBound
...
seek(toFrame: targetFrame, exact: true, clearsSelection: false)
```
Because `preferredFrame` is passed as `nil`, the playhead is **force-seeked to the segment's lowerBound (start frame)**. This causes the playhead to suddenly jump backward when editing a highlighted segment, disrupting the editor workflow.

---

## ⚠️ Smallest Missing Regression Proof

To prevent this seek-jump regressing the editor flow, we require a focused unit test that asserts **playhead position preservation** when entering edit mode on an already-active segment.

### Proposed Test: `testEnteringEditModeOnHighlightedSubtitlePreservesCurrentPlayheadFrame`
* **Setup**:
  - Subtitle segment spans frame `120` to `150`.
  - Set `videoState.currentFrame = 135` (middle of segment) in normal mode.
  - Active/selected subtitle ID matches the segment.
* **Execution**:
  - Invoke `beginSubtitleTextEditingCommon` (or mock the edit transition with `selectSubtitleAndSyncPlayback` using the current frame as context).
* **Assertion**:
  - The playhead frame must **remain at 135**, not reset to `120`.
  - `selectedSubtitleID` and `editingSubtitleID` must both lock to the target segment ID.

---

## 📂 Concrete Owner Files & Code Fix Seam

1. **`ios/Taption/UI/Release/EditorCanvasView+Keyboard.swift`**:
   - Change line 855:
     ```swift
     if syncPlayback {
         let currentFrame = context.videoState.currentFrame
         let range = FrameClockSync.segmentFrameRange(for: segment, fps: fps)
         let preferredFrame = range.contains(currentFrame) ? currentFrame : nil
         onSelectSubtitleWithPlayhead(segmentID, preferredFrame)
     }
     ```
     This bypasses the lowerBound reset if the playhead is already within the subtitle bounds.
2. **`ios/TaptionTests/UI/ContentViewModelTests+Edit.swift`**:
   - Implement `testEnteringEditModeOnHighlightedSubtitlePreservesCurrentPlayheadFrame` to guard this seam.

---

## 🧪 Verification Matrix & Proof

* **Current Status**: Structural analysis only. No changes were committed to preserve the dirty worktree.
* **Verification Command**:
  ```bash
  xcodebuild test -project ios/taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/ContentViewModelTests -quiet
  ```
