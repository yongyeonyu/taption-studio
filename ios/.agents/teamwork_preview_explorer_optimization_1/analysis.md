# Code Analysis & Optimization Plan

This document details the analysis of the Taption iOS codebase to remove unused compiler-warning variables, tune video/audio loading performance configurations for high-tier M1/M2/M4 iPads, and align corresponding unit tests.

---

## 1. Unused Variables Cleanup

### 1.1 `palette` in `SubtitleGlobalCanvasView.swift`
- **Location**: `Taption/UI/Release/SubtitleGlobalCanvasView.swift`, line 106.
- **Problem**: `let palette = editorInterfaceSettings.palette` is defined but never referenced within the drawing method.
- **Target Code Block**:
```swift
        let silenceRect = CGRect(x: rect.minX, y: laneTop, width: rect.width, height: laneHeight)
        let subtitleRect = CGRect(x: rect.minX, y: laneTop + laneHeight + 1, width: rect.width, height: laneHeight)

        let palette = editorInterfaceSettings.palette
        let isWhiteMode = editorInterfaceSettings.whiteModeEnabled
```
- **Proposed Replacement**:
```swift
        let silenceRect = CGRect(x: rect.minX, y: laneTop, width: rect.width, height: laneHeight)
        let subtitleRect = CGRect(x: rect.minX, y: laneTop + laneHeight + 1, width: rect.width, height: laneHeight)

        let isWhiteMode = editorInterfaceSettings.whiteModeEnabled
```

### 1.2 `previousMuted` in `VideoPlayerPanelView.swift`
- **Location**: `Taption/UI/Release/VideoPlayerPanelView.swift`, line 795.
- **Problem**: `let previousMuted = player?.isMuted ?? false` is defined during volume application but never used subsequently.
- **Target Code Block**:
```swift
        let clamped = min(1, max(0, newVolume))
        let previousVolume = player?.volume ?? 0
        let previousMuted = player?.isMuted ?? false

        volume = clamped
```
- **Proposed Replacement**:
```swift
        let clamped = min(1, max(0, newVolume))
        let previousVolume = player?.volume ?? 0

        volume = clamped
```

### 1.3 `bottomBorderExtension` & `isPlaybackWidgetAtTop` in `VideoTimelinePanels.swift`
- **Location**: `Taption/UI/Release/VideoTimelinePanels.swift`, lines 391-394.
- **Problem**: `bottomBorderExtension` is computed but never used. Removing it leaves the local variable `isPlaybackWidgetAtTop` within the `touchWidgetArea` method unused as well, so both should be removed.
- **Target Code Block**:
```swift
        let layout = TimelineTrackpadSurfaceLayout(
            totalSize: CGSize(width: totalWidth, height: trackpadHeight)
        )
        let isPlaybackWidgetAtTop = editorInterfaceSettings.playbackWidgetPosition == .topOfTouchpad
        let bottomBorderExtension = TimelineTrackpadSurfaceLayout.bottomBorderExtension(
            isPlaybackWidgetAtTop: isPlaybackWidgetAtTop
        )
        let voiceSurfaceState = TimelineTrackpadVoiceSurfaceState.resolve(
```
- **Proposed Replacement**:
```swift
        let layout = TimelineTrackpadSurfaceLayout(
            totalSize: CGSize(width: totalWidth, height: trackpadHeight)
        )
        let voiceSurfaceState = TimelineTrackpadVoiceSurfaceState.resolve(
```

---

## 2. High-Tier Performance Profiling Tuning

We maximize performance parameters for `.high` performance tier (M1/M2/M4 iPads) in `DeviceResourceManager.swift` and `VideoPreviewPerformancePolicy.swift`.

### 2.1 `preferredForwardBufferDuration`
- **Location**: `Taption/Core/Common/Utilities/DeviceResourceManager.swift`, lines 185-188.
- **Changes**: Reduce preferred forward buffer duration to `0.0` seconds for instant playback startup.
- **Target Code Block**:
```swift
    private static func preferredForwardBufferDuration(for tier: DevicePerformanceTier) -> TimeInterval {
        switch tier {
        case .high:
            return 0.10
```
- **Proposed Replacement**:
```swift
    private static func preferredForwardBufferDuration(for tier: DevicePerformanceTier) -> TimeInterval {
        switch tier {
        case .high:
            return 0.0
```

### 2.2 `waveformExtractionPointsPerSecond`
- **Location**: `Taption/Core/Common/Utilities/DeviceResourceManager.swift`, lines 218-221.
- **Changes**: Maximize waveform density by increasing extraction points per second to `120`.
- **Target Code Block**:
```swift
    private static func waveformExtractionPointsPerSecond(for tier: DevicePerformanceTier) -> Int {
        switch tier {
        case .high:
            return 96
```
- **Proposed Replacement**:
```swift
    private static func waveformExtractionPointsPerSecond(for tier: DevicePerformanceTier) -> Int {
        switch tier {
        case .high:
            return 120
```

### 2.3 `waveformExtractionFrameStride`
- **Location**: `Taption/Core/Common/Utilities/DeviceResourceManager.swift`, lines 228-232.
- **Changes**: Reduce stride to `1` (reads every single frame).
- **Target Code Block**:
```swift
    private static func waveformExtractionFrameStride(for tier: DevicePerformanceTier) -> Int {
        switch tier {
        case .high:
            return 2
```
- **Proposed Replacement**:
```swift
    private static func waveformExtractionFrameStride(for tier: DevicePerformanceTier) -> Int {
        switch tier {
        case .high:
            return 1
```

### 2.4 `deferredWaveformSpeechRegionLoadDelayNanoseconds`
- **Location**: `Taption/UX/Release/VideoPreviewPerformancePolicy.swift`, lines 21-26.
- **Changes**: Eliminate deferred waveform speech region load delay to `0` nanoseconds.
- **Target Code Block**:
```swift
    static var deferredWaveformSpeechRegionLoadDelayNanoseconds: UInt64 {
        let profile = DeviceResourceManager.currentProfile()
        switch profile.performanceTier {
        case .high:
            return 150_000_000
```
- **Proposed Replacement**:
```swift
    static var deferredWaveformSpeechRegionLoadDelayNanoseconds: UInt64 {
        let profile = DeviceResourceManager.currentProfile()
        switch profile.performanceTier {
        case .high:
            return 0
```

---

## 3. Test Alignment

We must update the assertions in `DeviceResourceManagerTests.swift` to align with the tuned configurations of the `.high` performance tier profile.

- **Location**: `TaptionTests/Core/DeviceResourceManagerTests.swift`, lines 40-48.
- **Target Code Block**:
```swift
        #expect(profile.performanceTier == .high)
        #expect(profile.preferredPreviewMaximumResolution == CGSize(width: 1920, height: 1080))
        #expect(profile.preferredWaveformResolution == .high)
        #expect(profile.preferredForwardBufferDuration == 0.10)
        #expect(profile.deferredMetadataLoadDelayNanoseconds == 0)
        #expect(profile.deferredWaveformLoadDelayNanoseconds == 0)
        #expect(profile.waveformExtractionPointsPerSecond == 96)
        #expect(profile.waveformExtractionFrameStride == 2)
```
- **Proposed Replacement**:
```swift
        #expect(profile.performanceTier == .high)
        #expect(profile.preferredPreviewMaximumResolution == CGSize(width: 1920, height: 1080))
        #expect(profile.preferredWaveformResolution == .high)
        #expect(profile.preferredForwardBufferDuration == 0.0)
        #expect(profile.deferredMetadataLoadDelayNanoseconds == 0)
        #expect(profile.deferredWaveformLoadDelayNanoseconds == 0)
        #expect(profile.waveformExtractionPointsPerSecond == 120)
        #expect(profile.waveformExtractionFrameStride == 1)
```
