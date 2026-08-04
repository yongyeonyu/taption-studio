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
