DEX_REVIEW_READY
# Handoff Report — TimelineInputOverlay Hard-Unmount UI Test Smoke Failure Review

## 1. Context & Objective
- **Role**: 서린 (QA/False Confidence/Fixture Truth specialist)
- **Scope**: TimelineInputOverlay hard-unmount UI test smoke failure
- **Problem**: Following the hard-unmounting of SwiftUI boundary handles (`DiamondHandleView` / `SubtitleBoundaryArrowHandleView`) under the Metal backend, the UI integration test `testTimelineInputOverlayMetalBoundaryHandleCandidateSmoke` fails because it can no longer locate the accessibility identifiers `"handle.diamond.end"` and `"handle.subtitle_arrow.end"`.
- **Proposed Patch**: Log the window coordinate (absolute pixel position) of the representative boundary target inside `TimelineInputOverlayUIView`'s diagnostics. Modify the UI test to read this logged coordinate from the `AutomationLogger` buffer and perform a coordinate-based drag on the overlay, rather than locating the SwiftUI accessibility elements.

---

## 2. False-Confidence Risks & Pitfalls

### Risk A: Geometry Drift / Calibration Mismatch (The Invisible Offset Trap)
- **Pitfall**: The window coordinate logged by the diagnostics logic (`boundary_target_window_x`, `boundary_target_window_y`) might drift from the actual visual coordinates rendered by the Metal vertex pipeline due to Retina scaling, letterbox padding, or aspect ratio changes.
- **Risk**: The UI test reads `(100, 200)` and successfully performs a drag (passing the test), but a physical user on a real iPad sees the handle drawn at `(150, 200)` and gets no response when touching the screen. The test passes while the feature is visually broken.

### Risk B: Stale / Mock Coordinate Log (Static Logic Trap)
- **Pitfall**: The logging engine might output coordinate values calculated purely from the logical `subtitles` model, even if the Metal rendering pipeline has frozen or failed to flush its vertex buffers.
- **Risk**: The UI test successfully performs the drag on the coordinates and passes, but the app is in a frozen/blank-screen state.

---

## 3. Required Mitigation Gates (Minimum Verification Gates)

### Gate 1: Double-Pass coordinate Conversion Calibration Assert
To prevent Geometry Drift, the window-to-content coordinate translation matrix must be validated in unit tests.
- **Verification**: Write a unit test asserting that a mock point `(x, y)` translated via `TimelineViewportState.contentX` matches the coordinate generated for the `TimelineInputOverlay` touch area within a 0.5px margin of error.

### Gate 2: Touch Hit-Test Margin Jitter test (Calibrating Touch Target Sensitivity)
Instead of dragging *exactly* from the middle coordinate, the UI test should apply a pseudo-random jitter (e.g., +5px, -8px) within the 34px hit target margin.
- **Verification**: This proves that the UIKit overlay's `hitTest(_:with:)` is actively capturing touches in a physical 2D proximity shell, rather than just matching a single absolute pixel.

### Gate 3: Final Model Frame Mutation Assertion (The Ultimate Truth Gate)
Regardless of the coordinate method used, the test must ultimately assert that the underlying model's frame has mutated on drag end.
- **Verification**:
  ```swift
  let afterSample = try waitForTimelineRenderBackendSample("metal")
  XCTAssertTrue(afterSample["subtitles_mutated"] as? Bool == true)
  ```
  This guarantees that the coordinate touch successfully completed the full pipeline loop (Touch -> UIKit Overlay -> Gesture Policy -> ViewModel Commit -> Metal Redraw).
