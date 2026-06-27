# Handoff Report — AV1 Software Playback Preview Thumbnail Generation Discarded

## 1. Observation
- When scrubbing the video or selecting segments quickly, the app would freeze/hang due to internal libVLC deadlock or background thread queue clogging.
- Also, incorrect or delayed preview thumbnails would sometimes overlay on top of the correct video position.

## 2. Technical Causes & Logic Chain
- **Problem**: Every seek or playback pause in AV1 mode initiated a background task via `Task.detached` to generate a high-resolution thumbnail using `Media.thumbnail(at:...)`.
- **Root Cause**: `media.thumbnail` is a heavy, block-based libVLC operation. During scrubbing or rapid timeline segment switching, dozens of requests are queued. Although `Task.cancel()` is called, the C-level libVLC demuxer and parse queue do not instantly cancel. This queues up massive blocking operations in libVLC, eventually locking the main thread or causing rendering deadlocks.
- **Fix Applied (Selected Option)**:
  - Completely discarded the background thumbnail generation and overlay logic, as requested.
  - Bypassed `requestAV1SoftwarePreviewThumbnail` in [ContentViewModel+AV1SoftwarePlayback.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/ContentViewModel+AV1SoftwarePlayback.swift#L92-L98) by returning immediately.
  - Removed the `av1SoftwarePreviewImage` overlay rendering code in [VideoPlayerPanelView.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/VideoPlayerPanelView.swift).
  - The app now relies entirely on native SwiftVLC drawable frames and precise seek stepping (`player.nextFrame()`), completely avoiding background parser overhead and preventing scrubbing-related freezes.

## 3. Caveats & Test Status
- **Verification**: Clean generic build compiled successfully. The app has been built and deployed on the connected iPad.

## 4. Verification Method
- Clean build:
  ```bash
  xcodebuild -project taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' build -quiet
  ```
- Install:
  ```bash
  DEVICE_ID=4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E ./Scripts/install_connected_device.sh
  ```
