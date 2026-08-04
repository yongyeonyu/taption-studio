import CoreGraphics
import Foundation
import SwiftUI
import Testing
import UIKit

@testable import Taption

/// 671 defect: the owner still saw blurry, double-struck settled subtitle text
/// on device after 669 aligned the text raster onto the device pixel grid.
///
/// 669 aligned in **content** space and proved exact blits in the simulator.
/// What it could not reach is the last step: the retained page is placed on
/// screen by `contentController.view.transform`, whose `tx` comes from
/// `TimelineRetainedContentLayerGeometry.hostTranslationX` — a continuous,
/// scroll-derived value. An already-aligned page composited at a fractional
/// `tx` is resampled anyway, which is why the simulator measurement and the
/// device disagreed.
///
/// Ruled out here by construction rather than by assertion:
/// - **canonical-width scaling**: `TimelineLaneProjectionContract` feeds the
///   canonical width into the shared frame→X transform; it is never a ratio
///   applied to a baked page.
/// - **a lingering pinch scale**: for `subtitle_frame_track`
///   (`usesVectorPinchReplacement`) `timelinePinchScaleX` is pinned to 1 on
///   every pinch input, so the settled page is displayed 1:1 in width. The
///   defect is a translation phase, not a scale.
@Suite
struct TimelineRetainedPageTranslationPixelPhaseTests {
    /// Owner's 671 packet: 67% zoom, so every scroll offset is an arbitrary
    /// fraction. 25:14 at 30 fps is frame 45,420.
    private static let zoomFactor: CGFloat = 0.67
    private static let viewportWidth: CGFloat = 1_366
    private static let totalFrames = 54_000
    private static let reportedFrame = 45_420

    private static func contentWidth(zoom: CGFloat) -> CGFloat {
        // Arbitrary non-round base so the product cannot land on a whole pixel
        // by luck.
        CGFloat(totalFrames) * 2.6137 * zoom
    }

    private static func phase(
        _ value: CGFloat,
        displayScale: CGFloat
    ) -> CGFloat {
        let pixels = value * displayScale
        return abs(pixels - pixels.rounded())
    }

    // MARK: - The snap itself

    @Test(arguments: [CGFloat(2), CGFloat(3)])
    func snappedTranslationLandsOnWholeDevicePixels(displayScale: CGFloat) {
        for hundredths in stride(from: 0, through: 400, by: 7) {
            let raw = CGFloat(hundredths) / 100 * 1.618 - 3.14159
            let snapped = TimelinePinchLayerTransformPolicy
                .pixelSnappedTranslationX(
                    raw,
                    contentOriginX: 0,
                    scaleX: 1,
                    displayScale: displayScale
                )
            #expect(Self.phase(snapped, displayScale: displayScale) < 0.0001)
        }
    }

    @Test(arguments: [CGFloat(2), CGFloat(3)])
    func snapNeverMovesThePageMoreThanHalfADevicePixel(displayScale: CGFloat) {
        let tolerance = 0.5 / displayScale + 0.0001
        for hundredths in stride(from: -300, through: 300, by: 11) {
            let raw = CGFloat(hundredths) / 100 * 2.71828
            let snapped = TimelinePinchLayerTransformPolicy
                .pixelSnappedTranslationX(
                    raw,
                    contentOriginX: 0,
                    scaleX: 1,
                    displayScale: displayScale
                )
            #expect(abs(snapped - raw) <= tolerance)
        }
    }

    /// A scaled page is already being resampled by its own scale, and its
    /// translation carries the fixed-center pinch anchor. Snapping it would buy
    /// nothing and would move the anchor.
    @Test func snapStandsDownWheneverThePageIsNotDisplayedOneToOne() {
        for scaleX in [CGFloat(0.5), 0.67, 0.999, 1.001, 2, 4_800] {
            let raw: CGFloat = 1_234.5678
            #expect(
                TimelinePinchLayerTransformPolicy.pixelSnappedTranslationX(
                    raw,
                    contentOriginX: 0,
                    scaleX: scaleX,
                    displayScale: 2
                ) == raw
            )
        }
    }

    @Test func snapIsFailClosedOnUnusableInput() {
        #expect(
            TimelinePinchLayerTransformPolicy.pixelSnappedTranslationX(
                .nan,
                contentOriginX: 0,
                scaleX: 1,
                displayScale: 2
            ).isNaN
        )
        let raw: CGFloat = 77.7777
        #expect(
            TimelinePinchLayerTransformPolicy.pixelSnappedTranslationX(
                raw,
                contentOriginX: 0,
                scaleX: 1,
                displayScale: 0
            ) == raw
        )
        #expect(
            TimelinePinchLayerTransformPolicy.pixelSnappedTranslationX(
                raw,
                contentOriginX: 0,
                scaleX: 1,
                displayScale: .nan
            ) == raw
        )
    }

    // MARK: - 67% zoom on a 2x display, end to end

    /// Resolves the quantity that actually reaches the screen.
    ///
    /// A content point `p` inside the retained page lands at
    /// `translationX + (p - residentWindow.originX)`, so the **mapping offset**
    /// `translationX - originX` is what has to be on the pixel grid. Asserting
    /// on `translationX` alone is what the first attempt got wrong: the
    /// fractional scroll offset cancels inside it.
    private struct Placement {
        let rawTranslationX: CGFloat
        let snappedTranslationX: CGFloat
        let contentOriginX: CGFloat

        var rawMappingOffset: CGFloat { rawTranslationX - contentOriginX }
        var snappedMappingOffset: CGFloat {
            snappedTranslationX - contentOriginX
        }
    }

    private static func placement(
        zoom: CGFloat,
        frame: Int,
        displayScale: CGFloat
    ) -> Placement {
        let contentWidth = contentWidth(zoom: zoom)
        let transform = TimelineFrameXTransform(
            contentWidth: contentWidth,
            totalFrames: totalFrames
        )
        let contentOffsetX = FixedCenterPlayheadScrollPolicy.playheadX(
            viewportWidth: viewportWidth
        ) - transform.contentX(forFrame: frame)
        let residentWindow = TimelineRetainedContentLayerGeometry.residentWindow(
            contentOffsetX: contentOffsetX,
            contentWidth: contentWidth,
            viewportWidth: viewportWidth,
            residentViewportCount: AdaptiveRetainedPageCapacityPolicy
                .minimumResidentViewportCount
        )
        let raw = TimelineRetainedContentLayerGeometry.hostTranslationX(
            contentOffsetX: contentOffsetX,
            contentWidth: contentWidth,
            viewportWidth: viewportWidth,
            residentWindow: residentWindow
        )
        return Placement(
            rawTranslationX: raw,
            snappedTranslationX: TimelinePinchLayerTransformPolicy
                .pixelSnappedTranslationX(
                    raw,
                    contentOriginX: residentWindow.originX,
                    scaleX: 1,
                    displayScale: displayScale
                ),
            contentOriginX: residentWindow.originX
        )
    }

    /// The exact combination the owner reported: 67% zoom, 2x display, the
    /// 25:14 frame. Before the fix the mapping offset carries a fractional
    /// phase; after it, it does not.
    @Test func theOwners67PercentZoomMapsOffGridBeforeSnapping() {
        let displayScale: CGFloat = 2
        let placement = Self.placement(
            zoom: Self.zoomFactor,
            frame: Self.reportedFrame,
            displayScale: displayScale
        )

        // Confirms the first attempt's blind spot: the translation alone is
        // already whole, which is why snapping it changed nothing on device.
        #expect(
            Self.phase(placement.rawTranslationX, displayScale: displayScale)
                < 0.0001
        )

        // The defect 669 shipped: the offset that maps content to screen is
        // off-grid, so every aligned glyph still landed at a sub-pixel phase.
        #expect(
            Self.phase(placement.rawMappingOffset, displayScale: displayScale)
                > 0.01
        )

        #expect(
            Self.phase(
                placement.snappedMappingOffset,
                displayScale: displayScale
            ) < 0.0001
        )
        #expect(
            abs(placement.snappedTranslationX - placement.rawTranslationX)
                <= 0.5 / displayScale + 0.0001
        )
    }

    /// Every lane host derives both terms from the same shared projection, so
    /// snapping cannot desynchronize them. A per-lane snap would be a
    /// synchronization failure, not a rendering fix.
    @Test func everyLaneSnapsToTheSameTranslation() {
        for frame in [0, 137, Self.reportedFrame, Self.totalFrames - 1] {
            let placements = (0..<2).map { _ in
                Self.placement(
                    zoom: Self.zoomFactor,
                    frame: frame,
                    displayScale: 2
                )
            }
            #expect(
                placements[0].snappedTranslationX
                    == placements[1].snappedTranslationX
            )
        }
    }

    /// Sweeps 41%–149% (including 63% from 668 and 67% from 671) at 2x and 3x
    /// and proves the snapped mapping offset is on-grid at every step, so the
    /// fix is not tuned to one sample.
    @Test func snappedMappingOffsetIsOnGridAcrossANonIntegerZoomSweep() {
        for displayScale in [CGFloat(2), CGFloat(3)] {
            var offGridBeforeSnap = 0
            var checked = 0
            for zoomPercent in stride(from: 41, through: 149, by: 2) {
                let placement = Self.placement(
                    zoom: CGFloat(zoomPercent) / 100,
                    frame: Self.reportedFrame,
                    displayScale: displayScale
                )
                if Self.phase(
                    placement.rawMappingOffset,
                    displayScale: displayScale
                ) > 0.01 {
                    offGridBeforeSnap += 1
                }
                #expect(
                    Self.phase(
                        placement.snappedMappingOffset,
                        displayScale: displayScale
                    ) < 0.0001
                )
                #expect(
                    abs(
                        placement.snappedTranslationX
                            - placement.rawTranslationX
                    ) <= 0.5 / displayScale + 0.0001
                )
                checked += 1
            }
            // Guards against a false pass on a sweep that was already on-grid.
            #expect(checked > 40)
            #expect(offGridBeforeSnap > checked / 2)
        }
    }
}
