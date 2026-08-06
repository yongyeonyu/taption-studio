import CoreGraphics
import Foundation
import Testing

@testable import Taption

/// Owner item ("Adaptive retained-page capacity and I/O throughput" →
/// directional residency): the adaptive capacity work prepared a directional
/// refill parameter, but nothing ever supplied the direction, so the waveform
/// page refilled symmetrically even during a sustained pan.
///
/// These tests pin both halves of the wiring:
/// the `(direction, capacity) -> refill window` table, and the live signal
/// derived from the `contentOffsetX` the retained page already receives on
/// every input frame.
struct WaveformRetainedPageRefillDirectionPolicyTests {
    private typealias Policy = WaveformRetainedPageRefillDirectionPolicy
    private typealias Capacity = AdaptiveRetainedPageCapacityPolicy

    private static let viewportWidth: CGFloat = 1_000
    private static let contentWidth: CGFloat = 100_000

    private static func window(
        _ direction: SubtitleSegmentMaterializationDirection?,
        _ capacity: CGFloat
    ) -> WaveformRetainedPageRefillWindow {
        Policy.refillWindow(direction: direction, residentViewportCount: capacity)
    }

    // MARK: - (direction, capacity) -> refill window

    /// The published bias table: forward / backward / idle × capacity tier.
    /// Forward keeps exactly the safety page behind and spends the rest of the
    /// adaptive budget on the leading runway; backward mirrors it; idle is the
    /// shipping centered page.
    @Test func refillWindowTableCoversEveryDirectionAndCapacityTier() {
        // capacity 4 — floor / low tier / any shedding level.
        #expect(Self.window(.stationary, 4) == .init(trailingViewportCount: 1.5, leadingViewportCount: 1.5))
        #expect(Self.window(.towardLaterFrames, 4) == .init(trailingViewportCount: 1, leadingViewportCount: 2))
        #expect(Self.window(.towardEarlierFrames, 4) == .init(trailingViewportCount: 2, leadingViewportCount: 1))

        // capacity 5 — first adaptive step above the floor.
        #expect(Self.window(.stationary, 5) == .init(trailingViewportCount: 2, leadingViewportCount: 2))
        #expect(Self.window(.towardLaterFrames, 5) == .init(trailingViewportCount: 1, leadingViewportCount: 3))
        #expect(Self.window(.towardEarlierFrames, 5) == .init(trailingViewportCount: 3, leadingViewportCount: 1))

        // capacity 7 — medium tier ceiling.
        #expect(Self.window(.stationary, 7) == .init(trailingViewportCount: 3, leadingViewportCount: 3))
        #expect(Self.window(.towardLaterFrames, 7) == .init(trailingViewportCount: 1, leadingViewportCount: 5))
        #expect(Self.window(.towardEarlierFrames, 7) == .init(trailingViewportCount: 5, leadingViewportCount: 1))

        // capacity 10 — high tier ceiling.
        #expect(Self.window(.stationary, 10) == .init(trailingViewportCount: 4.5, leadingViewportCount: 4.5))
        #expect(Self.window(.towardLaterFrames, 10) == .init(trailingViewportCount: 1, leadingViewportCount: 8))
        #expect(Self.window(.towardEarlierFrames, 10) == .init(trailingViewportCount: 8, leadingViewportCount: 1))
    }

    /// An unknown direction must reproduce the shipping symmetric page exactly,
    /// and must agree with the single capacity owner.
    @Test func unknownDirectionKeepsTheSymmetricShippingPage() {
        for capacity in [CGFloat(4), 5, 7, 10] {
            let unknown = Self.window(nil, capacity)
            let idle = Self.window(.stationary, capacity)

            #expect(unknown == idle)
            #expect(unknown.isSymmetric)
            #expect(
                unknown.trailingViewportCount
                    == Capacity.trailingPaddingViewportCount(
                        residentViewportCount: capacity
                    )
            )
        }
        #expect(
            Self.window(nil, Capacity.minimumResidentViewportCount)
                .trailingViewportCount
                == WaveformRetainedRenderWindowPolicy.residentPaddingViewportCount
        )
    }

    /// Bias re-splits the granted capacity; it never grants or drops a page,
    /// and the side left behind always keeps at least the safety viewport.
    @Test func refillWindowAlwaysAssignsExactlyTheGrantedCapacity() {
        for capacity in [CGFloat.nan, -10, 0, 4, 5, 6.5, 7, 10, 1_000] {
            for direction in [
                SubtitleSegmentMaterializationDirection.stationary,
                .towardLaterFrames,
                .towardEarlierFrames
            ] {
                let resolved = Self.window(direction, capacity)
                #expect(resolved.residentViewportCount == Capacity.clamped(capacity))
                #expect(resolved.trailingViewportCount >= 1)
                #expect(resolved.leadingViewportCount >= 1)
            }
        }
    }

    /// The delta-sign fallback stays available for callers without a live
    /// offset stream (the pure capacity owner already infers it).
    @Test func centerFrameDeltaStillInfersTheDirectionWhenNoneIsSupplied() {
        #expect(
            Policy.refillWindow(
                direction: nil,
                residentViewportCount: 10,
                recentCenterFrameDelta: 120
            ) == .init(trailingViewportCount: 1, leadingViewportCount: 8)
        )
        #expect(
            Policy.refillWindow(
                direction: nil,
                residentViewportCount: 10,
                recentCenterFrameDelta: -120
            ) == .init(trailingViewportCount: 8, leadingViewportCount: 1)
        )
    }

    // MARK: - live direction signal

    private static func advanced(
        _ state: WaveformRetainedPageRefillDirectionState,
        offsets: [CGFloat],
        viewportWidth: CGFloat = viewportWidth,
        contentWidth: CGFloat = contentWidth
    ) -> WaveformRetainedPageRefillDirectionState {
        offsets.reduce(state) { current, offset in
            Policy.advanced(
                current,
                contentOffsetX: offset,
                viewportWidth: viewportWidth,
                contentWidth: contentWidth
            )
        }
    }

    /// `visibleLeft` is `-contentOffsetX`, so a decreasing content offset is
    /// motion toward later frames.
    @Test func sustainedForwardScrollCommitsToTheLeadingRunway() {
        let state = Self.advanced(
            .init(),
            offsets: [0, -8, -16, -24]
        )

        #expect(state.direction == .towardLaterFrames)
        #expect(
            Self.window(state.direction, 10)
                == .init(trailingViewportCount: 1, leadingViewportCount: 8)
        )
    }

    @Test func sustainedBackwardScrollCommitsToTheTrailingRunway() {
        let forward = Self.advanced(.init(), offsets: [0, -8, -16, -24])
        let reversed = Self.advanced(forward, offsets: [-16, -8, 0])

        #expect(forward.direction == .towardLaterFrames)
        #expect(reversed.direction == .towardEarlierFrames)
        #expect(
            Self.window(reversed.direction, 10)
                == .init(trailingViewportCount: 8, leadingViewportCount: 1)
        )
    }

    /// The first sample can never bias a page: no travel has been observed yet.
    @Test func theFirstSampleIsSymmetric() {
        let state = Self.advanced(.init(), offsets: [-20_000])

        #expect(state.direction == .stationary)
        #expect(Self.window(state.direction, 10).isSymmetric)
    }

    /// Idle must return to symmetric, and stay there.
    @Test func idleSamplesReturnTheWindowToSymmetric() {
        var state = Self.advanced(.init(), offsets: [0, -8, -16, -24])
        #expect(state.direction == .towardLaterFrames)

        // One duplicate body evaluation for the same input frame must NOT read
        // as "the user stopped".
        state = Self.advanced(state, offsets: [-24])
        #expect(state.direction == .towardLaterFrames)

        state = Self.advanced(state, offsets: [-24, -24])
        #expect(state.direction == .stationary)
        #expect(Self.window(state.direction, 10).isSymmetric)

        state = Self.advanced(state, offsets: [-24, -24, -24])
        #expect(state.direction == .stationary)
    }

    /// Sub-threshold jitter around a resting viewport never commits.
    @Test func subThresholdJitterKeepsTheSymmetricPage() {
        let state = Self.advanced(
            .init(),
            offsets: [-5_000, -5_002, -5_000, -5_003, -5_001, -5_000]
        )

        #expect(state.direction == .stationary)
    }

    /// Slow but steady travel accumulates instead of being discarded sample by
    /// sample, so a deliberate slow pan still gets its runway.
    @Test func slowSteadyTravelStillCommitsOnceItPassesTheThreshold() {
        var state = WaveformRetainedPageRefillDirectionState()
        var offset: CGFloat = -5_000
        for _ in 0..<5 {
            offset -= 5
            state = Self.advanced(state, offsets: [offset])
        }

        // 25pt of accumulated travel on a 1_000pt viewport passes the 2% commit
        // threshold even though no single sample did.
        #expect(state.direction == .towardLaterFrames)
    }

    /// A frame jump / seek / programmatic recenter is not a scroll: it must
    /// re-anchor symmetrically instead of biasing a page the user never
    /// scrolled toward.
    @Test func aFullViewportJumpReAnchorsSymmetrically() {
        let scrolled = Self.advanced(.init(), offsets: [0, -8, -16, -24])
        let jumped = Self.advanced(scrolled, offsets: [-40_000])

        #expect(scrolled.direction == .towardLaterFrames)
        #expect(jumped.direction == .stationary)
        #expect(Self.window(jumped.direction, 10).isSymmetric)
    }

    /// Zoom and rotation change the content/viewport geometry, so previous
    /// offsets are no longer comparable.
    @Test func geometryChangeResetsTheDirectionToSymmetric() {
        let scrolled = Self.advanced(.init(), offsets: [0, -8, -16, -24])
        let zoomed = Policy.advanced(
            scrolled,
            contentOffsetX: -24,
            viewportWidth: Self.viewportWidth,
            contentWidth: Self.contentWidth * 2
        )
        let rotated = Policy.advanced(
            scrolled,
            contentOffsetX: -24,
            viewportWidth: Self.viewportWidth * 0.5,
            contentWidth: Self.contentWidth
        )

        #expect(zoomed.direction == .stationary)
        #expect(rotated.direction == .stationary)
    }

    @Test func degenerateGeometryResetsTheSignal() {
        let scrolled = Self.advanced(.init(), offsets: [0, -8, -16, -24])
        for broken in [
            Policy.advanced(
                scrolled,
                contentOffsetX: .nan,
                viewportWidth: Self.viewportWidth,
                contentWidth: Self.contentWidth
            ),
            Policy.advanced(
                scrolled,
                contentOffsetX: -24,
                viewportWidth: 0,
                contentWidth: Self.contentWidth
            ),
            Policy.advanced(
                scrolled,
                contentOffsetX: -24,
                viewportWidth: Self.viewportWidth,
                contentWidth: .infinity
            )
        ] {
            #expect(broken.direction == .stationary)
            #expect(broken.anchorContentOffsetX == nil)
        }
    }

    /// iPad and iPhone must reach the same decision after the same
    /// PROPORTIONAL travel; only the point distance differs.
    @Test func padAndPhoneCommitAfterTheSameProportionalTravel() {
        for width in [CGFloat(1_366), 1_024, 834, 390] {
            let travel = width * Policy.movementViewportFraction
            let committed = Self.advanced(
                .init(),
                offsets: [0, -travel],
                viewportWidth: width,
                contentWidth: width * 80
            )
            let short = Self.advanced(
                .init(),
                offsets: [0, -(travel * 0.5)],
                viewportWidth: width,
                contentWidth: width * 80
            )

            #expect(committed.direction == .towardLaterFrames)
            #expect(short.direction == .stationary)
        }
    }

    // MARK: - tracker + retained page (the wired lane)

    /// End-to-end: a real forward scroll sequence through the tracker and the
    /// retained-page cache must refill AHEAD of the motion, and must still keep
    /// the visible viewport plus a trailing safety viewport resident.
    @Test func forwardScrollRefillsThePageAheadOfTheMotion() throws {
        let tracker = WaveformRetainedPageRefillDirectionTracker()
        let cache = WaveformRetainedRenderWindowCache()

        func resolve(visibleLeft: CGFloat) -> WaveformRetainedPixelWindow? {
            cache.resolve(
                contentOffsetX: -visibleLeft,
                viewportWidth: Self.viewportWidth,
                contentWidth: Self.contentWidth,
                isEnabled: true,
                residentViewportCount: Capacity.minimumResidentViewportCount,
                direction: tracker.direction(
                    contentOffsetX: -visibleLeft,
                    viewportWidth: Self.viewportWidth,
                    contentWidth: Self.contentWidth
                )
            )
        }

        let initial = try #require(resolve(visibleLeft: 5_900))
        // Touch-down is symmetric: 1.5 viewports on each side.
        #expect(initial.startX == 4_400)
        #expect(initial.width == 4_000)
        #expect(tracker.currentDirection == .stationary)

        var replaced: WaveformRetainedPixelWindow?
        for visibleLeft in stride(from: 6_000.0, through: 7_200.0, by: 100.0) {
            let window = try #require(resolve(visibleLeft: CGFloat(visibleLeft)))
            if window != initial {
                replaced = window
                break
            }
        }

        let biased = try #require(replaced)
        #expect(tracker.currentDirection == .towardLaterFrames)
        // Forward bias: one trailing viewport of safety, two leading.
        #expect(biased.startX == 6_200)
        #expect(biased.width == 4_000)
        #expect(biased.startX <= 7_200)
        #expect(biased.startX + biased.width >= 8_200)
        // Two leading viewports instead of the symmetric 1.5.
        #expect((biased.startX + biased.width) - 8_200 == 2_000)
    }

    @Test func backwardScrollRefillsThePageBehindTheMotion() throws {
        let tracker = WaveformRetainedPageRefillDirectionTracker()
        let cache = WaveformRetainedRenderWindowCache()

        func resolve(visibleLeft: CGFloat) -> WaveformRetainedPixelWindow? {
            cache.resolve(
                contentOffsetX: -visibleLeft,
                viewportWidth: Self.viewportWidth,
                contentWidth: Self.contentWidth,
                isEnabled: true,
                residentViewportCount: Capacity.minimumResidentViewportCount,
                direction: tracker.direction(
                    contentOffsetX: -visibleLeft,
                    viewportWidth: Self.viewportWidth,
                    contentWidth: Self.contentWidth
                )
            )
        }

        let initial = try #require(resolve(visibleLeft: 20_000))
        #expect(initial.startX == 18_500)

        var replaced: WaveformRetainedPixelWindow?
        var visibleLeft: CGFloat = 20_000
        while visibleLeft > 18_000 {
            visibleLeft -= 100
            let window = try #require(resolve(visibleLeft: visibleLeft))
            if window != initial {
                replaced = window
                break
            }
        }

        let biased = try #require(replaced)
        #expect(tracker.currentDirection == .towardEarlierFrames)
        #expect(visibleLeft == 18_700)
        // Backward bias: two viewports ahead of the motion, one behind it.
        #expect(biased.startX == 16_700)
        #expect(biased.width == 4_000)
        #expect(visibleLeft - biased.startX == 2_000)
        #expect(biased.startX + biased.width >= visibleLeft + Self.viewportWidth)
    }

    /// The direction signal must not create rebuilds: a full viewport of
    /// forward travel still stays on the touch-down page.
    @Test func directionSignalNeverReplacesAPageThatIsStillValid() throws {
        let tracker = WaveformRetainedPageRefillDirectionTracker()
        let cache = WaveformRetainedRenderWindowCache()
        var windows: Set<CGFloat> = []

        for visibleLeft in stride(from: 5_900.0, through: 6_900.0, by: 50.0) {
            let offset = -CGFloat(visibleLeft)
            let window = try #require(
                cache.resolve(
                    contentOffsetX: offset,
                    viewportWidth: Self.viewportWidth,
                    contentWidth: Self.contentWidth,
                    isEnabled: true,
                    residentViewportCount: Capacity.minimumResidentViewportCount,
                    direction: tracker.direction(
                        contentOffsetX: offset,
                        viewportWidth: Self.viewportWidth,
                        contentWidth: Self.contentWidth
                    )
                )
            )
            windows.insert(window.startX)
        }

        #expect(windows == [4_400])
    }

    // MARK: - gesture hold (build 34 waveform-lane defect)

    /// The invariant: while the retained page's raster is frozen for a gesture,
    /// its PLACEMENT may only move with the content it was rasterised for.
    ///
    /// Build 34 broke it. The commit threshold is 2% of a viewport, so the
    /// first 100pt input frame of a drag committed a direction, and the
    /// retained content layer's origin jumped by the whole pad difference
    /// (0.5 viewports at the four-viewport floor, 3.5 at the ceiling) while the
    /// content had moved 100pt. The negative control below reproduces exactly
    /// that jump; the held tracker keeps placement and content in lockstep.
    @Test func activeInteractionHoldsThePlacementToTheContentItWasRasterisedFor() {
        func originSequence(isInteractionActive: Bool) -> [CGFloat] {
            let tracker = WaveformRetainedPageRefillDirectionTracker()
            return stride(from: CGFloat(20_000), through: 21_500, by: 100).map {
                visibleLeft in
                let contentOffsetX = -visibleLeft
                let direction = tracker.direction(
                    contentOffsetX: contentOffsetX,
                    viewportWidth: Self.viewportWidth,
                    contentWidth: Self.contentWidth,
                    isInteractionActive: isInteractionActive
                )
                return TimelineRetainedContentLayerGeometry.residentWindow(
                    contentOffsetX: contentOffsetX,
                    contentWidth: Self.contentWidth,
                    viewportWidth: Self.viewportWidth,
                    residentViewportCount: Capacity.minimumResidentViewportCount,
                    direction: direction
                ).originX
            }
        }

        let held = originSequence(isInteractionActive: true)
        for index in held.indices.dropFirst() {
            // The content moved exactly 100pt per sample, so the placement may
            // move exactly 100pt per sample.
            #expect(held[index] - held[index - 1] == 100)
        }
        // Symmetric page throughout the gesture: visibleLeft - 1.5 viewports.
        #expect(held.first == 18_500)
        #expect(held.last == 20_000)

        // Negative control: the shipped build-34 behavior this fixes. One
        // 100pt input frame moved the placement by 100pt of content PLUS the
        // whole pad difference the commit introduced.
        let biased = originSequence(isInteractionActive: false)
        let biasedJump = zip(biased, biased.dropFirst())
            .map { $1 - $0 }
            .max() ?? 0
        let padDifference = Self.viewportWidth
            * (
                Capacity.trailingPaddingViewportCount(
                    residentViewportCount: Capacity.minimumResidentViewportCount
                )
                    - Capacity.trailingPaddingViewportCount(
                        residentViewportCount:
                            Capacity.minimumResidentViewportCount,
                        direction: .towardLaterFrames
                    )
            )
        #expect(padDifference == 500)
        #expect(biasedJump == 100 + padDifference)
    }

    /// The 00.00.32 half, in the same gesture: a re-placement of the waveform
    /// pixel window IS a full re-raster of a 4–10 viewport page, and during a
    /// gesture that page is the only visible waveform (the Metal scene hands
    /// over to it through `TimelineWaveformInteractionFallbackPolicy`). A
    /// direction that flips mid-drag both shortens the reversal runway to one
    /// viewport and re-places the page onto a new origin; the hold keeps the
    /// page the gesture started on.
    @Test func activeInteractionKeepsTheWaveformPageOnFewerRasters() throws {
        func placements(isInteractionActive: Bool) throws
            -> [WaveformRetainedPixelWindow] {
            let tracker = WaveformRetainedPageRefillDirectionTracker()
            let cache = WaveformRetainedRenderWindowCache()
            var resolved: [WaveformRetainedPixelWindow] = []
            let sweep =
                Array(stride(from: CGFloat(20_000), through: 21_500, by: 100))
                + Array(stride(from: CGFloat(21_400), through: 20_200, by: -100))
            for visibleLeft in sweep {
                let contentOffsetX = -visibleLeft
                let window = try #require(
                    cache.resolve(
                        contentOffsetX: contentOffsetX,
                        viewportWidth: Self.viewportWidth,
                        contentWidth: Self.contentWidth,
                        isEnabled: true,
                        residentViewportCount:
                            Capacity.minimumResidentViewportCount,
                        direction: tracker.direction(
                            contentOffsetX: contentOffsetX,
                            viewportWidth: Self.viewportWidth,
                            contentWidth: Self.contentWidth,
                            isInteractionActive: isInteractionActive
                        )
                    )
                )
                if window != resolved.last {
                    resolved.append(window)
                }
            }
            return resolved
        }

        let held = try placements(isInteractionActive: true)
        let biased = try placements(isInteractionActive: false)

        #expect(held.count == 2)
        #expect(biased.count == 3)
        #expect(held.count < biased.count)
        // The re-raster the hold removes is also the one that moved the page
        // backwards by 1.8 viewports on an input frame that scrolled 100pt.
        #expect(biased[1].startX - biased[2].startX == 1_800)
        #expect(held.allSatisfy { $0.width == 4_000 })
    }

    /// Travel performed during the gesture is consumed by the hold, so the
    /// first sample after release cannot commit a late direction (and therefore
    /// cannot re-place the page as a delayed reaction to a finished drag).
    @Test func gestureTravelNeverCommitsAfterRelease() {
        let tracker = WaveformRetainedPageRefillDirectionTracker()
        for visibleLeft in stride(from: CGFloat(20_000), through: 21_000, by: 100) {
            tracker.direction(
                contentOffsetX: -visibleLeft,
                viewportWidth: Self.viewportWidth,
                contentWidth: Self.contentWidth,
                isInteractionActive: true
            )
        }
        #expect(tracker.currentDirection == .stationary)

        // Release: the settling sample sits on the last gesture offset.
        let released = tracker.direction(
            contentOffsetX: -21_000,
            viewportWidth: Self.viewportWidth,
            contentWidth: Self.contentWidth,
            isInteractionActive: false
        )
        #expect(released == .stationary)

        // Real post-gesture navigation still earns its bias.
        var direction = released
        for visibleLeft in stride(from: CGFloat(21_100), through: 21_400, by: 100) {
            direction = tracker.direction(
                contentOffsetX: -visibleLeft,
                viewportWidth: Self.viewportWidth,
                contentWidth: Self.contentWidth,
                isInteractionActive: false
            )
        }
        #expect(direction == .towardLaterFrames)
    }

    /// A pinch commits new content geometry while the gesture is still active.
    /// The previous offsets are not comparable, so the hold must still fall
    /// back to the symmetric page instead of holding a stale direction.
    @Test func interactionHoldStillReAnchorsSymmetricallyOnAGeometryChange() {
        let scrolled = Self.advanced(.init(), offsets: [0, -8, -16, -24])
        #expect(scrolled.direction == .towardLaterFrames)

        let zoomed = Policy.advanced(
            scrolled,
            contentOffsetX: -24,
            viewportWidth: Self.viewportWidth,
            contentWidth: Self.contentWidth * 2,
            isInteractionActive: true
        )

        #expect(zoomed.direction == .stationary)
        #expect(Self.window(zoomed.direction, 10).isSymmetric)
    }

    /// Idle, playback-follow and programmatic navigation keep the shipped
    /// signal byte for byte: with no interaction active the step function is
    /// the one 00.00.32 shipped.
    @Test func idleSamplingIsByteIdenticalWithNoInteractionActive() {
        var withFlag = WaveformRetainedPageRefillDirectionState()
        var withoutFlag = WaveformRetainedPageRefillDirectionState()
        let offsets: [CGFloat] = [
            0, -8, -16, -24, -24, -24, -24, -5_000, -5_002, -5_000,
            -40_000, -40_100, -40_200, -40_200
        ]
        for offset in offsets {
            withFlag = Policy.advanced(
                withFlag,
                contentOffsetX: offset,
                viewportWidth: Self.viewportWidth,
                contentWidth: Self.contentWidth,
                isInteractionActive: false
            )
            withoutFlag = Policy.advanced(
                withoutFlag,
                contentOffsetX: offset,
                viewportWidth: Self.viewportWidth,
                contentWidth: Self.contentWidth
            )
            #expect(withFlag == withoutFlag)
        }
    }

    // MARK: - plumbing

    /// The lane that owns the retained ruler/waveform/clip page must actually
    /// feed the live signal into its refill resolve.
    @Test func waveformPanelFeedsTheLiveDirectionIntoTheRefillResolve() throws {
        let source = try refillDirectionSourceText(
            "Taption/UI/Release/WaveformPanelView.swift"
        )

        #expect(
            source.contains(
                "@State private var refillDirectionTracker =\n        WaveformRetainedPageRefillDirectionTracker()"
            )
        )
        #expect(
            source.contains(
                "direction: refillDirectionTracker.direction(\n                            contentOffsetX: layout.contentOffsetX,"
            )
        )
    }

    /// The retained content layer's placement/clip lane samples the same
    /// tracker, so it must inherit the same gesture hold. A call site that
    /// passed its own `isInteractionActive` could re-place that layer mid-drag
    /// again, which is the exact build-34 defect.
    @Test func retainedContentLayerLaneInheritsTheGestureHold() throws {
        let source = try refillDirectionSourceText(
            "Taption/UI/Release/TimelineTrackHostView.swift"
        )

        #expect(source.contains("let direction = refillDirectionTracker.direction("))
        #expect(source.contains("contentOffsetX: restingContentOffsetX"))
        #expect(source.contains("viewportWidth: viewportWidth"))
        #expect(source.contains("contentWidth: contentWidth"))
        #expect(source.contains("direction: direction"))
        #expect(source.contains("refillDirection: direction"))
        // Survives reformatting: the lane may spell the gate out, but it may
        // never opt out of the hold.
        #expect(!source.contains("isInteractionActive: false"))
    }
}

private func refillDirectionSourceText(_ path: String) throws -> String {
    let iosRoot = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent()
        .deletingLastPathComponent()
        .deletingLastPathComponent()
    return try String(
        contentsOf: iosRoot.appendingPathComponent(path),
        encoding: .utf8
    )
}
