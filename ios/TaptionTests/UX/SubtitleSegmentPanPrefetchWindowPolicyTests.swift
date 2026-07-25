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
        // span 1000: lead = 1.5 viewports (1500), trail = 0.5 viewports (500).
        let resolution = Policy.movementWindow(
            visibleRange: 10_000...10_999,
            previousWindow: nil,
            direction: .towardLaterFrames,
            recentCenterFrameDelta: 0,
            totalFrames: 108_000
        )
        #expect(resolution.range == 9_500...12_499)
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
        #expect(resolution.range == 8_500...11_499)
    }

    @Test func stationaryEscapeUsesSymmetricWindow() {
        let resolution = Policy.movementWindow(
            visibleRange: 10_000...10_999,
            previousWindow: nil,
            direction: .stationary,
            recentCenterFrameDelta: 0,
            totalFrames: 108_000
        )
        #expect(resolution.range == 9_000...11_999)
    }

    @Test func fastDragScalesPrefetchWithVelocityUpToTheCap() {
        // delta 300/tick → velocity lead 7200, capped to
        // maxSpan - visibleSpan = 5000; the cap then trims the trailing side.
        let resolution = Policy.movementWindow(
            visibleRange: 10_000...10_999,
            previousWindow: nil,
            direction: .towardLaterFrames,
            recentCenterFrameDelta: 300,
            totalFrames: 108_000
        )
        #expect(resolution.range == 10_000...15_999)
        // Prefetch reaches at least velocity * lookahead ahead of the
        // viewport, subject to the span cap.
        let leadAhead = resolution.range.upperBound - 10_999
        #expect(leadAhead == 5_000)
        let span = resolution.range.upperBound - resolution.range.lowerBound + 1
        #expect(span <= Int(Double(1_000) * Policy.maximumWindowViewportSpans))
    }

    @Test func escapeUnionsWithPreviousWindowSoJustSeenContentStaysMounted() {
        // Previous window sits behind the drag; the new window must keep it
        // (continuity) while extending ahead.
        let resolution = Policy.movementWindow(
            visibleRange: 10_000...10_999,
            previousWindow: 7_000...9_999,
            direction: .towardLaterFrames,
            recentCenterFrameDelta: 10,
            totalFrames: 108_000
        )
        #expect(resolution.range == 7_000...12_499)
        #expect(resolution.range.lowerBound <= 7_000)
        #expect(resolution.range.upperBound >= 12_499)
    }

    @Test func capTrimsTheSideOppositeTheDragDirection() {
        // Long accumulated union exceeds 6 viewports → trailing side drops,
        // fresh leading prefetch and the visible range survive.
        let resolution = Policy.movementWindow(
            visibleRange: 10_000...10_999,
            previousWindow: 0...10_500,
            direction: .towardLaterFrames,
            recentCenterFrameDelta: 200,
            totalFrames: 108_000
        )
        #expect(resolution.range == 9_800...15_799)
        let span = resolution.range.upperBound - resolution.range.lowerBound + 1
        #expect(span == Int(Double(1_000) * Policy.maximumWindowViewportSpans))
        #expect(resolution.range.lowerBound <= 10_000)
        #expect(resolution.range.upperBound > 10_999)
    }

    @Test func windowClampsToTimelineBoundsAndAlwaysContainsVisibleRange() {
        let nearStart = Policy.movementWindow(
            visibleRange: 100...1_099,
            previousWindow: nil,
            direction: .towardEarlierFrames,
            recentCenterFrameDelta: 0,
            totalFrames: 108_000
        )
        #expect(nearStart.range == 0...1_599)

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
