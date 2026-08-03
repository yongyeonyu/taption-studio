import Testing

@testable import Taption

/// Owner directive 2026-07-26: during a pan drag the subtitle materialization
/// window must keep segments continuously visible — prefetch ahead of the
/// drag, keep just-seen content mounted, stay bounded.
struct SubtitleSegmentPanPrefetchWindowPolicyTests {
    private typealias Policy = SubtitleSegmentPanPrefetchWindowPolicy

    @Test func previousWindowContainingVisibleRangeIsReusedUntouched() {
        let resolution = Policy.movementWindow(
            visibleRange: 10_000...10_999,
            previousWindow: 9_000...12_000,
            direction: .towardLaterFrames,
            recentCenterFrameDelta: 50,
            totalFrames: 108_000
        )
        #expect(resolution.range == 9_000...12_000)
        #expect(resolution.reusedPreviousWindow)
    }

    @Test func escapeTowardLaterFramesPrefetchesAheadWithTrailingRetention() {
        // Normal-memory runway: visible 1 + trailing 1.5 + leading 5.5 = 8.
        let resolution = Policy.movementWindow(
            visibleRange: 10_000...10_999,
            previousWindow: nil,
            direction: .towardLaterFrames,
            recentCenterFrameDelta: 0,
            totalFrames: 108_000
        )
        #expect(resolution.range == 8_500...16_499)
        #expect(!resolution.reusedPreviousWindow)
    }

    @Test func escapeTowardEarlierFramesMirrorsThePrefetch() {
        let resolution = Policy.movementWindow(
            visibleRange: 10_000...10_999,
            previousWindow: nil,
            direction: .towardEarlierFrames,
            recentCenterFrameDelta: 0,
            totalFrames: 108_000
        )
        #expect(resolution.range == 4_500...12_499)
    }

    @Test func stationaryEscapeUsesSymmetricWindow() {
        let resolution = Policy.movementWindow(
            visibleRange: 10_000...10_999,
            previousWindow: nil,
            direction: .stationary,
            recentCenterFrameDelta: 0,
            totalFrames: 108_000
        )
        #expect(resolution.range == 6_500...14_499)
    }

    @Test func fastDragScalesPrefetchWithVelocityUpToTheCap() {
        // delta 300/tick → velocity lead 7200, capped to
        // maxSpan - visibleSpan = 7000; the cap then trims the trailing side.
        let resolution = Policy.movementWindow(
            visibleRange: 10_000...10_999,
            previousWindow: nil,
            direction: .towardLaterFrames,
            recentCenterFrameDelta: 300,
            totalFrames: 108_000
        )
        #expect(resolution.range == 10_000...17_999)
        // Prefetch reaches at least velocity * lookahead ahead of the
        // viewport, subject to the span cap.
        let leadAhead = resolution.range.upperBound - 10_999
        #expect(leadAhead == 7_000)
        let span = resolution.range.upperBound - resolution.range.lowerBound + 1
        #expect(span <= Int(Double(1_000) * Policy.maximumWindowViewportSpans))
    }

    @Test func escapeUnionsWithPreviousWindowSoJustSeenContentStaysMounted() {
        // Previous content participates in the continuity union, then the
        // bounded runway trims only the far trailing side while keeping the
        // viewport and its directional leading pages resident.
        let resolution = Policy.movementWindow(
            visibleRange: 10_000...10_999,
            previousWindow: 7_000...9_999,
            direction: .towardLaterFrames,
            recentCenterFrameDelta: 10,
            totalFrames: 108_000
        )
        #expect(resolution.range == 8_500...16_499)
        #expect(resolution.range.lowerBound <= 9_999)
        #expect(resolution.range.upperBound >= 16_499)
    }

    @Test func capTrimsTheSideOppositeTheDragDirection() {
        // Long accumulated union exceeds 8 viewports → trailing side drops,
        // fresh leading prefetch and the visible range survive.
        let resolution = Policy.movementWindow(
            visibleRange: 10_000...10_999,
            previousWindow: 0...10_500,
            direction: .towardLaterFrames,
            recentCenterFrameDelta: 200,
            totalFrames: 108_000
        )
        #expect(resolution.range == 8_500...16_499)
        let span = resolution.range.upperBound - resolution.range.lowerBound + 1
        #expect(span == Int(Double(1_000) * Policy.maximumWindowViewportSpans))
        #expect(resolution.range.lowerBound <= 10_000)
        #expect(resolution.range.upperBound > 10_999)
    }

    @Test func directionalSafetyRefillEvictsAndAddsExactlyOneViewport() {
        let resolution = Policy.movementWindow(
            visibleRange: 15_000...15_999,
            previousWindow: 8_000...15_999,
            direction: .towardLaterFrames,
            recentCenterFrameDelta: 120,
            totalFrames: 108_000
        )

        #expect(resolution.range == 9_000...16_999)
        #expect(resolution.evictedRange == 8_000...8_999)
        #expect(resolution.refilledRange == 16_000...16_999)
        #expect(resolution.didRefillDirectionalPage)
        #expect(!resolution.reusedPreviousWindow)
    }

    @Test func directionalSafetyRefillMirrorsTowardEarlierFrames() {
        let resolution = Policy.movementWindow(
            visibleRange: 8_000...8_999,
            previousWindow: 8_000...15_999,
            direction: .towardEarlierFrames,
            recentCenterFrameDelta: -120,
            totalFrames: 108_000
        )

        #expect(resolution.range == 7_000...14_999)
        #expect(resolution.evictedRange == 15_000...15_999)
        #expect(resolution.refilledRange == 7_000...7_999)
        #expect(resolution.didRefillDirectionalPage)
    }

    @Test func adaptiveMemoryBudgetKeepsFiveToEightPagesWhenCapacityAllows() {
        #expect(
            Policy.maximumWindowViewportSpans(cacheSheddingLevel: .none) == 8
        )
        #expect(
            Policy.maximumWindowViewportSpans(cacheSheddingLevel: .trimHalf) == 5
        )
        #expect(
            Policy.maximumWindowViewportSpans(cacheSheddingLevel: .purgeAll) == 2
        )
    }

    @Test func memoryPressureShrinksAnExistingEightPageWindowImmediately() {
        let resolution = Policy.movementWindow(
            visibleRange: 12_000...12_999,
            previousWindow: 8_000...15_999,
            direction: .towardLaterFrames,
            recentCenterFrameDelta: 20,
            totalFrames: 108_000,
            maximumWindowViewportSpans: Policy.warningWindowViewportSpans
        )

        #expect(resolution.range.count == 5_000)
        #expect(resolution.range.contains(12_000))
        #expect(resolution.range.contains(12_999))
    }

    @Test func windowClampsToTimelineBoundsAndAlwaysContainsVisibleRange() {
        let nearStart = Policy.movementWindow(
            visibleRange: 100...1_099,
            previousWindow: nil,
            direction: .towardEarlierFrames,
            recentCenterFrameDelta: 0,
            totalFrames: 108_000
        )
        #expect(nearStart.range == 0...7_999)

        let nearEnd = Policy.movementWindow(
            visibleRange: 100...1_099,
            previousWindow: nil,
            direction: .towardLaterFrames,
            recentCenterFrameDelta: 0,
            totalFrames: 1_200
        )
        #expect(nearEnd.range.lowerBound >= 0)
        #expect(nearEnd.range.upperBound <= 1_200)
        #expect(nearEnd.range.lowerBound <= 100)
        #expect(nearEnd.range.upperBound >= 1_099)
    }
}
