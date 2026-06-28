DEX_REVIEW_READY
# Handoff Report — Metal Visual Ownership & SwiftUI Mounts Overlap Review

## 1. Context & Objective
- **Role**: 서린 (QA/False Confidence/Fixture Truth specialist)
- **Scope**: Metal visual ownership remaining SwiftUI mounts (`optimize.md` protocol step 3)
- **Goal**: Audit `SubtitleFrameTrackView`, `TimelineRenderPacket`, and `TimelineRenderSurfaceView` to find visual elements still mounted or redrawn in SwiftUI when `AISS_TIMELINE_RENDER_BACKEND=metal` is active. Identify false-confidence risks and suggest the smallest safe patch preserving fallback, accessibility, and popups.

## 2. Redundant SwiftUI Mounts & Performance Bottlenecks

### A. Non-conditional Rendering of `SegmentTimelineChromeOverlayView`
- **Code Reference**: [SubtitleFrameTrackView.swift:L962-984](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/SubtitleFrameTrackView.swift#L962-L984)
- **Problem**: The `ForEach(chromeOverlayBlockLayouts)` loop unconditionally renders the SwiftUI `SegmentTimelineChromeOverlayView` regardless of the current rendering backend. When `renderBackend == .metal`, Metal draws the segment stroke borders via primitives, yet SwiftUI is simultaneously drawing overlap borders and dashed selection lines on top.
- **Impact**: Heavy overdraw overhead on the CPU/GPU, leading to rendering latency and redundant style recalculations.

### B. Invisible SwiftUI Boundary Handles Retaining Hit-Testing (False Confidence Trigger)
- **Code Reference**: [SubtitleFrameTrackView.swift:L1083-1138](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/SubtitleFrameTrackView.swift#L1083-L1138) (`DiamondHandleView`), [L1148-1267](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/SubtitleFrameTrackView.swift#L1148-L1267) (`SubtitleBoundaryArrowHandleView`)
- **Problem**: When Metal is on (`rendersBoundaryHandleChromeInMetal == true`), SwiftUI handles disable their visual components via `showsVisualChrome: false` and guide lines via `.opacity(0)`. However, the SwiftUI `DiamondHandleView` and `SubtitleBoundaryArrowHandleView` instances remain 100% active in the hierarchy.
- **False-Confidence Risk**: XCUI test runners (such as `TaptionUITests`) bypass the UIKit input overlay layer and directly interact with these hidden, transparent SwiftUI touch regions. This causes boundary drag UI tests to pass *even if* the UIKit overlay hit-testing is broken or unmapped, creating a false illusion of system stability.
- **Performance Impact**: High-frequency playhead movements trigger SwiftUI layout evaluations for every invisible handle view.

### C. Opacity-Based Hiding instead of Hard Unmounting
- **Code Reference**: [SubtitleFrameTrackView.swift:L1079](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/SubtitleFrameTrackView.swift#L1079) (`DiamondGuideLineView`)
- **Problem**: Using `.opacity(rendersBoundaryHandleChromeInMetal ? 0 : 1)` keeps the guide line views mounted in the SwiftUI hierarchy.
- **Impact**: SwiftUI spends layout cycles rendering transparent guide lines.

---

## 3. Proposed Safe & Smallest Patches

### Patch 1: Conditionalize `SegmentTimelineChromeOverlayView` Mount
Restrict the Chrome Overlay to mount *only* when the SwiftUI fallback backend is selected.
```diff
-                ForEach(chromeOverlayBlockLayouts) { blockLayout in
-                    SegmentTimelineChromeOverlayView(...)
-                    ...
-                }
+                if renderBackend == .swiftui {
+                    ForEach(chromeOverlayBlockLayouts) { blockLayout in
+                        SegmentTimelineChromeOverlayView(
+                            segment: blockLayout.block.segment,
+                            ...
+                        )
+                    }
+                }
```

### Patch 2: Disable Hit-Testing & Accessibility for Invisible SwiftUI Handles
When Metal is active, disable SwiftUI handle touch interactions and hide them from the XCUI accessibility tree. This forces the test harness to test the UIKit overlay.
```diff
                            DiamondHandleView(
                                segmentID: block.segment.id,
                                ...
                                showsVisualChrome: !rendersBoundaryHandleChromeInMetal,
                                ...
                             )
                             .id("\(block.segment.id)-start-diamond-above")
                             .position(x: startDiamondCenterX, y: segmentTopY)
                             .zIndex(block.segment.id == context.selectedSubtitleID ? 27 : 26)
+                            .allowsHitTesting(!rendersBoundaryHandleChromeInMetal)
+                            .accessibilityHidden(rendersBoundaryHandleChromeInMetal)
```
*(Apply the same `.allowsHitTesting(!rendersBoundaryHandleChromeInMetal)` and `.accessibilityHidden(rendersBoundaryHandleChromeInMetal)` pattern to all `DiamondHandleView` and `SubtitleBoundaryArrowHandleView` instances).*

### Patch 3: Replace `.opacity(0)` with Hard `if` Unmounting
Wrap the guide line instantiation in an explicit check.
```diff
-                        if showsDiamondHandlesAbove {
-                            DiamondGuideLineView()
-                                .frame(height: topDiamondGuideHeight)
-                                .position(x: startSnapBoundaryX, y: topDiamondGuideCenterY)
-                                .opacity(rendersBoundaryHandleChromeInMetal ? 0 : 1)
+                        if showsDiamondHandlesAbove && !rendersBoundaryHandleChromeInMetal {
+                            DiamondGuideLineView()
+                                .frame(height: topDiamondGuideHeight)
+                                .position(x: startSnapBoundaryX, y: topDiamondGuideCenterY)
```

---

## 4. Next Validation Gates (Dex Action Points)
1. Apply the conditional ZStack overrides in `SubtitleFrameTrackView.swift`.
2. Run the UI test suite. If the boundary drag tests fail, it exposes an overlay routing gap that was previously masked by the fallback SwiftUI handles.
3. Validate that inline text editing and popup placement remain intact since `SegmentTimelineBlockView` remains fully active.
