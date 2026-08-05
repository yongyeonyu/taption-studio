import CoreGraphics
import Foundation
import Testing
@testable import TaptionCoreEngine

/// Contract `01.05.00`: the retained waveform page decision layer.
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
}
