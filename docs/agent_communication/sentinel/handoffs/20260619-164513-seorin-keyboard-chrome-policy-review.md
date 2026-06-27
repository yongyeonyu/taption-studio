# Handoff Report: Keyboard Explicit Hide & Timeline Chrome Policy Review
**Role**: 서린 (QA Specialist - Keyboard and Chrome Policy Review)
**Scope**: keyboard explicit hide + timeline chrome active policy
**Date**: 2026-06-19T16:45:13Z

---

## 1. Observation
- **Keyboard Visibility Retention**: Managed across `EditorCanvasView+Keyboard.swift`, `KeyboardNavigationOverlayPolicy.swift`, and `EditorTextInputNavigationController.swift`. Manual/programmatic dismiss uses `dismissActiveSubtitleEditor()`. Scrolling/panning gestures triggers `handleTimelineUserNavigationStarted` which pauses playback but leaves keyboard active.
- **Double Highlight Prevention**: `TimelineChromeActiveSubtitlePolicy.visibleActiveSubtitleID` correctly returns `nil` for playhead active subtitle ID during playback under active editing (`editingSubtitleID != nil`), preventing duplicate active highlights.
- **State Syncing during Playback**: Resuming playback with active edit starts with `preservingSubtitleSelection = true`. Playhead sync does not reassign `selectedSubtitleID` while playing.

---

## 2. Logic Chain
- The double-highlight fix functions as expected because `visibleActiveSubtitleID` is utilized by both `SubtitleSegmentTrackCanvasLayer` and `SegmentTimelineBlockView` to suppress playhead-based active highlighting while editing.
- However, when pausing playback, `setPlaybackActive(false)` instantly sets `preservesSelectedSubtitleDuringPlaybackSync = false`.
- A late time-update event from AVPlayer immediately following pause will call `syncPlaybackActiveSubtitleIfNeeded(currentFrame:)`. Since `preservesSelection` is now `false`, it syncs `selectedSubtitleID` to the pause frame (B) rather than maintaining the edited segment (A).
- The `.onChange(of: selectedSubtitleID)` in `EditorCanvasView.swift` catches this mutation and forces a text focus transfer to B, tearing down A's active edit session.

---

## 3. Caveats & Risks
- **The Pausing Race Condition**: The current implementation of `ContentViewModel+Playback` resets selection preservation too aggressively when `isPlaying` transitions to false, resulting in edit target jumps on pause.
- **Test False Confidence**: Unit test `playbackSyncPreservesEditedSelectionWhileActiveSubtitleMoves` passes because it mocks `isPlaying = true` and `preservesSelectedSubtitleDuringPlaybackSync = true` statically, failing to cover the playback pause state transition.
- **UIKit/View-Layer Coverage Gap**: There are zero unit tests for the complex event handling and `.onChange` focus states in `EditorCanvasView.swift` because SwiftUI/UIKit interactions are excluded from unit tests.
- **Physical Keyboard Resignation Deadlock**: Tapping outside the text editing frame (e.g. on trackpad or video player) is explicitly set to never dismiss editing, which could cause exit issues on iPads with hardware keyboards.

---

## 4. Conclusion
- The duplicate highlight suppression logic is sound, but the playback-state sync exhibits a critical regression where edit focus jumps to the playhead segment on pause. Additionally, the unit test suite yields false confidence by bypass-testing the state transition boundaries.

---

## 5. Verification Method
- **Unit Test Modification**: Add a unit test to `ContentViewModelTests+Edit.swift` that triggers playback active selection preservation, sets `isPlaying = false` (pause), then runs `syncPlaybackActiveSubtitleIfNeeded` to confirm `selectedSubtitleID` does not change.
- **Physical Device QA**: Deploy to connected iPad. Enter edit mode on segment A, start playback, let the playhead move to segment B, pause, and verify that the cursor and edit mode remain stable on segment A.

DEX_REVIEW_READY
