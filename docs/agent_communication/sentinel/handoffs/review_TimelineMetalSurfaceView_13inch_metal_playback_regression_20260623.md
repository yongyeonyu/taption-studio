DEX_REVIEW_READY
# Handoff Report — TimelineMetalSurfaceView 13-inch Metal Playback Regression Architecture Review

## 1. Context & Objective
- **Role**: 한결 (Architecture, state ownership, and performance specialist)
- **Scope**: `TimelineMetalSurfaceView` 13-inch Metal playback regression
- **Goal**: Investigate why the Metal backend on a 13-inch simulation experiences high CPU overhead (p95 58.2%) and severe frame drops (p95 23.47ms/drop26) compared to SwiftUI, and design the smallest safe patch preserving the fallback architecture.

## 2. Identified Performance Bottlenecks & Critical Path Analysis

### A. Eager Vertex Generation Prior to Semaphore Acquisition (Main CPU Waste)
- **Code Reference**: [TimelineMetalSurfaceView.swift:L147-148](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/TimelineMetalSurfaceView.swift#L147-L148)
  ```swift
  Self.replaceVertices(for: packet, size: view.bounds.size, in: &reusableVertices)
  guard inflightSemaphore.wait(timeout: .now()) == .success else { return }
  ```
- **Problem**: `replaceVertices` is called *before* checking the `inflightSemaphore`. If the GPU render pipe is busy (which triggers `wait(timeout: .now()) != .success` to drop a frame), the CPU has already completed the expensive vertex triangulation and allocation calculations for all segments, text bounds, and primitives.
- **Impact**: CPU wastes substantial cycles calculating frames that are immediately discarded, driving the p95 CPU load to 58.2%. The impact is doubled on 13-inch bounds due to the larger canvas layout size.

### B. Multiple Redundant `configureDrawableSize` Invocations
- **Code Reference**:
  - `updateUIView(_:context:)` -> Calls `configureDrawableSize` [L39](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/TimelineMetalSurfaceView.swift#L39)
  - `scheduleDraw(on:retryCount:)` -> Calls `configureDrawableSize` inside Dispatch block [L102](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/TimelineMetalSurfaceView.swift#L102)
  - `draw(in:)` -> Calls `configureDrawableSize` at top of draw loop [L132](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/TimelineMetalSurfaceView.swift#L132)
- **Problem**: Calculating the drawable size queries `view.window?.screen.scale`, which is a heavy MainThread API bound to UIWindow. Querying this scale three times per update tick introduces severe Main Thread blockages.
- **Impact**: Cumulative frame drops (p95 drop26) and timing hitching (23.47ms).

### C. Dispatch Queue Churn on High-Frequency Update ticks
- **Code Reference**: `scheduleDraw(on:view:retryCount:)` [L95-129](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/TimelineMetalSurfaceView.swift#L95-L129)
- **Problem**: On every `updateUIView`, the system cancels the previous `pendingDrawWorkItem` and enqueues a new asynchronous main thread dispatch even if `delay == 0`. High-frequency ticks create heavy Main Queue thrashing.

---

## 3. Proposed Safe & Smallest Patches

### Patch 1: Late Vertex Generation (De-allocation on Dropped Frames)
Move `replaceVertices` to execute *only after* a successful semaphore lock acquisition. This guarantees zero CPU calculations are performed on frames that the GPU will drop.
```diff
-            Self.replaceVertices(for: packet, size: view.bounds.size, in: &reusableVertices)
             guard inflightSemaphore.wait(timeout: .now()) == .success else { return }
+            Self.replaceVertices(for: packet, size: view.bounds.size, in: &reusableVertices)
```

### Patch 2: Deduplicate `configureDrawableSize` from the Core Draw Path
Remove the redundant `configureDrawableSize` invocation from the inner `draw(in:)` function. Let the layout-driven `updateUIView` and `scheduleDraw` govern drawable adjustments.
```diff
         func draw(in view: MTKView) {
-            Self.configureDrawableSize(for: view, device: device)
             guard isAppActive,
```

### Patch 3: In-place Synchronous Draw for Main-Thread updates
If the view is already renderable and the dispatch delay is zero, call `view.draw()` synchronously in the current transaction block instead of dispatching to `DispatchQueue.main.async`. This prevents asynchronous scheduling latency.
```diff
             if delay == 0 {
-                DispatchQueue.main.async(execute: workItem)
+                workItem.perform()
             } else {
```

---

## 4. Next Validation Gates (Dex Action Points)
1. Apply the 3 lightweight diffs to `TimelineMetalSurfaceView.swift`.
2. Measure the 60s metric suite on the 13-inch simulator to verify if the CPU p95 drops under 50% and drops fall under 5.
3. Assert that the visual boundaries match the Layer backend (Visual Parity).
