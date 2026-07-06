import Foundation

nonisolated enum TimelineRenderPerformanceTuning {
    nonisolated enum WaveformColumnMode: String {
        case baseline
        case optimizedLegacy = "optimized_legacy"
        case optimized
    }

    nonisolated static let defaultUsesSubtitleSegmentDrawingGroup = false
    nonisolated static let defaultUsesSubtitleStaticRenderDiagnosticsLogging = true
    nonisolated static let defaultUsesAsyncWaveformCanvas = false
    nonisolated static let defaultUsesAsyncTimelineRulerCanvas = false
    nonisolated static let postSTTPlaybackRenderClockDisplayFPS = 30
    nonisolated static let postSTTPlaybackRenderClockStartDelay: TimeInterval = 0
    nonisolated static let postSTTPlaybackVisualActivationDelay: TimeInterval = 0

    private static let deferralStateLock = NSLock()
    nonisolated(unsafe) private static var subtitleStaticRenderDiagnosticsSuppressedUntilUptime: TimeInterval = 0
    nonisolated(unsafe) private static var playbackRenderClockThrottledUntilUptime: TimeInterval = 0
    nonisolated(unsafe) private static var playbackRenderClockDeferredUntilUptime: TimeInterval = 0
    nonisolated(unsafe) private static var playbackTimeUpdatesDeferredUntilUptime: TimeInterval = 0

    nonisolated static let usesSubtitleSegmentDrawingGroup = boolValue(
        name: "AISS_SUBTITLE_SEGMENT_DRAWING_GROUP",
        defaultValue: defaultUsesSubtitleSegmentDrawingGroup
    )

    private nonisolated static let envUsesSubtitleStaticRenderDiagnosticsLogging = boolValue(
        name: "AISS_SUBTITLE_STATIC_RENDER_DIAGNOSTICS",
        defaultValue: defaultUsesSubtitleStaticRenderDiagnosticsLogging
    )

    /// Hybrid gate: frozen env flag AND the runtime suppression setpoint
    /// (Whisper prewarm suppresses diagnostics for a window; that half stays
    /// behind the cross-thread lock by design).
    nonisolated static var usesSubtitleStaticRenderDiagnosticsLogging: Bool {
        guard envUsesSubtitleStaticRenderDiagnosticsLogging else {
            return false
        }
        deferralStateLock.lock()
        let suppressedUntil = subtitleStaticRenderDiagnosticsSuppressedUntilUptime
        deferralStateLock.unlock()
        return ProcessInfo.processInfo.systemUptime >= suppressedUntil
    }

    nonisolated static func suppressSubtitleStaticRenderDiagnostics(until uptime: TimeInterval) {
        deferralStateLock.lock()
        subtitleStaticRenderDiagnosticsSuppressedUntilUptime = max(
            subtitleStaticRenderDiagnosticsSuppressedUntilUptime,
            uptime
        )
        deferralStateLock.unlock()
    }

    nonisolated static func throttlePlaybackRenderClock(until uptime: TimeInterval) {
        deferralStateLock.lock()
        playbackRenderClockThrottledUntilUptime = max(
            playbackRenderClockThrottledUntilUptime,
            uptime
        )
        deferralStateLock.unlock()
    }

    nonisolated static func deferPlaybackRenderClockStart(until uptime: TimeInterval) {
        deferralStateLock.lock()
        playbackRenderClockDeferredUntilUptime = max(
            playbackRenderClockDeferredUntilUptime,
            uptime
        )
        deferralStateLock.unlock()
    }

    nonisolated static func shouldDeferPlaybackRenderClockStart(
        now: TimeInterval = ProcessInfo.processInfo.systemUptime
    ) -> Bool {
        deferralStateLock.lock()
        let deferredUntil = playbackRenderClockDeferredUntilUptime
        deferralStateLock.unlock()
        return now < deferredUntil
    }

    nonisolated static func deferPlaybackTimeUpdates(until uptime: TimeInterval) {
        deferralStateLock.lock()
        playbackTimeUpdatesDeferredUntilUptime = max(
            playbackTimeUpdatesDeferredUntilUptime,
            uptime
        )
        deferralStateLock.unlock()
    }

    nonisolated static func shouldDeferPlaybackTimeUpdates(
        now: TimeInterval = ProcessInfo.processInfo.systemUptime
    ) -> Bool {
        deferralStateLock.lock()
        let deferredUntil = playbackTimeUpdatesDeferredUntilUptime
        deferralStateLock.unlock()
        return now < deferredUntil
    }

    nonisolated static func playbackRenderClockDisplayFPS(
        baseDisplayFPS: Int,
        now: TimeInterval = ProcessInfo.processInfo.systemUptime
    ) -> Int {
        let normalizedBase = max(1, baseDisplayFPS)
        deferralStateLock.lock()
        let throttledUntil = playbackRenderClockThrottledUntilUptime
        deferralStateLock.unlock()
        guard now < throttledUntil else {
            return normalizedBase
        }
        return max(1, min(normalizedBase, postSTTPlaybackRenderClockDisplayFPS))
    }

    nonisolated static let usesAsyncWaveformCanvas = boolValue(
        name: "AISS_ASYNC_WAVEFORM_CANVAS",
        defaultValue: defaultUsesAsyncWaveformCanvas
    )

    nonisolated static let usesAsyncTimelineRulerCanvas = boolValue(
        name: "AISS_ASYNC_TIMELINE_RULER_CANVAS",
        defaultValue: defaultUsesAsyncTimelineRulerCanvas
    )

    nonisolated static let subtitleRenderWindowMarginFactor = doubleValue(
        name: "AISS_SUBTITLE_RENDER_MARGIN_FACTOR",
        defaultValue: 0.28,
        range: 0.2...0.8
    )

    nonisolated static let waveformColumnMode: WaveformColumnMode = {
        guard let rawValue = environmentValue("AISS_WAVEFORM_COLUMNS_MODE"),
              let mode = WaveformColumnMode(rawValue: rawValue) else {
            return .optimized
        }
        return mode
    }()

    private nonisolated static func boolValue(name: String, defaultValue: Bool) -> Bool {
        guard let rawValue = environmentValue(name) else {
            return defaultValue
        }
        switch rawValue.lowercased() {
        case "1", "true", "yes", "on":
            return true
        case "0", "false", "no", "off":
            return false
        default:
            return defaultValue
        }
    }

    private nonisolated static func doubleValue(
        name: String,
        defaultValue: Double,
        range: ClosedRange<Double>
    ) -> Double {
        guard let rawValue = environmentValue(name),
              let value = Double(rawValue),
              value.isFinite else {
            return defaultValue
        }
        return min(range.upperBound, max(range.lowerBound, value))
    }

    private nonisolated static func environmentValue(_ name: String) -> String? {
        guard let value = getenv(name) else { return nil }
        return String(cString: value)
    }
}
