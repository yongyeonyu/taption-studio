import Foundation

struct TimelineScrubSeekCoalescer: Equatable, Sendable {
    var minimumPreviewInterval: TimeInterval
    private(set) var lastPreviewSeekFrame: Int?
    private var lastPreviewSeekTime: TimeInterval?

    init(minimumPreviewInterval: TimeInterval = 1.0 / 30.0) {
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

enum TimelineScrubSeekPerformancePolicy {
    static let defaultPreviewFPS = 30.0
    static let expandedLongVideoPreviewFPS = 12.0
    static let expandedVeryLongVideoPreviewFPS = 8.0
    static let expandedHugeVideoPreviewFPS = 6.0
    // Owner-reported fullscreen scrub regression fix: the 6/4 fps hard caps
    // made fit-to-view scrubbing update the video only ~4-6x/sec. The real
    // seek governor is now completion-based in-flight coalescing in
    // VideoPlaybackUXController.scrubSeek, so these interval caps act only
    // as an upper-bound safety net matching the default scrub cadence.
    static let globalCanvasOverviewPreviewFPS = 30.0
    static let globalCanvasOverviewLongVideoPreviewFPS = 15.0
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
