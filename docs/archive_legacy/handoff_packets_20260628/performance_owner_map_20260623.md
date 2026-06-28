# DEX_REVIEW_READY: Timeline & Playback Performance Owner Map (2026-06-23)

This document maps out the current timeline and playback performance bottlenecks in the Taption app. It categorizes optimizations into **Applied (적용됨)** and **Pending (미적용/과도기)** items based on the requested focal points, mapping each to its respective owner files.

---

## 📊 Summary of Optimization Items (8 Items)

| # | Optimization Target / Feature | Status | Primary Owner File | Focus Areas / Bottlenecks |
|---|--------------------------------|--------|---------------------|---------------------------|
| 1 | **Playback Render Clock Isolation** | **Applied (적용됨)** | [TimelineViewportCanvas.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/TimelineViewportCanvas.swift) | CADisplayLink isolated time interpolation & GPU translation |
| 2 | **AVPlayer Observer Cadence & Settle** | **Applied (적용됨)** | [ContentViewModel.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/ContentViewModel.swift) | Low-frequency player observer (1/10s-1/30s) & Snap-back prevention |
| 3 | **AVPlayer Layer Preview & Transcode** | **Applied (적용됨)** | [LightweightVideoPlayerView.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/LightweightVideoPlayerView.swift) | Low-level AVPlayerLayer surface preview to avoid AVKit Q placeholder |
| 4 | **Scrub Seeking & Gesture Coalescing** | **Applied (적용됨)** | [TimelineScrubSeekCoalescer.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UX/Release/TimelineScrubSeekCoalescer.swift) | Dynamic seeking FPS cap & coalesced touch phase grouping |
| 5 | **Waveform Columns Caching** | **Applied (적용됨)** | [DetailedWaveformView.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/DetailedWaveformView.swift) | Memoization of computed columns during scrolling |
| 6 | **VAD Speech Ranges Snapping Caching** | **Pending (미적용)** | [DetailedWaveformView.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/DetailedWaveformView.swift) | Redundant per-frame execution of snappedAndMergedSpeechRanges |
| 7 | **On-Demand Handles & Chrome Overlays** | **Pending (미적용)** | [SubtitleFrameTrackView.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/SubtitleFrameTrackView.swift) | Dynamic mounting of arrows/diamonds (currently disabled by default) |
| 8 | **QuartzCore (CALayer) / Metal Backend** | **Pending (미적용)** | [TimelineLayerSurfaceView.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/TimelineLayerSurfaceView.swift) | CoreAnimation shape drawing & Metal rendering pipeline (default is SwiftUI) |

---

## 🔍 Detailed Analysis of Applied Items (적용 완료)

### 1. Playback Render Clock Isolation
- **Owner File**: [TimelineViewportCanvas.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/TimelineViewportCanvas.swift)
- **Mechanism**: The display-link observer ticks inside `TimelinePlaybackRenderClock`. By separating `@Published interpolatedTime` from the main viewport state model, it blocks `@Published` updates from invalidating the entire SwiftUI view hierarchy. The timeline content is translated on the GPU via `.transformEffect(CGAffineTransform(translationX: contentOffsetX, y: 0))`.

### 2. AVPlayer Observer Cadence & Settle
- **Owner Files**:
  - [ContentViewModel.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/ContentViewModel.swift)
  - [TimelineViewportCanvas.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/TimelineViewportCanvas.swift)
- **Mechanism**: The periodic time observer on `AVPlayer` runs at a lower cadence (1/10s to 1/30s) to avoid constant state publication. ProMotion 120Hz smoothness is instead synthesized by display link interpolation. When playback stops or is interrupted, the final interpolated time is committed synchronously back to the main thread's `viewportState` to avoid a coordinate "snap-back".

### 3. AVPlayer Layer Preview & Transcode Pipeline
- **Owner Files**:
  - [LightweightVideoPlayerView.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/LightweightVideoPlayerView.swift)
  - [VideoPlaybackCodecRegistration.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/Core/Release/Media/VideoPlaybackCodecRegistration.swift)
- **Mechanism**: Direct preview is handled by low-level `AVPlayerLayer` (wrapping `LightweightVideoPlayerView`) instead of AVKit's `AVPlayerViewController` to prevent the "Q" placeholder on unsupported AV1 assets. Direct AV1 software decode is intentionally deactivated because AV1 files are now transcoded to standard HEVC on-demand before loading into the editor.

### 4. Scrub Seeking & Gesture Coalescing
- **Owner Files**:
  - [TimelineScrubSeekCoalescer.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UX/Release/TimelineScrubSeekCoalescer.swift)
  - [TimelineViewportCanvas.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/TimelineViewportCanvas.swift)
- **Mechanism**: Throttles raw scrub coordinates. The seek rate is dynamically capped (e.g. 30 FPS down to 6 FPS for very long videos) to prevent AVPlayer queue choking. Interactive drag actions coalesc touch coordinates inside `coalescedTouches(for:)` to group multiple touch signals.

### 5. Waveform Columns Caching
- **Owner File**: [DetailedWaveformView.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/DetailedWaveformView.swift)
- **Mechanism**: `DetailedWaveformColumnMemo` caches the peak-resolution columns based on visible ranges, source identifiers, and width settings. It skips redundant rendering queries when the timeline is idle or scrolling incrementally.

---

## 🔍 Detailed Analysis of Pending/Deactivated Items (미적용/과도기)

### 6. VAD Speech Ranges Snapping Caching (Performance Leak)
- **Owner File**: [DetailedWaveformView.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/DetailedWaveformView.swift)
- **Bottleneck**: Inside the rendering pass of `DetailedWaveformView`, `WaveformSpeechOverlayLayout.snappedAndMergedSpeechRanges` is called synchronously on every single frame refresh. Since the speech range markers are static arrays, doing frame conversions and sorted-merging operations every tick is wasted CPU cycle.
- **Improvement Plan**: Store the pre-processed `snappedAndMergedSpeechRanges` when the waveform data cache is loaded or speech models are resolved, and feed the pre-calculated array directly into the drawing methods.

### 7. On-Demand Handles & Chrome Overlays
- **Owner Files**:
  - [SubtitleFrameTrackView.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/SubtitleFrameTrackView.swift)
  - [TimelineRenderPerformanceTuning.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/Core/Common/Utilities/TimelineRenderPerformanceTuning.swift)
- **Bottleneck**: When `usesOnDemandTimelineHandleMounting` is `false`, SwiftUI renders drag diamond & arrow handles for every single visible segment, creating a dense view tree. This forces SwiftUI to execute recursive layout passes and hit-testing searches on the main thread when user inputs (or Apple Pencil) are detected.
- **Improvement Plan**: Verify the edge-case transitions (e.g. adjacent boundary selections) and enable `usesOnDemandTimelineHandleMounting = true` by default. This will dynamically load handles only for the selected segments and their direct neighbors, reducing the active view count by over 80%.

### 8. Core Animation (CALayer) & Metal GPU Rendering Backend
- **Owner Files**:
  - [TimelineLayerSurfaceView.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/TimelineLayerSurfaceView.swift)
  - [TimelineMetalSurfaceView.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/TimelineMetalSurfaceView.swift)
- **Bottleneck**: The default drawing backend is currently set to `.swiftui`. In timelines with dense subtitles, SwiftUI nodes trigger heavy invalidation logic.
- **Improvement Plan**: Transition to the QuartzCore CALayer drawing backend (`.layer`). It manages segments as `CAShapeLayer` objects, enabling smooth ProMotion scrolling driven by GPU transforms without triggering CPU rasterization or SwiftUI hit-testing passes.

---

## 덱스 확인 포인트 (Verification Guide)
- **VAD Caching Validation**: Measure the CPU utilization during timeline scrubbing with and without the proposed pre-computed VAD ranges patch.
- **On-Demand Handles Verification**: Confirm that switching `usesOnDemandTimelineHandleMounting` to `true` does not cause diamond handle flickering or selection drops during fast taps on adjacent segments.
- **CALayer Performance Test**: Run the app with `AISS_TIMELINE_RENDER_BACKEND = layer` and verify if touch response latency (Hitch) decreases under multi-track conditions.
