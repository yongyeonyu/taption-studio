# DEX_REVIEW_READY: On-Demand Primitive Generation Phase 5 QA Review (2026-06-23)

This document provides a QA and architecture review for optimize.md Phase 5 ('Use on-demand primitive generation for handles/chrome'). It analyzes whether the current codebase can be marked complete for Phase 5 with additional focused tests, identifies the missing code seams, and suggests test coverage expansions.

---

## 🔍 Architecture Analysis: SwiftUI vs. Metal Integration

In `SubtitleFrameTrackView.swift`, the filtering flags `usesOnDemandTimelineHandleMounting` and `usesOnDemandTimelineChromeOverlays` are leveraged to prune layout nodes:
1. **`boundaryControlBlockLayouts` Filtering**: When `usesOnDemandTimelineHandleMounting` is `true`, it filters `visibleRealBlockLayouts` down to only those within `boundaryControlSegmentIDs`. This directly reduces the loop iterations in `boundaryHandlePrimitives` (lines 423–600), ensuring **on-demand primitive generation** for diamond guides, diamonds, and arrows in the Metal/CALayer pipelines.
2. **`chromeOverlayBlockLayouts` Filtering**: Filters overlay blocks for SwiftUI. However, looking at lines 637–638, **no chrome-overlay components (such as red overlap warn bars or purple restored markers) are converted to rect/polygon primitives or passed into `TimelineRenderPacket.make`**. They are still managed purely in the SwiftUI ZStack overlay.

---

## ⚠️ Missing Code Seams for Phase 5 Completion

To mark Phase 5 fully complete for **both** handles and chrome overlays, the following code seams must be closed:

1. **Metal Primitive Conversion for Chrome Overlays**:
   - Currently, overlap warnings and restored last-edited indicators are rendered via SwiftUI overlay elements rather than Metal rects.
   - **Missing Seam**: A loop in `SubtitleFrameTrackView.swift` that maps `chromeOverlayBlockLayouts` (specifically those marked as `.isOverlapping` or `.isRestoredLastEdited`) into `TimelineRenderRectPrimitive` arrays (with roles `.globalCanvasRestoredMarker` or custom overlap guides) and appends them to `rectPrimitives` passed to `TimelineRenderPacket.make`.
2. **Double-Drawn Redundancy**:
   - If Metal drawing is active, the SwiftUI overlay view rendering should be completely suppressed for these chrome elements to avoid double-drawing overhead.

---

## 🧪 Proposed Focused Tests for Completion Proof

To secure Phase 5 validity, we need integration-level tests in `TimelineRenderPacketTests.swift` that inspect the packet contents directly:

### 1. `testOnDemandHandleMountingFiltersGeneratedPacketPrimitives`
* **Scenario**: Create 10 visible segment blocks. Pinned segment count = 1.
* **Assert**:
  - When `usesOnDemandTimelineHandleMounting` is `false`, the total boundary handle rects & polygons equal the baseline count (all 10 segments).
  - When `usesOnDemandTimelineHandleMounting` is `true`, the total boundary handle rects & polygons are strictly reduced to the pinned segment + neighbors (3 segments max).

### 2. `testOnDemandChromeOverlaysFilterStaleChromePrimitives`
* **Scenario**: Create 5 overlapping segment blocks.
* **Assert**:
  - Verify that when the environment variable is active, only the verified overlapping/restored segments are mapped to the final packet's primitive array, leaving unrelated segments with `0` generated overlay primitives.

---

## 🛠 Verification & Test Proof

* **Current Status**: Structural review only. No code commits were made to preserve the dirty worktree.
* **Verification Command**:
  ```bash
  xcodebuild test -project ios/taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/TimelineRenderPacketTests -quiet
  ```
  (Verifies current `TimelineInputRouter` and on-demand index matching algorithms pass 100% green).
