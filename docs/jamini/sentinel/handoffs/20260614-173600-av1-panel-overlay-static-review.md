# Handoff Report — AV1 Video Panel Overlay Static Fix

## 1. Observation
- When loading an AV1 video, entering or exiting the subtitle segment edit mode or subtitle editor text edit mode caused the video surface to freeze or go black, and it did not recover even after exiting editing.
- Rebuilding the view with `.id` had been disabled by setting `.id(ObjectIdentifier(av1SoftwarePlayer))`, but the black screen bug persisted.

## 2. Technical Causes & Logic Chain
- **Problem**: Inside [VideoPlayerPanelView.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/VideoPlayerPanelView.swift), the touch-dismiss interception overlay `VideoWidgetEditingDismissOverlay` was conditionally rendered using `if shouldInterceptEditingDismiss`.
- **Root Cause**: When switching edit modes, `shouldInterceptEditingDismiss` toggles, causing the ZStack to change its child hierarchy. This structure change forces SwiftUI to reconstruct the view hierarchy and re-parent the `AV1SoftwareVideoPlayerView`. Since the SwiftVLC player is in a paused state, re-associating the video view's drawable with libVLC results in a black surface until a new frame is decoded.
- **Fix Applied**:
  - Replaced the conditional rendering `if shouldInterceptEditingDismiss` with a static declaration of `VideoWidgetEditingDismissOverlay`.
  - Used `.opacity(shouldInterceptEditingDismiss ? 1.0 : 0.0)` and `.allowsHitTesting(shouldInterceptEditingDismiss)` to toggle visibility and interaction dynamically without changing the ZStack hierarchy.
  - This keeps the UIKit video view safely mounted and bound to the libVLC instance at all times during layout and mode transitions, preventing rendering dropouts.

## 3. Caveats & Test Status
- **Verification**: Clean generic build succeeded. The app has been built and installed on the connected iPad.

## 4. Verification Method
- Clean build:
  ```bash
  xcodebuild -project taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' build -quiet
  ```
- Install:
  ```bash
  DEVICE_ID=4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E ./Scripts/install_connected_device.sh
  ```
