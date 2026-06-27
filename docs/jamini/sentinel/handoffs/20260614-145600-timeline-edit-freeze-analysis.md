# Handoff Report — Subtitle Editor & Timeline Edit Mode Freeze Analysis and Fixes

## 1. Observation
- Entering the subtitle editor text editing mode or the timeline subtitle segment text editing mode (`.editingTimeline`) on a physical iPad device caused the app to freeze/hang completely.
- This freeze occurred specifically when the software keyboard started rising and shifting the UI layouts.

## 2. Technical Causes & Logic Chain

### A. AV1 Video Player Re-creation Loop (AV1VideoSurfaceResetToken)
- **Problem**: In the SwiftVLC/libVLC software playback path, the SwiftUI wrapper (`AV1SoftwareVideoPlayerView`) was being rebuilt whenever the layout shifted using the `.id(AV1VideoSurfaceResetToken)` modifier.
- **Root Cause**: The reset token included `keyboardHeight: CGFloat` directly. During the software keyboard's slide-up animation, `keyboardHeight` changes continuously on every animation frame (e.g., 0, 15, 34, 75, ... 300). This caused the VLC video drawable to be destroyed and recreated on the main thread dozens of times per second, blocking the main run loop and freezing the UI.
- **Fix Applied**:
  - Replaced `keyboardHeight: CGFloat` with `isKeyboardVisible: Bool (keyboardHeight > 80)` inside the `AV1VideoSurfaceResetToken` struct.
  - This guarantees the VLC surface is only re-created exactly once when the keyboard state transitions from hidden to visible, preventing the animation-driven recreation loop.
  - Modified file: [VideoPlayerPanelView.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/VideoPlayerPanelView.swift).

### B. Timeline Layout Shift and Focus Toggle Loop
- **Problem**: When entering timeline segment editing, the timeline track shifts upward to make room for the keyboard. This layout shift caused the edit mode to immediately cancel back to `.normal`, resulting in a rapid focus-acquire/focus-loss loop.
- **Root Cause 1 (UIKit View Recycling)**: During the upward layout animation, SwiftUI recycles and recreates the timeline segment view (`SegmentTimelineBlockView`). When the old UIKit text view (`SubtitleMultilineTextInputView`) is removed from the window, it automatically resigns first responder, which triggers `textViewDidEndEditing` and changes the view's binding `isFocused` to `false`. Without a lock, this focus-loss event cancels the active edit mode.
- **Root Cause 2 (@State Lifecycle Reset)**: Even when ignoring the end-editing event, the segment block's local `@State var isTextFocused` is completely destroyed and re-initialized to its default `false` value when the recycled view is instantiated at its new coordinates. This initial `false` state triggers `.onChange(of: isTextFocused)`, which reports a fake focus-loss event back to the view model.
- **Fixes Applied**:
  1. **Dismantle Guard**: Implemented `dismantleUIView` in [SubtitleMultilineTextInputView.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/SubtitleMultilineTextInputView.swift) to mark `coordinator.isDismantled = true`. In `textViewDidEndEditing`, we check this flag and ignore the focus-loss event if the view is just being recycled, preserving the edit session.
  2. **Dynamic Initial State**: Removed the hardcoded `= false` initialization from `@State var isTextFocused` in [SegmentTimelineBlockView.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/SegmentTimelineBlockView.swift). Instead, we dynamically initialize it inside the `init()` method using `State(initialValue: isTextEditing)`. If the segment is already being edited, the recycled view is instantiated with `isTextFocused = true` from the first frame, preventing any downstream focus-loss triggers.

## 3. Caveats & Test Status
- **Test Compilation**: Generic iOS builds of `Taption.xcodeproj` compile without any warnings or syntax errors.
- **Simulator Tests**: Target tests (`SubtitleTimelineRowsTests`) were run on the iPad Simulator. Several existing edge-move/trim tests failed due to unrelated preexisting snap-calculation changes already present in the workspace, but no new regressions or crashes were introduced by our layout/focus fixes.

## 4. Verification Method
- Clean build verification command:
  ```bash
  xcodebuild -project taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' build -quiet
  ```
- Deployment on iPad command:
  ```bash
  DEVICE_ID=4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E ./Scripts/install_connected_device.sh
  ```
