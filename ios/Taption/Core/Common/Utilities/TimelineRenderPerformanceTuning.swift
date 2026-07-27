import Foundation

nonisolated enum TimelineRenderPerformanceTuning {
    nonisolated enum WaveformColumnMode: String {
        case baseline
        case optimizedLegacy = "optimized_legacy"
        case optimized
    }

    /// Static subtitle fills and already-rasterized text tiles are bounded to
    /// one four-viewport page, so keep that page as a Metal-backed drawing
    /// group. Dynamic selection/trim chrome remains outside this texture.
    nonisolated static let defaultUsesSubtitleSegmentDrawingGroup = true
    /// The ruler, waveform and clip-box canvases are also bounded to the same
    /// four-viewport resident page. Materialize each static page as its own
    /// Metal surface before live translation starts so Core Animation never
    /// has to rasterize a newly exposed strip during a drag.
    nonisolated static let defaultUsesTimelineRulerDrawingGroup = true
    nonisolated static let defaultUsesTimelineWaveformDrawingGroup = true
    nonisolated static let defaultUsesTimelineClipBoxDrawingGroup = true
    nonisolated static let defaultUsesSubtitleStaticRenderDiagnosticsLogging = true
    nonisolated static let defaultUsesAsyncWaveformCanvas = false
    nonisolated static let defaultUsesAsyncTimelineRulerCanvas = false
    nonisolated static let postSTTPlaybackRenderClockStartDelay: TimeInterval = 0
    nonisolated static let postSTTPlaybackVisualActivationDelay: TimeInterval = 0

    private static let deferralStateLock = NSLock()
    nonisolated(unsafe) private static var subtitleStaticRenderDiagnosticsSuppressedUntilUptime: TimeInterval = 0
    nonisolated(unsafe) private static var playbackRenderClockDeferredUntilUptime: TimeInterval = 0
    nonisolated(unsafe) private static var playbackTimeUpdatesDeferredUntilUptime: TimeInterval = 0

    nonisolated static let usesSubtitleSegmentDrawingGroup = boolValue(
        name: "AISS_SUBTITLE_SEGMENT_DRAWING_GROUP",
        defaultValue: defaultUsesSubtitleSegmentDrawingGroup
    )

    nonisolated static let usesTimelineRulerDrawingGroup = boolValue(
        name: "AISS_TIMELINE_RULER_DRAWING_GROUP",
        defaultValue: defaultUsesTimelineRulerDrawingGroup
    )

    nonisolated static let usesTimelineWaveformDrawingGroup = boolValue(
        name: "AISS_TIMELINE_WAVEFORM_DRAWING_GROUP",
        defaultValue: defaultUsesTimelineWaveformDrawingGroup
    )

    nonisolated static let usesTimelineClipBoxDrawingGroup = boolValue(
        name: "AISS_TIMELINE_CLIP_BOX_DRAWING_GROUP",
        defaultValue: defaultUsesTimelineClipBoxDrawingGroup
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
        now _: TimeInterval = ProcessInfo.processInfo.systemUptime
    ) -> Int {
        // Runtime optimization must preserve the device's refresh ceiling.
        // Reduce presentation detail and offscreen work instead of installing
        // a software 30-fps cap after recognition.
        return max(1, baseDisplayFPS)
    }

    nonisolated static let usesAsyncWaveformCanvas = boolValue(
        name: "AISS_ASYNC_WAVEFORM_CANVAS",
        defaultValue: defaultUsesAsyncWaveformCanvas
    )

    nonisolated static let usesAsyncTimelineRulerCanvas = boolValue(
        name: "AISS_ASYNC_TIMELINE_RULER_CANVAS",
        defaultValue: defaultUsesAsyncTimelineRulerCanvas
    )

    private nonisolated static let baseSubtitleRenderWindowMarginFactor = doubleValue(
        name: "AISS_SUBTITLE_RENDER_MARGIN_FACTOR",
        defaultValue: 0.28,
        range: 0.2...0.8
    )

    nonisolated static var subtitleRenderWindowMarginFactor: Double {
        let renderScale = AdaptiveResourceGovernor.shared.currentBudget
            .editorPresentationQuality
            .renderScale
        return resolvedSubtitleRenderWindowMarginFactor(
            baseFactor: baseSubtitleRenderWindowMarginFactor,
            renderScale: renderScale
        )
    }

    nonisolated static func resolvedSubtitleRenderWindowMarginFactor(
        baseFactor: Double,
        renderScale: Double
    ) -> Double {
        let normalizedBase = baseFactor.isFinite ? min(0.8, max(0.2, baseFactor)) : 0.28
        let normalizedScale = renderScale.isFinite ? min(1, max(0.5, renderScale)) : 1
        return max(0.2, normalizedBase * normalizedScale)
    }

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
