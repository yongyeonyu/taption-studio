import Testing
@testable import Taption

/// The runway is now resolved from the live tier/byte budget, so every test
/// here supplies `maximumWindowViewportSpans` explicitly instead of reading the
/// governor. The synthetic timeline is 30 viewports wide so a full ten-page
/// runway is a real bounded window rather than the whole content.
@MainActor
struct TimelineSegmentMaterializationWindowCacheTests {
    private static let fullCapacitySpans = SubtitleSegmentPanPrefetchWindowPolicy
        .maximumWindowViewportSpans

    @Test func smallPanReusesWindowWhileKeepingViewportCovered() {
        let cache = SubtitleSegmentMaterializationWindowCache()
        let firstLayout = layout(offsetX: -12_000)
        let secondLayout = layout(offsetX: -12_020)
        let first = cache.resolve(
            layout: firstLayout,
            totalFrames: 108_000,
            isMovementInFlight: true,
            maximumWindowViewportSpans: Self.fullCapacitySpans
        )
        let second = cache.resolve(
            layout: secondLayout,
            totalFrames: 108_000,
            isMovementInFlight: true,
            maximumWindowViewportSpans: Self.fullCapacitySpans
        )
        let visible = secondLayout.visibleFrameRange(totalFrames: 108_000)

        #expect(first == second)
        #expect(second.lowerBound <= visible.lowerBound)
        #expect(second.upperBound >= visible.upperBound)
    }

    @Test func largePanMovesWindowWithoutDroppingVisibleFrames() {
        let cache = SubtitleSegmentMaterializationWindowCache()
        let first = cache.resolve(
            layout: layout(offsetX: -3_000),
            totalFrames: 108_000,
            isMovementInFlight: true,
            maximumWindowViewportSpans: Self.fullCapacitySpans
        )
        let movedLayout = layout(offsetX: -18_000)
        let moved = cache.resolve(
            layout: movedLayout,
            totalFrames: 108_000,
            isMovementInFlight: true,
            maximumWindowViewportSpans: Self.fullCapacitySpans
        )
        let visible = movedLayout.visibleFrameRange(totalFrames: 108_000)

        #expect(first != moved)
        #expect(moved.lowerBound <= visible.lowerBound)
        #expect(moved.upperBound >= visible.upperBound)
    }

    @Test func movementWindowRetainsTenViewportsAtFullCapacityBudget() {
        let cache = SubtitleSegmentMaterializationWindowCache()
        let targetLayout = layout(offsetX: -12_000)
        let resolved = cache.resolve(
            layout: targetLayout,
            totalFrames: 108_000,
            isMovementInFlight: true,
            cacheSheddingLevel: .none,
            maximumWindowViewportSpans: Self.fullCapacitySpans
        )
        let visible = targetLayout.visibleFrameRange(totalFrames: 108_000)

        #expect(Self.fullCapacitySpans == 10)
        #expect(resolved.count == visible.count * 10)
    }

    @Test func warningMemoryBudgetRetainsFiveViewports() {
        let cache = SubtitleSegmentMaterializationWindowCache()
        let targetLayout = layout(offsetX: -12_000)
        let resolved = cache.resolve(
            layout: targetLayout,
            totalFrames: 108_000,
            isMovementInFlight: true,
            cacheSheddingLevel: .trimHalf
        )
        let visible = targetLayout.visibleFrameRange(totalFrames: 108_000)

        #expect(resolved.count == visible.count * 5)
    }

    @Test func settledWindowKeepsTenPageRunwayWarmBeforeFirstDrag() {
        let cache = SubtitleSegmentMaterializationWindowCache()
        let targetLayout = layout(offsetX: -12_000)
        let settled = cache.resolve(
            layout: targetLayout,
            totalFrames: 108_000,
            isMovementInFlight: false,
            cacheSheddingLevel: .none,
            maximumWindowViewportSpans: Self.fullCapacitySpans
        )
        let visible = targetLayout.visibleFrameRange(totalFrames: 108_000)

        #expect(settled.lowerBound <= visible.lowerBound)
        #expect(settled.upperBound >= visible.upperBound)
        #expect(settled.count == visible.count * 10)

        let firstDrag = cache.resolve(
            layout: targetLayout,
            totalFrames: 108_000,
            isMovementInFlight: true,
            cacheSheddingLevel: .none,
            maximumWindowViewportSpans: Self.fullCapacitySpans
        )
        #expect(firstDrag == settled)
    }

    @Test func immutableRetainedPagePacketOwnsTheMaterializedFrameInterval() {
        let cache = SubtitleSegmentMaterializationWindowCache()
        let packetRange = 31_250...47_500
        let layout = TimelineViewportLayout(
            viewportWidth: 1_000,
            contentWidth: 30_000,
            contentOffsetX: -12_000,
            playheadContentX: 15_000,
            playheadScreenX: 3_000,
            isPlayheadVisible: false,
            retainedPageResolution: TimelineRetainedContentLayerResolution(
                window: TimelineRetainedContentLayerWindow(
                    originX: 8_000,
                    width: 6_000
                ),
                totalFrames: 108_000,
                residentViewportCount: 6,
                refillDirection: .towardLaterFrames,
                refillTrackerOwnerID: "perf-001-test",
                generation: 17,
                frameRange: packetRange
            )
        )

        let resolved = cache.resolve(
            layout: layout,
            totalFrames: 108_000,
            isMovementInFlight: true,
            maximumWindowViewportSpans: 4
        )

        #expect(resolved == packetRange)
    }

    @Test func sameGenerationWithDifferentPacketRangeIsARefill() {
        let first = TimelineRetainedContentLayerResolution(
            window: TimelineRetainedContentLayerWindow(
                originX: 1_000,
                width: 4_000
            ),
            totalFrames: 108_000,
            residentViewportCount: 4,
            refillDirection: .stationary,
            refillTrackerOwnerID: "owner",
            generation: 7,
            frameRange: 3_600...18_000
        )
        let inconsistentCandidate =
            TimelineRetainedContentLayerResolution(
                window: TimelineRetainedContentLayerWindow(
                    originX: 2_000,
                    width: 4_000
                ),
                totalFrames: 108_000,
                residentViewportCount: 4,
                refillDirection: .stationary,
                refillTrackerOwnerID: "owner",
                generation: 7,
                frameRange: 7_200...21_600
            )

        #expect(
            SubtitleSegmentMaterializationWindowCache
                .didRefillRetainedPage(
                    previous: first,
                    candidate: inconsistentCandidate
                )
        )
        #expect(
            !SubtitleSegmentMaterializationWindowCache
                .didRefillRetainedPage(
                    previous: first,
                    candidate: first
                )
        )
    }

    private func layout(offsetX: CGFloat) -> TimelineViewportLayout {
        TimelineViewportLayout(
            viewportWidth: 1_000,
            contentWidth: 30_000,
            contentOffsetX: offsetX,
            playheadContentX: 15_000,
            playheadScreenX: 15_000 + offsetX,
            isPlayheadVisible: false
        )
    }
}
