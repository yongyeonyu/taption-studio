DEX_REVIEW_READY
# Handoff Report — 13-inch Metal Playback Metric Regression & Invalidation Churn Review

## 1. Context & Objective
- **Role**: 한결 (Architecture, state ownership, and performance specialist)
- **Scope**: 13-inch Metal playback metric regression after hard-unmounting boundary handles
- **Problem**: Following the hard-unmounting of SwiftUI handles, the 60s Metal-only scrubbing test on a 13-inch simulator regressed to **CPU p95 70.7%**, **frame_drop_p95 20.55ms**, and **12 drops**. We need to identify the root cause, propose 3 safe patches, and analyze false-confidence risks without modifying code.

---

## 2. Root Cause Analysis: SwiftUI Invalidation Churn
Although we stripped SwiftUI view trees (`DiamondHandleView` / `SubtitleBoundaryArrowHandleView`) to reduce drawing overhead, CPU p95 climbed to 70.7%. This indicates **SwiftUI Invalidation Churn**:
1. **ZStack Layout Mutation Costs**: Unmounting views via conditional logic (`if !rendersBoundaryHandleChromeInMetal`) forces SwiftUI to structurally mutate its ZStack layout tree. If the backend state/flags change even slightly during playback, SwiftUI reconstructs large portions of `SubtitleFrameTrackView`, consuming high CPU cycles.
2. **Diagnostics Redraw Invalidation**: `TimelineRenderDiagnosticsView` remains mounted in SwiftUI (even if sized `0x0`). Every time the playhead ticks, the diagnostics packet changes, causing the SwiftUI ZStack to redraw the entire track view.
3. **Heavy Packet Invalidation**: `TimelineRenderPacket` rebuilds its primitive vertex arrays on every tick. The M4 13-inch simulator processes a larger canvas, making the vertex assembly step increasingly expensive.

---

## 3. Proposed Safe & Smallest Patches

### Patch 1: Playhead-Only vs. Structure Invalidation Split (Packet Signature Caching)
Avoid rebuilds when only the playhead ticks. Cache the logical layout signature (subtitles structure, boundary IDs) inside `TimelineRenderPacket`. If only `currentFrame` changes, bypass vertex array reconstruction for static geometries (segments, strokes, arrows).
```swift
// Proposed logic within replaceVertices:
guard packet.structureSignature != lastStructureSignature || size != lastBoundsSize else {
    // Only update playhead vertices in place, skip rebuilding segment/polygon vertices
    updatePlayheadVerticesOnly(for: packet, in: &vertices)
    return
}
```

### Patch 2: Compile-Time Hard Stripping of `TimelineRenderDiagnosticsView`
Instead of using runtime flags, strip `TimelineRenderDiagnosticsView` at compile time for release/performance testing builds via `#if DEBUG` compiler directives. This eliminates diagnostics-driven invalidation.
```swift
#if DEBUG
if TimelineRenderPerformanceTuning.usesTimelineRenderDiagnosticsLogging {
    TimelineRenderDiagnosticsView(packet: renderPacket)
        .frame(width: 0, height: 0)
}
#endif
```

### Patch 3: Throttle High-Frequency Content Width updates
`SubtitleFrameTrackView` scales its content width dynamically based on zoom. The overlay view constraints recalculate on every minor sub-pixel width change.
- **Patch**: Apply a rounding threshold (e.g., `floor(contentWidth)`) to prevent high-frequency layout invalidations from triggering `layoutSubviews` in `TimelineInputOverlayView`.

---

## 4. False-Confidence & Simulator-Only Risks

### Risk A: Player-Disabled UI Tests (The Decoder-Free Mask)
- **Pitfall**: Performance metrics are gathered in UI tests with `AISS_DISABLE_PLAYER_FOR_UI_TESTS=1` (disabling AVPlayer rendering).
- **Risk**: This isolates SwiftUI/Metal CPU from AVKit video decoder threads. On a physical device, decoding high-resolution video consumes substantial GPU/CPU resources, triggering thread-contention micro-hitches. Evaluating performance solely on decoder-free simulator logs creates a false confidence that the rendering pipeline is stable.

### Risk B: Host Machine ANGLE translation overhead
- **Pitfall**: Simulator Metal relies on macOS host software emulation (such as Apple's ANGLE translation layer for iOS simulator OpenGL/Metal rendering).
- **Risk**: 13-inch simulator rendering overhead scales with the window size on the Mac host. The p95 CPU climb (70.7%) might be a simulator emulation artifact, not representative of physical M4 iPad Apple Silicon hardware.
- **Proof Requirement**: Gather a 60s performance profile on a connected physical 13-inch iPad. If physical CPU remains under 20% and drop counts are 0, this simulator regression is a false alarm.
