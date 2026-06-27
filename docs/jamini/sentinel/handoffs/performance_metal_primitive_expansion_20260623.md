# DEX_REVIEW_READY: TimelineRenderPacket Metal Primitive Expansion QA & Regression Review (2026-06-23)

This document provides an architectural QA regression review of the proposed Metal migration patch. The patch introduces segment state flags and a playhead rect primitive to `TimelineRenderPacket`, allowing `TimelineMetalSurfaceView` to draw directly using these primitives.

---

## 🔍 Proposed Architecture & Changes

### 1. Primitive Additions to Packet
- **`SegmentStateFlags`**: An `OptionSet` representing segment rendering states (e.g., `.active`, `.selected`, `.editing`, `.overlapping`, `.dragAdjusted`, `.longPressSelected`, `.mergePreviewCandidate`).
- **`playheadRect: CGRect`**: Added to `TimelineRenderPlayheadPrimitive` to determine the physical coordinate boundaries of the playhead on the CPU, removing hardcoded rendering specs from the views.

---

## ⚠️ Regression Risk & QA Audit Matrix

### 1. Visual Parity (시각적 일치성)
- **Risk**: Divergence in color palettes, border styling, or highlight rendering between backends (`.swiftui`, `.layer`, `.metal`).
- **Audit**:
  - If state flags are evaluated on the GPU/View side, they might bypass `SegmentTimelineChromeStyleResolver`, leading to a color mismatches when styling rules update. Styling properties (fill, stroke, dash patterns) should be resolved on the CPU inside `SegmentTimelineChromeStyleResolver` and carried in `TimelineRenderColor` rather than re-evaluated in the rendering loop.
  - The `playheadRect` vertical height must dynamically align with the timeline track bounds. If the playhead's physical rect height is hardcoded during CPU packet creation, it might fail to scale during orientation flips or premium mode height expansions. The playhead height calculation must remain responsive to container bounds.

### 2. Packet Equatable & Tests
- **Risk**: Compilation breaks or test assertion failures in the test suite.
- **Audit**:
  - `TimelineRenderPacket` and its nested primitives conform to `Equatable`. Synthesizing `Equatable` for `OptionSet` (flags) works automatically, but any manual implementation in `TimelineRenderPacketTests` must be verified.
  - The mock builders in `TimelineRenderPacketTests.swift` (`packetCarriesBackendLayoutAndSegmentState` and `inputRouterPrioritizesPlayheadBoundaryAndSegmentTargets`) must be updated to pass default flags (`[]`) and a default rect (`.zero` or specific frame bounds) to avoid compile-time failures.

### 3. Layer Fallback (QuartzCore/CALayer Sync)
- **Risk**: Feature parity split between Metal and the fallback QuartzCore CALayer path.
- **Audit**:
  - If `TimelineLayerSurfaceView` is not updated to consume the new `playheadRect` primitive and continues drawing using the legacy `packet.playhead.contentX`, it creates a split code path.
  - The fallback `TimelineLayerSurfaceUIView.update(_:)` must be symmetrically updated to draw the playhead using the new `playheadRect` primitive to guarantee visual consistency when Metal is disabled.

### 4. Metal Vertex Capacity & Concurrency (Triple Buffering)
- **Risk**: Vertex buffer overflow or memory corruption under multithreaded rendering.
- **Audit**:
  - The playhead rect adds 6 vertices. Segment state indicators (such as selection border highlights or candidate overlays) will expand the vertex array.
  - `makeVertexBuffer(for:device:)` checks capacity dynamically and resizes via `roundedBufferCapacity(for:)` (powers of 2: 256, 512, etc.), which is safe against immediate overflows.
  - However, in `TimelineMetalSurfaceView.swift`, the coordinator uses a `DispatchSemaphore(value: 3)` for triple buffering. If the buffer is reallocated/recreated on the main thread during a buffer size increase while the GPU is still drawing from the previous buffer in flight, it can cause a memory access crash.
  - **Countermeasure**: Avoid deleting or writing to active in-flight buffers. Ensure the semaphore wait completes successfully before performing `makeVertexBuffer` reallocation.

---

## 덱스 확인 포인트 (Verification Guide)
- **Compilation Check**: Verify that `TaptionTests` compiles after updating the initialization parameters of `TimelineRenderPacket.make`.
- **Backend Parity**: Run the app and switch between `.swiftui`, `.layer`, and `.metal` backends. Verify that the playhead thickness, border highlight colors, and overlapping markers are visually identical.
- **Buffer Churn Benchmark**: Monitor memory allocations when the playhead toggles visibility dynamically to ensure no constant `MTLBuffer` reallocation is taking place.
