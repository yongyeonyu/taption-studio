import CoreGraphics
import Foundation
import Testing
@testable import TaptionCoreEngine

/// Contract `01.07.00`: the retained waveform page decision layer and exact
/// synchronous presentation placement.
///
/// The values here are the exact geometry the two app implementations produced
/// before the move (waveform pixel window and retained content layer window),
/// so the extraction is provably value-preserving rather than merely compiling.
@Suite("Waveform retained page plan")
struct WaveformRetainedPagePlanTests {

    // MARK: - Capacity band

    @Test func capacityIsClampedToTheProvenBand() {
        #expect(WaveformRetainedPagePlan.clampedResidentViewportCount(1) == 4)
        #expect(WaveformRetainedPagePlan.clampedResidentViewportCount(7) == 7)
        #expect(WaveformRetainedPagePlan.clampedResidentViewportCount(42) == 10)
        #expect(WaveformRetainedPagePlan.clampedResidentViewportCount(.nan) == 4)
    }

    @Test func symmetricTrailingPadKeepsTheBaselineGeometry() {
        // Four viewports is the shipping "1.5 viewports on each side".
        #expect(
            WaveformRetainedPagePlan.symmetricTrailingViewportCount(
                residentViewportCount: 4
            ) == 1.5
        )
        #expect(
            WaveformRetainedPagePlan.symmetricTrailingViewportCount(
                residentViewportCount: 9
            ) == 4
        )
        // Clamped first, so an out-of-band request cannot bias the page.
        #expect(
            WaveformRetainedPagePlan.symmetricTrailingViewportCount(
                residentViewportCount: 0
            ) == 1.5
        )
    }

    // MARK: - The single placement

    @Test func aStripThatFitsInsideOnePageIsPlacedAtTheOrigin() {
        let window = WaveformRetainedPagePlan.residentWindow(
            contentOffsetX: -200,
            viewportWidth: 1_366,
            contentWidth: 4_000,
            residentViewportCount: 4,
            trailingViewportCount: 1.5
        )
        // 4 000 <= 1 366 * 4, so the whole strip IS the page.
        #expect(window == WaveformRetainedPageWindow(originX: 0, width: 4_000))
    }

    @Test func aLongTimelineKeepsTheTrailingPadBehindTheViewport() throws {
        // Device row 09:42:17 (build 38): 1 366 pt viewport, 41 988.9 pt
        // content, capacity 7, symmetric pad 3.
        let window = try #require(
            WaveformRetainedPagePlan.residentWindow(
                contentOffsetX: -14_150,
                viewportWidth: 1_366,
                contentWidth: 41_988.887783942955,
                residentViewportCount: 7,
                trailingViewportCount: 3
            )
        )
        #expect(window.width == CGFloat(1_366 * 7))
        #expect(window.originX == CGFloat(14_150 - 1_366 * 3))
    }

    @Test func theTrailingPadNeverPushesThePageOutOfTheContent() {
        let atHead = WaveformRetainedPagePlan.residentWindow(
            contentOffsetX: 0,
            viewportWidth: 1_366,
            contentWidth: 41_988.9,
            residentViewportCount: 7,
            trailingViewportCount: 6
        )
        #expect(atHead?.originX == CGFloat(0))

        let atTail = WaveformRetainedPagePlan.residentWindow(
            contentOffsetX: -(41_988.9 - 1_366),
            viewportWidth: 1_366,
            contentWidth: 41_988.9,
            residentViewportCount: 7,
            trailingViewportCount: 0
        )
        #expect(atTail?.originX == CGFloat(41_988.9 - 1_366 * 7))
    }

    @Test func everyDirectionStillContainsTheVisibleViewport() {
        // Structural containment: 0 <= trailing <= count - 1 is exactly the
        // condition under which the page contains the viewport, so no
        // direction — including an instant reversal — can blank the lane.
        let viewportWidth: CGFloat = 1_366
        let contentWidth: CGFloat = 41_988.9
        let contentOffsetX: CGFloat = -20_000
        for count in stride(from: CGFloat(4), through: 10, by: 1) {
            for trailing in stride(from: CGFloat(0), through: count - 1, by: 0.5) {
                guard let window = WaveformRetainedPagePlan.residentWindow(
                    contentOffsetX: contentOffsetX,
                    viewportWidth: viewportWidth,
                    contentWidth: contentWidth,
                    residentViewportCount: count,
                    trailingViewportCount: trailing
                ) else {
                    Issue.record("no page for count \(count) trailing \(trailing)")
                    continue
                }
                #expect(
                    WaveformRetainedPagePlan.uncoveredViewportRatio(
                        window: window,
                        contentOffsetX: contentOffsetX,
                        viewportWidth: viewportWidth,
                        contentWidth: contentWidth
                    ) == 0
                )
            }
        }
    }

    /// Build 54 physical iPad evidence at 100% zoom. The first drag left a
    /// ten-viewport page biased eight viewports behind and one ahead. A fast
    /// reversal then moved 1.80 viewports, exposing 79.6% of the lane. The
    /// package's symmetric placement uses the same allocation and covers the
    /// complete measured reversal.
    @Test func symmetricPageCoversTheMeasuredPhysicalReversal() throws {
        let viewportWidth: CGFloat = 1_366
        let contentWidth: CGFloat = 6_556_800
        let initialVisibleOriginX: CGFloat = 2_429_136.3920655395
        let finalVisibleOriginX: CGFloat = 2_431_589.776864224
        let residentViewportCount: CGFloat = 10

        let symmetric = try #require(
            WaveformRetainedPagePlan.residentWindow(
                contentOffsetX: -initialVisibleOriginX,
                viewportWidth: viewportWidth,
                contentWidth: contentWidth,
                residentViewportCount: residentViewportCount,
                trailingViewportCount:
                    WaveformRetainedPagePlan.symmetricTrailingViewportCount(
                        residentViewportCount: residentViewportCount
                    )
            )
        )
        let previouslyBiased = try #require(
            WaveformRetainedPagePlan.residentWindow(
                contentOffsetX: -initialVisibleOriginX,
                viewportWidth: viewportWidth,
                contentWidth: contentWidth,
                residentViewportCount: residentViewportCount,
                trailingViewportCount: 8
            )
        )

        #expect(
            WaveformRetainedPagePlan.uncoveredViewportRatio(
                window: symmetric,
                contentOffsetX: -finalVisibleOriginX,
                viewportWidth: viewportWidth,
                contentWidth: contentWidth
            ) == 0
        )
        #expect(
            WaveformRetainedPagePlan.uncoveredViewportRatio(
                window: previouslyBiased,
                contentOffsetX: -finalVisibleOriginX,
                viewportWidth: viewportWidth,
                contentWidth: contentWidth
            ) > 0.79
        )
    }

    @Test func degenerateGeometryHasNoPage() {
        #expect(
            WaveformRetainedPagePlan.residentWindow(
                contentOffsetX: 0,
                viewportWidth: 0,
                contentWidth: 100,
                residentViewportCount: 4,
                trailingViewportCount: 1.5
            ) == nil
        )
        #expect(
            WaveformRetainedPagePlan.residentWindow(
                contentOffsetX: .nan,
                viewportWidth: 100,
                contentWidth: 100,
                residentViewportCount: 4,
                trailingViewportCount: 1.5
            ) == nil
        )
    }

    // MARK: - Exact presentation placement

    @Test func pageAndHostComposeToTheCanonicalOffsetWithNoCorrection() {
        let window = WaveformRetainedPageWindow(
            originX: 8_742.5,
            width: 9_562
        )
        let presentation = WaveformRetainedPagePlan.exactPresentation(
            window: window,
            contentOffsetX: -12_345.5
        )

        #expect(presentation.window == window)
        #expect(presentation.contentOffsetX == -12_345.5)
        #expect(presentation.pageLocalTranslationX == -8_742.5)
        #expect(presentation.hostTranslationX == -3_603)
        #expect(
            presentation.pageLocalTranslationX
                + presentation.hostTranslationX == -12_345.5
        )
        #expect(presentation.correctionX == 0)
    }

    @Test func exactPresentationSanitizesOnlyDegenerateInputs() {
        let presentation = WaveformRetainedPagePlan.exactPresentation(
            window: WaveformRetainedPageWindow(
                originX: .nan,
                width: .infinity
            ),
            contentOffsetX: .nan
        )

        #expect(
            presentation.window
                == WaveformRetainedPageWindow(originX: 0, width: 1)
        )
        #expect(presentation.contentOffsetX == 0)
        #expect(presentation.pageLocalTranslationX == 0)
        #expect(presentation.hostTranslationX == 0)
        #expect(presentation.correctionX == 0)
    }

    // MARK: - Reuse gate

    @Test func aPageIsKeptUntilTheViewportEatsItsSafetyStrip() {
        let window = WaveformRetainedPageWindow(originX: 10_000, width: 9_562)
        // Deep inside the page.
        #expect(
            WaveformRetainedPagePlan.canReuseWindow(
                window,
                contentOffsetX: -14_000,
                viewportWidth: 1_366,
                contentWidth: 41_988.9
            )
        )
        // Inside the leading quarter-viewport safety strip.
        #expect(
            !WaveformRetainedPagePlan.canReuseWindow(
                window,
                contentOffsetX: -10_100,
                viewportWidth: 1_366,
                contentWidth: 41_988.9
            )
        )
    }

    @Test func aWholeContentPageIsAlwaysReusable() {
        #expect(
            WaveformRetainedPagePlan.canReuseWindow(
                WaveformRetainedPageWindow(originX: 0, width: 4_000),
                contentOffsetX: -3_000,
                viewportWidth: 1_366,
                contentWidth: 4_000
            )
        )
    }

    // MARK: - Coverage

    @Test func aPageThatLeftTheViewportReportsAFullBlank() {
        #expect(
            WaveformRetainedPagePlan.uncoveredViewportRatio(
                window: WaveformRetainedPageWindow(originX: 0, width: 1_000),
                contentOffsetX: -20_000,
                viewportWidth: 1_366,
                contentWidth: 41_988.9
            ) == 1
        )
    }

    @Test func anUnresolvedPageIsNotReportedAsABlank() {
        #expect(
            WaveformRetainedPagePlan.uncoveredViewportRatio(
                window: WaveformRetainedPageWindow(originX: 0, width: 0),
                contentOffsetX: -20_000,
                viewportWidth: 1_366,
                contentWidth: 41_988.9
            ) == 0
        )
    }

    // MARK: - Present-until-replaced

    @Test func aCurrentPageMayTakeOverFromTheProvenSurface() {
        #expect(
            WaveformRetainedPagePlan.presentsCurrentGeometry(
                pageWidth: 9_562,
                pageContentWidth: 41_988.887783942955,
                presentedContentWidth: 41_988.9,
                isRasterStale: false,
                uncoveredViewportRatio: 0
            )
        )
    }

    @Test func aStaleUncoveredOrOutgoingZoomPageMayNot() {
        #expect(
            !WaveformRetainedPagePlan.presentsCurrentGeometry(
                pageWidth: 9_562,
                pageContentWidth: 41_988.9,
                presentedContentWidth: 41_988.9,
                isRasterStale: true,
                uncoveredViewportRatio: 0
            )
        )
        #expect(
            !WaveformRetainedPagePlan.presentsCurrentGeometry(
                pageWidth: 9_562,
                pageContentWidth: 41_988.9,
                presentedContentWidth: 41_988.9,
                isRasterStale: false,
                uncoveredViewportRatio: 0.01
            )
        )
        // 289 008.6 -> 138 289.5, the build-38 device zoom step.
        #expect(
            !WaveformRetainedPagePlan.presentsCurrentGeometry(
                pageWidth: 9_562,
                pageContentWidth: 289_008.6,
                presentedContentWidth: 138_289.5,
                isRasterStale: false,
                uncoveredViewportRatio: 0
            )
        )
        #expect(
            !WaveformRetainedPagePlan.presentsCurrentGeometry(
                pageWidth: 0,
                pageContentWidth: 41_988.9,
                presentedContentWidth: 41_988.9,
                isRasterStale: false,
                uncoveredViewportRatio: 0
            )
        )
    }

    // MARK: - Stale-page anchoring

    /// Owner build 39: the page stays visible but is presented at the scale and
    /// anchor it was rasterized with. Every case below asserts the ONE invariant
    /// that makes the lane correct — a frame's transformed position equals the
    /// canonical mapping's position for that same frame.
    private static let totalFrames = 27_923
    private static let viewportWidth: CGFloat = 1_366

    private func assertFrameAccurate(
        pageGeometry: WaveformRetainedPageGeometry,
        currentGeometry: WaveformRetainedPageGeometry,
        frames: [Double]
    ) {
        let transform = WaveformRetainedPagePlan.staleContentTransform(
            pageGeometry: pageGeometry,
            currentGeometry: currentGeometry
        )
        for frame in frames {
            let presented = transform.screenX(
                forPageLocalX: pageGeometry.pageLocalX(forFrame: frame)
            )
            let canonical = currentGeometry.screenX(forFrame: frame)
            #expect(
                abs(presented - canonical) <= 0.000_5,
                """
                frame \(frame): presented \(presented) != canonical \(canonical)
                """
            )
        }
    }

    /// The canonical mapping IS `contentWidth * frame / totalFrames`, the same
    /// expression `TimelineFrameXTransform` evaluates for the ruler and clips.
    @Test func theGeometryReproducesTheCanonicalFrameMapping() {
        let geometry = WaveformRetainedPageGeometry(
            originX: 10_052,
            contentWidth: 41_988.887783942955,
            totalFrames: Self.totalFrames,
            contentOffsetX: -14_150
        )
        #expect(
            geometry.pointsPerFrame
                == 41_988.887783942955 / CGFloat(Self.totalFrames)
        )
        #expect(
            geometry.contentX(forFrame: 9_000)
                == geometry.pointsPerFrame * 9_000
        )
        #expect(
            geometry.screenX(forFrame: 9_000)
                == -14_150 + geometry.pointsPerFrame * 9_000
        )
        #expect(
            geometry.pageLocalX(forFrame: 9_000)
                == geometry.pointsPerFrame * 9_000 - 10_052
        )
    }

    @Test func aPageRasterizedForThePresentedGeometryIsPlacedExactlyAsItShips() {
        let pageGeometry = WaveformRetainedPageGeometry(
            originX: 10_052,
            contentWidth: 41_988.887783942955,
            totalFrames: Self.totalFrames
        )
        let currentGeometry = WaveformRetainedPageGeometry(
            contentWidth: 41_988.887783942955,
            totalFrames: Self.totalFrames,
            contentOffsetX: -14_150
        )
        let transform = WaveformRetainedPagePlan.staleContentTransform(
            pageGeometry: pageGeometry,
            currentGeometry: currentGeometry
        )
        // Bit-for-bit, not merely within a tolerance: this is the shipping
        // placement `contentOffsetX + residentWindow.originX` at scale 1.
        #expect(transform.scaleX == 1)
        #expect(transform.presentsUnscaled)
        #expect(transform.translationX == CGFloat(-14_150 + 10_052))
        assertFrameAccurate(
            pageGeometry: pageGeometry,
            currentGeometry: currentGeometry,
            frames: [0, 1, 8_431, 13_961.5, 27_923]
        )
    }

    @Test func aPageFromBeforeAZoomInIsStretchedOntoTheCanonicalMapping() {
        // Build-38 device zoom step, run backwards: 138 289.5 -> 289 008.6.
        let pageGeometry = WaveformRetainedPageGeometry(
            originX: 42_000,
            contentWidth: 138_289.5,
            totalFrames: Self.totalFrames
        )
        let currentGeometry = WaveformRetainedPageGeometry(
            contentWidth: 289_008.6,
            totalFrames: Self.totalFrames,
            contentOffsetX: -96_120.25
        )
        let transform = WaveformRetainedPagePlan.staleContentTransform(
            pageGeometry: pageGeometry,
            currentGeometry: currentGeometry
        )
        #expect(transform.scaleX > 1)
        #expect(
            abs(transform.scaleX - 289_008.6 / 138_289.5) <= 0.000_000_1
        )
        #expect(!transform.presentsUnscaled)
        assertFrameAccurate(
            pageGeometry: pageGeometry,
            currentGeometry: currentGeometry,
            frames: [0, 4_055, 8_431, 13_961, 27_923]
        )
    }

    @Test func aPageFromBeforeAZoomOutIsCompressedOntoTheCanonicalMapping() {
        // The exact device row: 289 008.6 -> 138 289.5.
        let pageGeometry = WaveformRetainedPageGeometry(
            originX: 96_120.25,
            contentWidth: 289_008.6,
            totalFrames: Self.totalFrames
        )
        let currentGeometry = WaveformRetainedPageGeometry(
            contentWidth: 138_289.5,
            totalFrames: Self.totalFrames,
            contentOffsetX: -42_000
        )
        let transform = WaveformRetainedPagePlan.staleContentTransform(
            pageGeometry: pageGeometry,
            currentGeometry: currentGeometry
        )
        #expect(transform.scaleX < 1)
        #expect(
            abs(transform.scaleX - 138_289.5 / 289_008.6) <= 0.000_000_1
        )
        assertFrameAccurate(
            pageGeometry: pageGeometry,
            currentGeometry: currentGeometry,
            frames: [0, 4_055, 8_431, 13_961, 27_923]
        )
    }

    /// The drag is what moves `contentOffsetX` while the page is frozen, so the
    /// anchoring has to hold at every offset the gesture sweeps through — not
    /// only at the offset the zoom committed on.
    @Test func panningDuringAStaleZoomKeepsEveryFrameAnchored() {
        let pageGeometry = WaveformRetainedPageGeometry(
            originX: 96_120.25,
            contentWidth: 289_008.6,
            totalFrames: Self.totalFrames
        )
        for zoomedContentWidth in [
            CGFloat(41_988.887783942955),
            138_289.5,
            289_008.6,
            612_004.75
        ] {
            for contentOffsetX in stride(
                from: CGFloat(0),
                through: -(zoomedContentWidth - Self.viewportWidth),
                by: -(zoomedContentWidth - Self.viewportWidth) / 8
            ) {
                assertFrameAccurate(
                    pageGeometry: pageGeometry,
                    currentGeometry: WaveformRetainedPageGeometry(
                        contentWidth: zoomedContentWidth,
                        totalFrames: Self.totalFrames,
                        contentOffsetX: contentOffsetX
                    ),
                    frames: [0, 6_980.75, 13_961.5, 20_942.25, 27_923]
                )
            }
        }
    }

    /// A page placed at the content head has `originX == 0`, which is the one
    /// case where a scale-only fix would look correct and still drift as soon as
    /// the page moves off the head.
    @Test func aPageAtTheContentHeadIsAnchoredByTheSameRule() {
        let pageGeometry = WaveformRetainedPageGeometry(
            originX: 0,
            contentWidth: 138_289.5,
            totalFrames: Self.totalFrames
        )
        let currentGeometry = WaveformRetainedPageGeometry(
            contentWidth: 41_988.887783942955,
            totalFrames: Self.totalFrames,
            contentOffsetX: -1_024.5
        )
        let transform = WaveformRetainedPagePlan.staleContentTransform(
            pageGeometry: pageGeometry,
            currentGeometry: currentGeometry
        )
        #expect(transform.translationX == CGFloat(-1_024.5))
        assertFrameAccurate(
            pageGeometry: pageGeometry,
            currentGeometry: currentGeometry,
            frames: [0, 2_000, 27_923]
        )
    }

    /// The frame extent is the total-time ↔ fps sync's answer. A page built
    /// before a document/media change carries the old one, and the ratio of the
    /// two `pointsPerFrame` values — not of the two content widths — is what
    /// keeps the pixels frame-accurate.
    @Test func aChangedFrameExtentIsCarriedByPointsPerFrame() {
        let pageGeometry = WaveformRetainedPageGeometry(
            originX: 12_000,
            contentWidth: 138_289.5,
            totalFrames: 27_923
        )
        let currentGeometry = WaveformRetainedPageGeometry(
            contentWidth: 138_289.5,
            totalFrames: 41_884,
            contentOffsetX: -30_000
        )
        let transform = WaveformRetainedPagePlan.staleContentTransform(
            pageGeometry: pageGeometry,
            currentGeometry: currentGeometry
        )
        #expect(transform.scaleX < 1)
        assertFrameAccurate(
            pageGeometry: pageGeometry,
            currentGeometry: currentGeometry,
            frames: [0, 9_000, 27_923]
        )
    }

    @Test func degenerateGeometryKeepsTheUnscaledShippingPlacement() {
        let pageGeometry = WaveformRetainedPageGeometry(
            originX: 10_052,
            contentWidth: 41_988.9,
            totalFrames: Self.totalFrames
        )
        for degenerate in [
            WaveformRetainedPageGeometry(
                contentWidth: 0,
                totalFrames: Self.totalFrames,
                contentOffsetX: -14_150
            ),
            WaveformRetainedPageGeometry(
                contentWidth: .nan,
                totalFrames: Self.totalFrames,
                contentOffsetX: -14_150
            ),
            WaveformRetainedPageGeometry(
                contentWidth: 41_988.9,
                totalFrames: 0,
                contentOffsetX: -14_150
            )
        ] {
            let transform = WaveformRetainedPagePlan.staleContentTransform(
                pageGeometry: pageGeometry,
                currentGeometry: degenerate
            )
            if degenerate.totalFrames == 0 {
                // `max(1, totalFrames)` is the canonical clamp, so this one is
                // a real mapping rather than a degenerate answer.
                #expect(transform.scaleX > 0)
                continue
            }
            #expect(transform.scaleX == 1)
            #expect(transform.translationX == CGFloat(-14_150 + 10_052))
        }
        // A page that cannot describe its own mapping is still placed exactly
        // where it is placed today.
        let unmappablePage = WaveformRetainedPagePlan.staleContentTransform(
            pageGeometry: WaveformRetainedPageGeometry(
                originX: 10_052,
                contentWidth: 0,
                totalFrames: Self.totalFrames
            ),
            currentGeometry: WaveformRetainedPageGeometry(
                contentWidth: 41_988.9,
                totalFrames: Self.totalFrames,
                contentOffsetX: -14_150
            )
        )
        #expect(unmappablePage.scaleX == 1)
        #expect(unmappablePage.translationX == CGFloat(-14_150 + 10_052))
        // Non-finite scroll/origin cannot produce a non-finite placement.
        let nonFinite = WaveformRetainedPagePlan.staleContentTransform(
            pageGeometry: WaveformRetainedPageGeometry(
                originX: .nan,
                contentWidth: 41_988.9,
                totalFrames: Self.totalFrames
            ),
            currentGeometry: WaveformRetainedPageGeometry(
                contentWidth: 138_289.5,
                totalFrames: Self.totalFrames,
                contentOffsetX: .infinity
            )
        )
        #expect(nonFinite.scaleX.isFinite)
        #expect(nonFinite.translationX.isFinite)
        #expect(WaveformRetainedPageContentTransform.identity.presentsUnscaled)
        #expect(
            WaveformRetainedPageContentTransform.identity
                .screenX(forPageLocalX: 512) == 512
        )
    }
}
