# False-Confidence Risk Review: Keyboard Explicit Hide & Playback Highlight

This document summarizes the false-confidence risks associated with the keyboard explicit hide retention priority and the edit-mode playback duplicate highlight correction plans, focusing on target files and potential runtime discrepancies.

---

## 1. Keyboard Explicit Hide Retention Priority (키보드 숨김 Retention 우선순위)

### Focus Files
- [EditorCanvasView+Keyboard.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/EditorCanvasView+Keyboard.swift)
- [KeyboardNavigationOverlayPolicy.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UX/Release/KeyboardNavigationOverlayPolicy.swift)
- `TextInputNavigationController`

### False-Confidence Risks
- **Asynchronous Notification Races**: UIKit keyboard notifications (willHide/didHide) are asynchronous and volatile. A unit test verifying the hide button logic using synchronous mock notifications might pass, but on a physical iPad, a delayed layout or async call (e.g. `DispatchQueue.main.async` or Swift `Task` delays) can trigger refocusing *after* `consumeExplicitKeyboardHideIfReady` has already cleared the flag, causing the keyboard to reappear.
- **Hardware Keyboard Interaction**: When a hardware keyboard is connected, UIKit hides the software input pane but maintains focus status. If focus policies do not cleanly distinguish between software keyboard hide intent and hardware keyboard focus retention, the explicit hide request might prematurely dismiss the text editing session entirely.
- **Focus Transfer Cooldown Overlap**: If the user taps the hide button *during* an in-flight focus transition, the transition might finish after the hide request has been processed, re-focusing the target text view anyway.

---

## 2. Edit-Mode Playback Duplicate Highlight (재생 중 중복 하이라이트)

### Focus Files
- [SegmentTimelineChromeStyleResolver.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/SegmentTimelineChromeStyleResolver.swift)
- [SubtitleEditorPanelView.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/SubtitleEditorPanelView.swift)

### False-Confidence Risks
- **Loop Playback Selection Desync**: If we suppress updates to `selectedSubtitleID` during active playback, then tapping or choosing a specific segment while the video is playing will fail to visually highlight it. This breaks the expected user interaction of selection during playback.
- **Post-Playback Sync Jump**: If the selected subtitle ID is out of sync with the playhead upon pausing/stopping, the app must perform a delayed sync. If this sync triggers a sudden layout jump or scroll animation right as the video pauses, it creates a jarring visual transition.
- **Pause Focus Jump**: Setting `preservesSelectedSubtitleDuringPlaybackSync = false` immediately when calling `setPlaybackActive(false)` creates a race condition. Residual playback frame updates arriving from the player *after* the pause trigger will overwrite `selectedSubtitleID` with the playhead segment (since the preservation flag is already false). The `.onChange(of: selectedSubtitleID)` observer in `EditorCanvasView.swift` treats this as a navigation focus shift, causing the active edit session to change or terminate.
- **Hardware Keyboard Exit Deadlock**: Viewport gestures and trackpad touches stop playback but retain text editor focus. On iPads with hardware keyboards, there is no onscreen dismiss button. Since dragging or timeline interaction doesn't dismiss text focus, hardware keyboard users can easily get stuck in editing mode with no clear visual exit path, unless they tap a specific blank area or press the ESC key.
- **Active vs. Selected Visual Confusion**: If we unify `activeSubtitleID` and `selectedSubtitleID` styling in the style resolver to avoid duplicate highlights, the user may no longer be able to distinguish between the segment currently under the playhead (which updates continuously) and the segment currently focused for text editing, reducing interaction clarity.
