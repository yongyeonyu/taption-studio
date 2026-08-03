import Testing
@testable import Taption

@MainActor
struct TimelineSegmentMaterializationWindowCacheTests {
    @Test func smallPanReusesWindowWhileKeepingViewportCovered() {
        let cache = SubtitleSegmentMaterializationWindowCache()
        let firstLayout = layout(offsetX: -2_000)
        let secondLayout = layout(offsetX: -2_020)
        let first = cache.resolve(
            layout: firstLayout,
            totalFrames: 108_000,
            isMovementInFlight: true
        )
        let second = cache.resolve(
            layout: secondLayout,
            totalFrames: 108_000,
            isMovementInFlight: true
        )
        let visible = secondLayout.visibleFrameRange(totalFrames: 108_000)

        #expect(first == second)
        #expect(second.lowerBound <= visible.lowerBound)
        #expect(second.upperBound >= visible.upperBound)
    }

    @Test func largePanMovesWindowWithoutDroppingVisibleFrames() {
        let cache = SubtitleSegmentMaterializationWindowCache()
        let first = cache.resolve(
            layout: layout(offsetX: -1_000),
            totalFrames: 108_000,
            isMovementInFlight: true
        )
        let movedLayout = layout(offsetX: -6_000)
        let moved = cache.resolve(
            layout: movedLayout,
            totalFrames: 108_000,
            isMovementInFlight: true
        )
        let visible = movedLayout.visibleFrameRange(totalFrames: 108_000)

        #expect(first != moved)
        #expect(moved.lowerBound <= visible.lowerBound)
        #expect(moved.upperBound >= visible.upperBound)
    }

    @Test func movementWindowRetainsEightViewportsAtNormalMemoryBudget() {
        let cache = SubtitleSegmentMaterializationWindowCache()
        let targetLayout = layout(offsetX: -3_000)
        let resolved = cache.resolve(
            layout: targetLayout,
            totalFrames: 108_000,
            isMovementInFlight: true,
            cacheSheddingLevel: .none
        )
        let visible = targetLayout.visibleFrameRange(totalFrames: 108_000)

        #expect(resolved.count == visible.count * 8)
    }

    @Test func warningMemoryBudgetRetainsFiveViewports() {
        let cache = SubtitleSegmentMaterializationWindowCache()
        let targetLayout = layout(offsetX: -3_000)
        let resolved = cache.resolve(
            layout: targetLayout,
            totalFrames: 108_000,
            isMovementInFlight: true,
            cacheSheddingLevel: .trimHalf
        )
        let visible = targetLayout.visibleFrameRange(totalFrames: 108_000)

        #expect(resolved.count == visible.count * 5)
    }

    @Test func settledWindowKeepsEightPageRunwayWarmBeforeFirstDrag() {
        let cache = SubtitleSegmentMaterializationWindowCache()
        let targetLayout = layout(offsetX: -3_000)
        let settled = cache.resolve(
            layout: targetLayout,
            totalFrames: 108_000,
            isMovementInFlight: false,
            cacheSheddingLevel: .none
        )
        let visible = targetLayout.visibleFrameRange(totalFrames: 108_000)

        #expect(settled.lowerBound <= visible.lowerBound)
        #expect(settled.upperBound >= visible.upperBound)
        #expect(settled.count == visible.count * 8)

        let firstDrag = cache.resolve(
            layout: targetLayout,
            totalFrames: 108_000,
            isMovementInFlight: true,
            cacheSheddingLevel: .none
        )
        #expect(firstDrag == settled)
    }

    private func layout(offsetX: CGFloat) -> TimelineViewportLayout {
        TimelineViewportLayout(
            viewportWidth: 1_000,
            contentWidth: 10_000,
            contentOffsetX: offsetX,
            playheadContentX: 5_000,
            playheadScreenX: 5_000 + offsetX,
            isPlayheadVisible: false
        )
    }
}
