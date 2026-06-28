DEX_REVIEW_READY
# Handoff Report — Metal UIKit Overlay Hard-Unmount SwiftUI Boundary Handles Architecture Review

## 1. Context & Objective
- **Role**: 한결 (Architecture, state ownership, and performance specialist)
- **Scope**: Metal UIKit overlay hard-unmount SwiftUI boundary handles
- **Goal**: Review the plan to hard-unmount the SwiftUI `DiamondHandleView` and `SubtitleBoundaryArrowHandleView` elements when `renderBackend != .swiftui` and `AISS_TIMELINE_UIKIT_INPUT_OVERLAY=1` are set. Ensure zero regression in fallback paths, inline text editing, popups, and accessibility, and define the required verification proof.

---

## 2. Risk Assessment & Architectural Verification

### A. Fallback Paths Risk (High Safety Priority)
- **Risk**: If the unmount logic is hardcoded, disabling `AISS_TIMELINE_UIKIT_INPUT_OVERLAY` or reverting to `renderBackend == .swiftui` will leave the user with zero boundary handles, completely freezing editing capabilities.
- **Architectural Seam**: Define a clean-room condition flag `rendersBoundaryHandleChromeInMetal` representing:
  `rendersBoundaryHandleChromeInMetal = (renderBackend != .swiftui) && TimelineRenderPerformanceTuning.usesUIKitTimelineInputOverlay`
- **Mitigation**: Wrap the `ForEach(boundaryControlBlockLayouts)` handle rendering loops in `if !rendersBoundaryHandleChromeInMetal` rather than stripping the code.

### B. Text Editing & Keyboard Preservation Preservation
- **Risk**: When SwiftUI handles are unmounted, touching their screen coordinates delegates 100% of hit targets to `TimelineInputOverlayView` (UIKit). If the UIKit overlay does not synchronously fire the pre-emption keyboard retention callbacks (`onTouchBegan`) during `.began`, iOS will dismiss the keyboard (Keyboard Churn/Blink).
- **Proof Requirement**: Verify that `TimelineInputOverlayView`'s `touchesBegan` immediately delegates to `callbacks.onKeyboardNavigationTouchBegan` before dispatching any tracking/scrubbing gesture timers.

### C. Touch Widget Popup Displacement Risk
- **Risk**: Unmounting the handles might collapse their frames, breaking coordinate geometry calculation for split/merge popups.
- **Analysis**: Verified in [TouchWidgetPopupViews.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/TouchWidgetPopupViews.swift) that `TouchWidgetPopupContainer` positions tooltips based on전역 `GeometryReader` container bounds and `keyboardHeight`, not on individual SwiftUI handle views.
- **Result**: **Zero Risk**. Unmounting handle views will not distort popup placement.

### D. Accessibility & Screen Reader Compliance
- **Risk**: Stripping handle views removes them from the iOS VoiceOver tree.
- **Analysis**: The base subtitle segment blocks (`SegmentTimelineBlockView`) remain mounted in SwiftUI and retain their full `accessibilityLabel("Subtitle segment")` and custom `accessibilityActions`. Micro-dragging is a touch-exclusive layout task; accessibility users modify segments through text editors or contextual action panels.
- **Result**: **Low Risk**. Main screen reader usability is preserved.

---

## 3. Minimal Safe Implementation Plan

In `SubtitleFrameTrackView.swift`, surround the boundary handle instantiations in the `boundaryControlBlockLayouts` loop with `if !rendersBoundaryHandleChromeInMetal`:

```diff
                     if supportsDirectBoundaryEditing && blockLayout.showsStartDiamond {
+                        if !rendersBoundaryHandleChromeInMetal {
                             if showsDiamondHandlesAbove {
                                 DiamondGuideLineView()
                                     .frame(height: topDiamondGuideHeight)
                                     .position(x: startSnapBoundaryX, y: topDiamondGuideCenterY)
                                 DiamondHandleView(...)
                             }
                             if showsDiamondHandlesBelow {
                                 DiamondGuideLineView()
                                     .frame(height: bottomDiamondGuideHeight)
                                     .position(x: startSnapBoundaryX, y: bottomDiamondGuideCenterY)
                                 DiamondHandleView(...)
                             }
+                        }
                     }
```

```diff
                     if SubtitleSegmentEditingPresentationPolicy.showsBoundaryArrows(...) {
+                        if !rendersBoundaryHandleChromeInMetal {
                             SubtitleBoundaryArrowHandleView(...)
                                 .id("\(block.segment.id)-start-arrow")
                                 .position(x: startArrowCenterX, y: startArrowTouchLayout.visualCenterY)
+                        }
                     }
```

---

## 4. Required Verification Proof (Proof Gate)
1. **Flakiness / False-Confidence Elimination**: Run the UI integration test `testTimelineInputOverlayMetalBoundaryHandleCandidateSmoke`. Because the SwiftUI handle views are physically unmounted, the test runner is forced to hit `TimelineInputOverlayView`.
2. **Keyboard Retention Proof**: Enter edit mode (showing keyboard) on a segment, drag a boundary handle via the UIKit overlay, and verify that the keyboard does not flicker or dismiss during the entire drag sequence.
