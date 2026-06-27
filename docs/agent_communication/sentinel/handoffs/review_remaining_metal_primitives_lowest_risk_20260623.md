# DEX_REVIEW_READY: Metal Primitive Expansion Lowest-Risk Path QA Review (2026-06-23)

This document provides a QA and architecture review of the remaining timeline rendering primitives for the Metal backend. It evaluates the implementation complexity, interaction mapping dependencies, and regression risks for the proposed candidates and identifies the lowest-risk path for the next code patch.

---

## 🔍 Candidate Evaluation Matrix

| Candidate | Implementation Complexity | Interaction Dependencies | Regression Risk | Visual/UX Impact |
| :--- | :--- | :--- | :--- | :--- |
| **VAD Silence Band Primitives** | **Very Low** (Rect drawing only) | **None** (Read-only background decoration) | **Extremely Low** | Minor visual parity changes in background lane styling |
| **Arrow/Diamond/Handle Primitives** | **High** (Polygon math + dashes) | **Critical** (Hit-testing, drag tolerance, edge snap) | **High** (Touch detection mismatches) | High; controls can fail to render or trigger drag |
| **Gray Segment Border Visibility** | **Medium** (Dashed/solid border parity) | **None** (Decoration) | **Low** | Requires perfect stroke width parity with CALayer |
| **On-Demand Primitive Generation** | **Medium** (Geometry caching + viewport clipping) | **High** (Asynchronous layout bounds mismatch) | **Medium** (Touch test failures on viewport edge) | Scroll flicker (pop-in) or hit-test leaks |

---

## 🏆 The Lowest-Risk Next Patch: `VAD Silence Band Primitives`

Based on the evaluation, **`VAD Silence Band Primitives`** is identified as the lowest-risk candidate.

### 1. Rationale for Low-Risk Rating
* **Interaction Isolation**: Unlike arrows or diamonds, silence lanes do not receive user touches or coordinate drag gestures. Hit-testing tolerance is completely unaffected, shielding the editor from state-machine locks.
* **Primitive Reusability**: Silence bands are purely rectangular bounds. The `TimelineRenderRectPrimitive` structure and the Metal `appendRectVertices` shader logic are already fully implemented. No new shader code or complex vertex triangulation is required.
* **Determinism**: The geometry is direct: mapping silent audio frames to pixel dimensions based on `layout.contentOffsetX` and scale.

---

## 📂 Concrete Implementation Specifications

### 1. Concrete Owner Files
* **`ios/Taption/UI/Release/TimelineRenderPacket.swift`**:
  * Expand `make(...)` to take VAD silence ranges and generate `.globalCanvasSilenceLane` or `.globalCanvasSilenceSegment` rectangular primitives.
* **`ios/Taption/UI/Release/SubtitleFrameTrackView.swift`**:
  * Feed VAD speech/silence segment geometry into the `TimelineRenderPacket.make` invocation when `backend == .metal`.

### 2. Required Tests
* **`TaptionTests/TimelineRenderPacketTests.swift`**:
  * Add `testSilenceBandPrimitivesAreGeneratedForVADSilenceRanges`: Verifies that given 3 silence ranges, exactly 3 rect primitives with role `.globalCanvasSilenceLane` are appended to the packet.
  * Verify coordinate alignment between SwiftUI fallback bounding boxes and generated Metal primitive rectangles.

### 3. Non-Blockers & Guards
* **Visual Parity**: Ensure that color mapping (light gray or transparent black depending on light/dark theme) is resolved beforehand in `SegmentTimelineChromeStyleResolver` to prevent mismatch with the CALayer waveform lane.
* **Clipping**: Filter out silence lanes completely outside the active viewport (`layout.visibleRange`) during packet assembly to avoid overflowing the Triple-buffered vertex ring buffer (`roundedBufferCapacity`).

---

## 🧪 Verification Matrix & Proof

* **Current Status**: Structural review only. No source code modifications were committed.
* **Verification Command**:
  ```bash
  xcodebuild test -project ios/taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/TimelineRenderPacketTests -quiet
  ```
  (Ensures the existing rendering packet test suite remains green).
