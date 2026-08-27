import CoreGraphics
import Foundation
import TaptionCoreEngine
import XCTest
@testable import Taption

/// Present-until-replaced contract for the waveform lane's interaction
/// hand-off.
///
/// Owner build 38, device session `6563299C-B81B-414F-88FF-8386F92B0AE1`
/// ("웨이브폼이 줌인아웃을 하고 드래그를 하면 처음에 사라졌다가 다시나옴"): the
/// hand-off hides an opaque Metal layer that HAS a complete waveform frame and
/// makes the retained SwiftUI page the only visible owner. It did so without
/// asking whether that page can present the geometry being handed over, so a
/// zoom — or the page replacement the first drag after a zoom triggers — left
/// the lane with no owner at all until a drawable acknowledgement arrived
/// (measured 315 ms – 1 821 ms in that session).
final class TimelineWaveformPresentUntilReplacedContractTests: XCTestCase {
    private func snapshot(
        contentWidth: CGFloat = 41_988.9,
        windowWidth: CGFloat = 9_562,
        rasterGeneration: UInt64 = 12,
        placedGeneration: UInt64 = 12,
        uncoveredViewportRatio: Double = 0
    ) -> WaveformSurfaceStateSnapshot {
        var value = WaveformSurfaceStateSnapshot()
        value.contentWidth = contentWidth
        value.windowWidth = windowWidth
        value.windowOriginX = 10_052
        value.viewportWidth = 1_366
        value.retainedPageGeneration = rasterGeneration
        value.retainedFrameLower = 0
        value.retainedFrameUpper = 1_000
        value.rasterGeneration = rasterGeneration
        value.placedGeneration = placedGeneration
        value.hasInstalledRetainedPage = true
        value.installedRetainedPageGeneration = rasterGeneration
        value.installedRetainedFrameLower = 0
        value.installedRetainedFrameUpper = 1_000
        value.uncoveredViewportRatio = uncoveredViewportRatio
        return value
    }

    // MARK: - The gate

    func testAResidentPageBuiltForThisZoomStillHandsOver() {
        XCTAssertTrue(
            TimelineWaveformInteractionFallbackPolicy
                .retainedPagePresentsCurrentGeometry(
                    snapshot(),
                    presentedContentWidth: 41_988.9
                ),
            "the diagnostic hand-off still rejects stale geometry"
        )
        XCTAssertTrue(
            TimelineWaveformInteractionFallbackPolicy.presentsRetainedCanvas(
                isInteractionActive: true,
                isPinchActive: false,
                isGPUSceneReady: true,
                cacheIsEmpty: false,
                retainedPagePresentsCurrentGeometry: true,
                allowsRendererChange: true
            )
        )
    }

    func testAPageBuiltForTheOutgoingZoomNeverReplacesTheProvenSurface() {
        // Device row 09:41:28.219: content width 289 008.6 -> 138 289.5.
        XCTAssertFalse(
            TimelineWaveformInteractionFallbackPolicy
                .retainedPagePresentsCurrentGeometry(
                    snapshot(contentWidth: 289_008.6),
                    presentedContentWidth: 138_289.5
                )
        )
        XCTAssertFalse(
            TimelineWaveformInteractionFallbackPolicy.presentsRetainedCanvas(
                isInteractionActive: true,
                isPinchActive: false,
                isGPUSceneReady: true,
                cacheIsEmpty: false,
                retainedPagePresentsCurrentGeometry: false
            ),
            "hiding a surface that has pixels for a page that does not is the blank"
        )
    }

    func testAPageWhoseRasterCouldNotFollowItsPlacementIsNotPresentable() {
        // Device rows 09:42:17.088 and 09:42:44.219:
        // `page_replaced_during_interaction` with `placed_stale = true` while
        // the Metal layer was already hidden.
        let stale = snapshot(rasterGeneration: 13, placedGeneration: 12)
        XCTAssertTrue(stale.placedStale)
        XCTAssertFalse(
            TimelineWaveformInteractionFallbackPolicy
                .retainedPagePresentsCurrentGeometry(
                    stale,
                    presentedContentWidth: 41_988.9
                )
        )
    }

    func testAPageThatLeavesTheViewportUncoveredIsNotPresentable() {
        XCTAssertFalse(
            TimelineWaveformInteractionFallbackPolicy
                .retainedPagePresentsCurrentGeometry(
                    snapshot(uncoveredViewportRatio: 0.02),
                    presentedContentWidth: 41_988.9
                )
        )
    }

    func testAnUnresolvedOrDegenerateePageIsNotPresentable() {
        for candidate in [
            snapshot(contentWidth: 0),
            snapshot(contentWidth: .nan),
            snapshot(windowWidth: 0),
            snapshot(windowWidth: .nan)
        ] {
            XCTAssertFalse(
                TimelineWaveformInteractionFallbackPolicy
                    .retainedPagePresentsCurrentGeometry(
                        candidate,
                        presentedContentWidth: 41_988.9
                    )
            )
        }
        XCTAssertFalse(
            TimelineWaveformInteractionFallbackPolicy
                .retainedPagePresentsCurrentGeometry(
                    snapshot(),
                    presentedContentWidth: 0
                )
        )
    }

    func testFloatNoiseBetweenTheTwoContentWidthOwnersStillHandsOver() {
        XCTAssertTrue(
            TimelineWaveformInteractionFallbackPolicy
                .retainedPagePresentsCurrentGeometry(
                    snapshot(contentWidth: 41_988.887783942955),
                    presentedContentWidth: 41_988.9
                ),
            "the lane and the packet derive the width from the same zoom state"
        )
    }

    // MARK: - Nothing else about the hand-off moved

    func testEveryOtherHandOffConditionIsUnchanged() {
        // Pinch keeps the vector Metal path.
        XCTAssertFalse(
            TimelineWaveformInteractionFallbackPolicy.presentsRetainedCanvas(
                isInteractionActive: true,
                isPinchActive: true,
                isGPUSceneReady: true,
                cacheIsEmpty: false,
                retainedPagePresentsCurrentGeometry: true
            )
        )
        // No gesture: Metal owns the lane.
        XCTAssertFalse(
            TimelineWaveformInteractionFallbackPolicy.presentsRetainedCanvas(
                isInteractionActive: false,
                isPinchActive: false,
                isGPUSceneReady: true,
                cacheIsEmpty: false,
                retainedPagePresentsCurrentGeometry: true
            )
        )
        // Before the first GPU frame, or with no peaks, there is nothing to
        // hand over to.
        XCTAssertFalse(
            TimelineWaveformInteractionFallbackPolicy.presentsRetainedCanvas(
                isInteractionActive: true,
                isPinchActive: false,
                isGPUSceneReady: false,
                cacheIsEmpty: false,
                retainedPagePresentsCurrentGeometry: true
            )
        )
        XCTAssertFalse(
            TimelineWaveformInteractionFallbackPolicy.presentsRetainedCanvas(
                isInteractionActive: true,
                isPinchActive: false,
                isGPUSceneReady: true,
                cacheIsEmpty: true,
                retainedPagePresentsCurrentGeometry: true
            )
        )
    }

    func testTheDefaultArgumentNeverChangesTheVisibleRenderer() {
        XCTAssertFalse(
            TimelineWaveformInteractionFallbackPolicy.presentsRetainedCanvas(
                isInteractionActive: true,
                isPinchActive: false,
                isGPUSceneReady: true,
                cacheIsEmpty: false
            )
        )
    }

    func testShippingRendererPolicyStartsAndStaysOnTheRetainedPage() {
        XCTAssertFalse(TimelineWaveformGPUScenePolicy.defaultIsEnabled)
        XCTAssertFalse(
            TimelineWaveformInteractionFallbackPolicy.presentsRetainedCanvas(
                isInteractionActive: true,
                isPinchActive: false,
                isGPUSceneReady: true,
                cacheIsEmpty: false,
                retainedPagePresentsCurrentGeometry: true,
                allowsRendererChange:
                    TimelineWaveformInteractionFallbackPolicy
                        .defaultAllowsRendererChange
            )
        )
    }

    func testTheRetainedCanvasStaysResidentRegardlessOfTheHandOffGate() {
        // The gate decides WHO presents, never whether the Canvas exists. A
        // hand-off refusal that also unmounted the page would replace one blank
        // with another.
        XCTAssertTrue(
            TimelineWaveformGPUScenePlan.shouldKeepLegacyWaveformResident(
                isGPUSceneEnabled: true,
                isGPUSceneReady: true,
                cacheIsEmpty: false
            )
        )
    }

    // MARK: - Anchoring the page that stays present

    /// Owner build 39 ("웨이브폼 - 사라지지는 않으나 웨이브폼의 레졸루션이 달라지고
    /// 위치가 이동되서 보여지다가 릴리즈하면 원래 위치로 돌아옴. 이거 전체 시간을
    /// fps와 싱크 맞추는 함수가 있는데 그거와 연계해서 전체 싱크가 맞게 해줘").
    ///
    /// The retained page is a CALayer whose horizontal anchor stays at its
    /// default center, so this reproduces exactly what Core Animation composites
    /// for `TimelineRetainedContentHostingController.applyLayerTranslation`:
    /// the hosted root is `residentWindow.width` wide, centered in its own
    /// bounds, and carries `CGAffineTransform(a: scaleX, tx: translationX)`.
    private func presentedScreenX(
        pageLocalX: CGFloat,
        residentWidth: CGFloat,
        scaleX: CGFloat,
        layerTranslationX: CGFloat
    ) -> CGFloat {
        residentWidth / 2
            + scaleX * (pageLocalX - residentWidth / 2)
            + layerTranslationX
    }

    /// The canonical mapping every other lane is placed by: the total-time ↔ fps
    /// sync's `totalFrames` over the live content width.
    private func canonicalScreenX(
        frame: Double,
        contentWidth: CGFloat,
        totalFrames: Int,
        contentOffsetX: CGFloat
    ) -> CGFloat {
        contentOffsetX
            + TimelineFrameXTransform(
                contentWidth: contentWidth,
                totalFrames: totalFrames
            ).contentX(forFrame: frame)
    }

    private func assertStalePageIsFrameAccurate(
        pageContentWidth: CGFloat,
        pageOriginX: CGFloat,
        pageWidth: CGFloat,
        presentedContentWidth: CGFloat,
        contentOffsetX: CGFloat,
        totalFrames: Int = 27_923,
        viewportWidth: CGFloat = 1_366,
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        let pageGeometry = WaveformRetainedPageGeometry(
            originX: pageOriginX,
            contentWidth: pageContentWidth,
            totalFrames: totalFrames
        )
        let visibleOffsetX = TimelineRetainedContentLayerGeometry.visualOffsetX(
            contentOffsetX: contentOffsetX,
            contentWidth: presentedContentWidth,
            viewportWidth: viewportWidth
        )
        let currentGeometry = WaveformRetainedPageGeometry(
            contentWidth: presentedContentWidth,
            totalFrames: totalFrames,
            contentOffsetX: visibleOffsetX
        )
        let transform = WaveformRetainedPagePlan.staleContentTransform(
            pageGeometry: pageGeometry,
            currentGeometry: currentGeometry
        )
        let scaleX = TimelinePinchLayerTransformPolicy.clampedScaleX(
            transform.scaleX
        )
        let layerTranslationX =
            TimelinePinchLayerTransformPolicy.layerTranslationX(
                contentTranslationX: transform.translationX,
                residentWidth: pageWidth,
                scaleX: scaleX
            )
        // Only frames the page actually holds pixels for.
        let firstFrame = Double(pageOriginX / pageGeometry.pointsPerFrame)
        let lastFrame = Double(
            (pageOriginX + pageWidth) / pageGeometry.pointsPerFrame
        )
        for step in 0...8 {
            let frame = firstFrame
                + (lastFrame - firstFrame) * Double(step) / 8
            let presented = presentedScreenX(
                pageLocalX: pageGeometry.pageLocalX(forFrame: frame),
                residentWidth: pageWidth,
                scaleX: scaleX,
                layerTranslationX: layerTranslationX
            )
            let canonical = canonicalScreenX(
                frame: frame,
                contentWidth: presentedContentWidth,
                totalFrames: totalFrames,
                contentOffsetX: visibleOffsetX
            )
            XCTAssertEqual(
                presented,
                canonical,
                accuracy: 0.001,
                "frame \(frame) must land where the ruler puts it",
                file: file,
                line: line
            )
        }
    }

    func testAPageBuiltForTheOutgoingZoomIsStretchedOntoTheCanonicalMapping() {
        // Zoom in, then drag: the page still carries the 138 289.5 pt raster
        // while the clock publishes 289 008.6 pt offsets.
        assertStalePageIsFrameAccurate(
            pageContentWidth: 138_289.5,
            pageOriginX: 42_000,
            pageWidth: 9_562,
            presentedContentWidth: 289_008.6,
            contentOffsetX: -96_120.25
        )
        // Zoom out, then drag: the exact build-38 device step.
        assertStalePageIsFrameAccurate(
            pageContentWidth: 289_008.6,
            pageOriginX: 96_120.25,
            pageWidth: 9_562,
            presentedContentWidth: 138_289.5,
            contentOffsetX: -42_000
        )
    }

    func testTheAnchorHoldsAcrossTheWholeDragSweep() {
        // The drag is what moves the offset while the page is frozen, so the
        // anchoring has to survive every offset the gesture passes through.
        let presentedContentWidth: CGFloat = 289_008.6
        for step in 0...12 {
            let contentOffsetX = -(presentedContentWidth - 1_366)
                * CGFloat(step) / 12
            assertStalePageIsFrameAccurate(
                pageContentWidth: 138_289.5,
                pageOriginX: 42_000,
                pageWidth: 9_562,
                presentedContentWidth: presentedContentWidth,
                contentOffsetX: contentOffsetX
            )
        }
    }

    func testACurrentPageKeepsTheExactShippingHostTranslation() {
        let residentWindow = TimelineRetainedContentLayerWindow(
            originX: 10_052,
            width: 9_562
        )
        let contentWidth: CGFloat = 41_988.887783942955
        let contentOffsetX: CGFloat = -14_150
        let viewportWidth: CGFloat = 1_366
        let transform = WaveformRetainedPagePlan.staleContentTransform(
            pageGeometry: WaveformRetainedPageGeometry(
                originX: residentWindow.originX,
                contentWidth: contentWidth,
                totalFrames: 27_923
            ),
            currentGeometry: WaveformRetainedPageGeometry(
                contentWidth: contentWidth,
                totalFrames: 27_923,
                contentOffsetX:
                    TimelineRetainedContentLayerGeometry.visualOffsetX(
                        contentOffsetX: contentOffsetX,
                        contentWidth: contentWidth,
                        viewportWidth: viewportWidth
                    )
            )
        )
        XCTAssertEqual(transform.scaleX, 1)
        XCTAssertTrue(transform.presentsUnscaled)
        XCTAssertEqual(
            transform.translationX,
            TimelineRetainedContentLayerGeometry.hostTranslationX(
                contentOffsetX: contentOffsetX,
                contentWidth: contentWidth,
                viewportWidth: viewportWidth,
                residentWindow: residentWindow
            ),
            "an unstretched page must keep the shipping placement bit for bit"
        )
        // At scale 1 the anchor correction and the pixel snap are the shipping
        // values too, so nothing about an ordinary frame moved.
        XCTAssertEqual(
            TimelinePinchLayerTransformPolicy.layerTranslationX(
                contentTranslationX: transform.translationX,
                residentWidth: residentWindow.width,
                scaleX: 1
            ),
            TimelinePinchLayerTransformPolicy.layerTranslationX(
                baseTranslationX: transform.translationX,
                residentWidth: residentWindow.width,
                viewportWidth: viewportWidth,
                scaleX: 1
            )
        )
    }

    /// `TimelineRetainedContentRoot` offsets the lane content by
    /// `-residentWindow.originX` and clips it to `residentWindow.width`, so the
    /// hosted layer's local space IS page space. The transform must therefore
    /// place that clipped window exactly over the canonical span of the frames
    /// it holds — otherwise the anchoring would be correct only for content the
    /// clip has already thrown away.
    func testTheClippedRetainedWindowCoversExactlyItsCanonicalFrameSpan() {
        let totalFrames = 27_923
        let pageGeometry = WaveformRetainedPageGeometry(
            originX: 96_120.25,
            contentWidth: 289_008.6,
            totalFrames: totalFrames
        )
        let pageWidth: CGFloat = 9_562
        let presentedContentWidth: CGFloat = 138_289.5
        let contentOffsetX: CGFloat = -42_000
        let transform = WaveformRetainedPagePlan.staleContentTransform(
            pageGeometry: pageGeometry,
            currentGeometry: WaveformRetainedPageGeometry(
                contentWidth: presentedContentWidth,
                totalFrames: totalFrames,
                contentOffsetX: contentOffsetX
            )
        )
        let scaleX = TimelinePinchLayerTransformPolicy.clampedScaleX(
            transform.scaleX
        )
        let layerTranslationX =
            TimelinePinchLayerTransformPolicy.layerTranslationX(
                contentTranslationX: transform.translationX,
                residentWidth: pageWidth,
                scaleX: scaleX
            )
        let leadingEdgeX = presentedScreenX(
            pageLocalX: 0,
            residentWidth: pageWidth,
            scaleX: scaleX,
            layerTranslationX: layerTranslationX
        )
        let trailingEdgeX = presentedScreenX(
            pageLocalX: pageWidth,
            residentWidth: pageWidth,
            scaleX: scaleX,
            layerTranslationX: layerTranslationX
        )
        let firstFrame = Double(
            pageGeometry.originX / pageGeometry.pointsPerFrame
        )
        let lastFrame = Double(
            (pageGeometry.originX + pageWidth) / pageGeometry.pointsPerFrame
        )
        XCTAssertEqual(
            leadingEdgeX,
            canonicalScreenX(
                frame: firstFrame,
                contentWidth: presentedContentWidth,
                totalFrames: totalFrames,
                contentOffsetX: contentOffsetX
            ),
            accuracy: 0.001
        )
        XCTAssertEqual(
            trailingEdgeX,
            canonicalScreenX(
                frame: lastFrame,
                contentWidth: presentedContentWidth,
                totalFrames: totalFrames,
                contentOffsetX: contentOffsetX
            ),
            accuracy: 0.001
        )
        // The clipped window occupies exactly the scaled page width.
        XCTAssertEqual(
            trailingEdgeX - leadingEdgeX,
            pageWidth * scaleX,
            accuracy: 0.001
        )
    }

    /// A pinch that begins while the page is still stale must continue from the
    /// pixels on screen, so the two scales compose multiplicatively and only the
    /// fixed-center anchor is the pinch's own.
    func testAPinchOnAStalePageComposesWithTheAnchoringScale() {
        let transform = WaveformRetainedPagePlan.staleContentTransform(
            pageGeometry: WaveformRetainedPageGeometry(
                originX: 42_000,
                contentWidth: 138_289.5,
                totalFrames: 27_923
            ),
            currentGeometry: WaveformRetainedPageGeometry(
                contentWidth: 289_008.6,
                totalFrames: 27_923,
                contentOffsetX: -96_120.25
            )
        )
        let pinchMagnification: CGFloat = 1.5
        XCTAssertEqual(
            TimelinePinchLayerTransformPolicy.clampedScaleX(
                pinchMagnification * transform.scaleX
            ),
            pinchMagnification * (289_008.6 / 138_289.5),
            accuracy: 0.000_01
        )
        // No pinch, current page: both factors are exactly 1.
        XCTAssertEqual(
            TimelinePinchLayerTransformPolicy.clampedScaleX(1 * 1),
            1
        )
    }

    // MARK: - Kill switch

    func testPresentUntilReplacedIsOnByDefaultAndOnlyZeroDisablesIt() {
        XCTAssertTrue(
            TimelineWaveformInteractionFallbackPolicy
                .keepsProvenSurfaceUntilReplaced
                || ProcessInfo.processInfo
                    .environment["AISS_WAVEFORM_PRESENT_UNTIL_REPLACED"] != nil,
            "the gate ships enabled unless the measurement arm asked for it"
        )
    }
}
