# DEX_REVIEW_READY

**Role**: 서린 (QA Specialist - Log Analyst)
**Scope**: Edit-Mode Scrubbing and Navigation-Focus Regression Review
**Log Coordinates**: `/Users/u_mo_c/Documents/taption/ios/Reports/Automation/20260620-021512-4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E-input.jsonl` (Focusing on events from line 14603 to 15531, especially lines 15421 to 15440)

---

## 1. Timeline Log Sequence (Focus Drop Regression)

From the latest device automation input log, the regression sequence unfolds as follows:
- **Line 15421**: User triggers the trackpad special action `edit_next` to navigate down.
- **Line 15422**: `selected_subtitle_change` fires. Selection moves from segment index 6 (`043E6C24-F65A-4DAF-979F-95AD72D915D2`) to segment index 7 (`52E7A4B4-75EC-4BB1-A32A-78207BCFA2FE`, bounds `247...289`). Playhead seeks to frame `247`.
- **Lines 15434–15438**: Focus is requested and successfully acquired on segment 7. Text view is registered, keyboard is shown (`keyboard_height: 498`), and focus state is marked as `focused`.
- **Line 15440**: An asynchronous player update reports `video_current_frame` as `289` (the end boundary of segment 7 and the start of gap segment `ED6E135A-AAE5-4CAA-84A8-6874FA062BA6`). `selected_subtitle_change` fires, setting `new_selected_subtitle_id: ""` (clearing `selectedSubtitleID`) and updating `active_subtitle_id` to the gap segment. Focus is dropped, editor is dismantled, and keyboard hides.

---

## 2. Technical Diagnosis & Root Cause

1. **The Core Seam**: In [ContentViewModel+SubtitleEdit.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/ContentViewModel+SubtitleEdit.swift#L224-L255), the navigation action calls:
   ```swift
   seek(toFrame: targetFrame, exact: true, clearsSelection: false)
   ```
   This does not specify `preservesSubtitleSelection`, letting it default to `false`.
2. **Initial Sync & Premature Disarming**: Inside `seek` in [ContentViewModel+Playback.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/ContentViewModel+Playback.swift#L414-L438), it calls:
   ```swift
   _ = syncPlaybackActiveSubtitleIfNeeded(
       currentFrame: targetState.currentFrame, // targetState.currentFrame is 247
       preservesSelectionOverride: preservesSubtitleSelection // false
   )
   ```
   Because `preservesSelection` resolves to `false`, it evaluates `selectionIDForPlaybackSync(nextID: segment7, currentFrame: 247)`.
   Since `videoState.currentFrame` and `currentFrame` are both `247` (falling within the expected range), the override condition `playbackReachedOverride && viewModelStateAlreadyReachedOverride` is satisfied. It immediately sets `pendingPlaybackSelectionOverride = nil` (disarming the selection lock).
3. **Boundary Focus Drop**: Immediately after, AVPlayer reports a time sync callback at the end boundary (frame `289`). `syncPlaybackActiveSubtitleIfNeeded(currentFrame: 289)` is called. Since the override is already disarmed, the sync falls back to the segment at frame 289 (which is the gap segment). Thus, it clears `selectedSubtitleID`, triggering `.onChange(of: selectedSubtitleID)` in `EditorCanvasView.swift`, dismantling the text editor, and dropping focus.

---

## 3. Proposed Recommendation (Patch Point)

Update `selectSubtitleAndSyncPlayback` in [ContentViewModel+SubtitleEdit.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/ContentViewModel+SubtitleEdit.swift#L241) to pass `preservesSubtitleSelection: true`:

```diff
-        seek(toFrame: targetFrame, exact: true, clearsSelection: false)
+        seek(toFrame: targetFrame, exact: true, clearsSelection: false, preservesSubtitleSelection: true)
```

### Why this fixes the issue:
By passing `preservesSubtitleSelection: true`, the initial sync inside `seek` will set `preservesSelection = true`. This prevents `selectionIDForPlaybackSync` from being called, keeping `pendingPlaybackSelectionOverride` armed.
When the subsequent asynchronous time observer updates arrive (such as at boundary frame `289`), they will see the override is still active and retain the selection on segment 7 instead of resolving it to the gap segment.

---

## 4. Cheapest Proof

This can be verified by extending unit tests in [ContentViewModelTests+Edit.swift](file:///Users/u_mo_c/Documents/taption/ios/TaptionTests/UI/ContentViewModelTests+Edit.swift) to simulate boundary frame seeks during selection and verify that subsequent boundary updates do not drop the selection.
