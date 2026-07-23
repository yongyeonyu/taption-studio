import Foundation

struct TimelineScrubSeekCoalescer: Equatable, Sendable {
    var minimumPreviewInterval: TimeInterval
    private(set) var lastPreviewSeekFrame: Int?
    private var lastPreviewSeekTime: TimeInterval?

    init(minimumPreviewInterval: TimeInterval = 1.0 / Double(PlaybackRefreshClock.supportedDisplayFPS())) {
        self.minimumPreviewInterval = max(0, minimumPreviewInterval)
    }

    mutating func shouldSeek(
        frame: Int,
        finished: Bool,
        now: TimeInterval,
        minimumPreviewInterval overrideMinimumPreviewInterval: TimeInterval? = nil,
        minimumPreviewFrameDelta: Int = 1
    ) -> Bool {
        guard !finished else {
            reset()
            return true
        }
        if let lastPreviewSeekFrame {
            let requiredFrameDelta = max(1, minimumPreviewFrameDelta)
            guard abs(lastPreviewSeekFrame - frame) >= requiredFrameDelta else {
                return false
            }
        }
        guard let lastPreviewSeekTime else {
            record(frame: frame, now: now)
            return true
        }
        let interval = resolvedMinimumPreviewInterval(overrideMinimumPreviewInterval)
        guard now - lastPreviewSeekTime >= interval else {
            return false
        }
        record(frame: frame, now: now)
        return true
    }

    mutating func reset() {
        lastPreviewSeekFrame = nil
        lastPreviewSeekTime = nil
    }

    private mutating func record(frame: Int, now: TimeInterval) {
        lastPreviewSeekFrame = frame
        lastPreviewSeekTime = now
    }

    private func resolvedMinimumPreviewInterval(_ overrideMinimumPreviewInterval: TimeInterval?) -> TimeInterval {
        guard let overrideMinimumPreviewInterval, overrideMinimumPreviewInterval.isFinite else {
            return max(0, minimumPreviewInterval)
        }
        return max(0, overrideMinimumPreviewInterval)
    }
}

struct TimelineScrubTelemetrySummary: Equatable, Sendable {
    let intermediateTickCount: Int
    let intermediateSeekCount: Int
    let firstTargetFrame: Int
    let lastTargetFrame: Int
    let minimumTargetFrame: Int
    let maximumTargetFrame: Int
    let finalTargetFrame: Int

    var intermediateCoalescedCount: Int {
        max(0, intermediateTickCount - intermediateSeekCount)
    }

    var replacedDiagnosticRecordCount: Int {
        intermediateSeekCount * 2
    }
}

/// Allocation-free gesture telemetry retained in memory until release.
///
/// Intermediate timeline ticks used to encode and append two JSON records per
/// preview seek. The exact release still emits its detailed records; this
/// accumulator replaces the hot-loop records with one bounded summary.
struct TimelineScrubTelemetryAccumulator: Equatable, Sendable {
    private(set) var intermediateTickCount = 0
    private(set) var intermediateSeekCount = 0
    private var firstTargetFrame: Int?
    private var lastTargetFrame: Int?
    private var minimumTargetFrame: Int?
    private var maximumTargetFrame: Int?

    mutating func recordIntermediateTick(targetFrame: Int) {
        intermediateTickCount += 1
        firstTargetFrame = firstTargetFrame ?? targetFrame
        lastTargetFrame = targetFrame
        minimumTargetFrame = min(minimumTargetFrame ?? targetFrame, targetFrame)
        maximumTargetFrame = max(maximumTargetFrame ?? targetFrame, targetFrame)
    }

    mutating func recordIntermediateSeek() {
        intermediateSeekCount += 1
    }

    mutating func finish(finalTargetFrame: Int) -> TimelineScrubTelemetrySummary? {
        guard intermediateTickCount > 0,
              let firstTargetFrame,
              let lastTargetFrame,
              let minimumTargetFrame,
              let maximumTargetFrame else {
            reset()
            return nil
        }
        let summary = TimelineScrubTelemetrySummary(
            intermediateTickCount: intermediateTickCount,
            intermediateSeekCount: intermediateSeekCount,
            firstTargetFrame: firstTargetFrame,
            lastTargetFrame: lastTargetFrame,
            minimumTargetFrame: minimumTargetFrame,
            maximumTargetFrame: maximumTargetFrame,
            finalTargetFrame: finalTargetFrame
        )
        reset()
        return summary
    }

    mutating func reset() {
        intermediateTickCount = 0
        intermediateSeekCount = 0
        firstTargetFrame = nil
        lastTargetFrame = nil
        minimumTargetFrame = nil
        maximumTargetFrame = nil
    }
}

enum TimelineScrubSeekPerformancePolicy {
    static let defaultPreviewFPS = Double(PlaybackRefreshClock.maximumDisplayFPS)
    static let expandedLongVideoPreviewFPS = 12.0
    static let expandedVeryLongVideoPreviewFPS = 8.0
    static let expandedHugeVideoPreviewFPS = 6.0
    // Owner-reported fullscreen scrub regression fix: fit/global-canvas
    // scrubbing should pace to the panel's maximum refresh rate. Decode
    // pressure is handled by in-flight seek coalescing, not a 30 Hz cap.
    static let globalCanvasOverviewPreviewFPS = Double(PlaybackRefreshClock.maximumDisplayFPS)
    static let globalCanvasOverviewLongVideoPreviewFPS = Double(PlaybackRefreshClock.maximumDisplayFPS)
    static let longVideoDuration: TimeInterval = 10 * 60
    static let veryLongVideoDuration: TimeInterval = 30 * 60
    static let hugeVideoDuration: TimeInterval = 60 * 60

    static func minimumPreviewInterval(
        videoDuration: TimeInterval,
        isTimelineExpanded: Bool,
        isGlobalCanvasOverview: Bool = false,
        displayFPS: Int = PlaybackRefreshClock.supportedDisplayFPS()
    ) -> TimeInterval {
        1.0 / previewFPS(
            videoDuration: videoDuration,
            isTimelineExpanded: isTimelineExpanded,
            isGlobalCanvasOverview: isGlobalCanvasOverview,
            displayFPS: displayFPS
        )
    }

    static func previewFPS(
        videoDuration: TimeInterval,
        isTimelineExpanded: Bool,
        isGlobalCanvasOverview: Bool = false,
        displayFPS: Int = PlaybackRefreshClock.supportedDisplayFPS()
    ) -> Double {
        let displayBound = max(1.0, Double(PlaybackRefreshClock.normalizedDisplayFPS(displayFPS)))
        let duration = videoDuration.isFinite ? max(0, videoDuration) : 0
        if isGlobalCanvasOverview {
            let fps = duration >= longVideoDuration
                ? globalCanvasOverviewLongVideoPreviewFPS
                : globalCanvasOverviewPreviewFPS
            return min(fps, displayBound)
        }

        guard isTimelineExpanded else {
            return min(defaultPreviewFPS, displayBound)
        }

        if duration >= hugeVideoDuration {
            return min(expandedHugeVideoPreviewFPS, displayBound)
        }
        if duration >= veryLongVideoDuration {
            return min(expandedVeryLongVideoPreviewFPS, displayBound)
        }
        if duration >= longVideoDuration {
            return min(expandedLongVideoPreviewFPS, displayBound)
        }
        return min(defaultPreviewFPS, displayBound)
    }

    static func minimumPreviewFrameDelta(
        fps: Double,
        isGlobalCanvasOverview: Bool
    ) -> Int {
        // Every visually meaningful frame move may seek; in-flight
        // coalescing (not a coarse frame delta) absorbs decode pressure.
        // The old overview delta of >= 6-10 frames made the fullscreen
        // scrub preview visibly skip.
        _ = isGlobalCanvasOverview
        _ = fps
        return 1
    }
}
