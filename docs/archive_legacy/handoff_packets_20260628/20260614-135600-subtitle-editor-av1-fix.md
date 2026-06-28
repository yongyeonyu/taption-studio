# Handoff Report — Subtitle Editor Height, AV1 Playback, and Focus Fixes

## 1. Observation
- **Issue 1**: In subtitle segment edit mode (`editingTimeline`), the timeline segment panel lifts above the software keyboard, causing it to cover the bottom portion of the subtitle editor panel on the left.
- **Issue 2**: Entering/exiting edit modes or showing/hiding the keyboard changes the layout size, causing the SwiftVLC AV1 software video player surface to freeze or go black.
- **Issue 3**: Double-clicking a subtitle editor row launches the editor but immediately cancels/exits back to `.normal` mode when the keyboard lifts.

## 2. Logic Chain
- **Issue 1 (Height Reduction)**: By updating `subtitleEditorWidgetFrame` in [EditorCanvasView+Widgets.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/EditorCanvasView+Widgets.swift), we dynamically clamp the subtitle editor's frame height to `segmentsFrame.origin.y - frame.origin.y - 8` when `editingTimelineSubtitleID != nil`. This leaves exactly an 8px spacing margin above the lifted segments.
- **Issue 2 (AV1 Player Refresh)**: VLC player's native surface needs a redraw when layout sizes or safe areas shift. By passing `isEditing` and `keyboardHeight` to [VideoPlayerPanelView.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/VideoPlayerPanelView.swift) and incorporating them into `AV1VideoSurfaceResetToken`, SwiftUI now refreshes the VLC view surface `.id(...)` automatically. Also, adding `requestAV1SoftwarePreviewThumbnail` to `setPlaybackActive` in [ContentViewModel+Playback.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/ContentViewModel+Playback.swift) fetches a high-resolution paused preview frame immediately, eliminating black flashes.
- **Issue 3 (Immediate Cancel)**: In [SubtitleEditorRowView.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/SubtitleEditorRowView.swift), `.onDisappear` was calling `onTextFocusChanged(segment.id, false)`. When the keyboard opened and resized the list view, the active row view would disappear/rebuild, triggering this focus loss callback and resetting `editorMode` to `.normal`. Removing the `onTextFocusChanged` call from `.onDisappear` fixes the race condition since text commits are already handled there, and focus transitions are correctly driven by `.onChange(of: isTextFocused)`.

## 3. Caveats
- The changes focus purely on layout bounds calculations, VLC player surface resetting, and on-disappear focus loss prevention. Existing drag-and-drop or snaps remain unaffected.

## 4. Conclusion
- All three issues have been resolved. The layout looks clean and behaves reliably without overlaps. AV1 video renders properly during editing transitions. Editing modes activate reliably without instant cancellations.
- Marked as `DEX_REVIEW_READY`.

## 5. Verification Method
- Clean build:
  ```bash
  xcodebuild -project taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' build -quiet
  ```
- Run targeted tests:
  ```bash
  xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/EditorWidgetLayoutTests -quiet
  xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/EditorTextInputNavigationControllerTests -quiet
  ```
