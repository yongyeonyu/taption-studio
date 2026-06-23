import Foundation

nonisolated enum TimelineRenderPerformanceTuning {
    nonisolated enum TimelineRenderBackend: String, CaseIterable {
        case swiftui
        case layer
        case metal
    }

    nonisolated enum WaveformColumnMode: String {
        case baseline
        case optimizedLegacy = "optimized_legacy"
        case optimized
    }

    nonisolated static let defaultTimelineRenderBackend: TimelineRenderBackend = .swiftui
    nonisolated static let defaultUsesOnDemandTimelineHandleMounting = false
    nonisolated static let defaultUsesOnDemandTimelineChromeOverlays = false
    nonisolated static let defaultUsesUIKitTimelineInputOverlay = false
    nonisolated static let defaultUsesSubtitleSegmentDrawingGroup = false
    nonisolated static let defaultUsesRenderOnlySubtitleDragPreview = true
    nonisolated static let defaultUsesTimelineRenderDiagnosticsLogging = false
    nonisolated static let defaultUsesTimelinePlaybackHitchDiagnostics = false
    nonisolated static let defaultDisablesSubtitleEditorPlaybackScrollAnimation = false
    nonisolated static let defaultPlaybackRenderFPSCap = 60
    nonisolated static let defaultMetalPlaybackRenderFPSCap = 120

    nonisolated static var timelineRenderBackend: TimelineRenderBackend {
        guard let rawValue = environmentValue("AISS_TIMELINE_RENDER_BACKEND")?
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased(),
              let backend = TimelineRenderBackend(rawValue: rawValue) else {
            return defaultTimelineRenderBackend
        }
        return backend
    }

    nonisolated static var usesOnDemandTimelineHandleMounting: Bool {
        boolValue(
            name: "AISS_TIMELINE_ON_DEMAND_HANDLES",
            defaultValue: defaultUsesOnDemandTimelineHandleMounting
        )
    }

    nonisolated static func usesOnDemandTimelineHandleMounting(environment: [String: String]) -> Bool {
        boolValue(
            name: "AISS_TIMELINE_ON_DEMAND_HANDLES",
            defaultValue: defaultUsesOnDemandTimelineHandleMounting,
            environment: environment
        )
    }

    nonisolated static var usesOnDemandTimelineChromeOverlays: Bool {
        boolValue(
            name: "AISS_TIMELINE_ON_DEMAND_CHROME_OVERLAYS",
            defaultValue: defaultUsesOnDemandTimelineChromeOverlays
        )
    }

    nonisolated static func usesOnDemandTimelineChromeOverlays(environment: [String: String]) -> Bool {
        boolValue(
            name: "AISS_TIMELINE_ON_DEMAND_CHROME_OVERLAYS",
            defaultValue: defaultUsesOnDemandTimelineChromeOverlays,
            environment: environment
        )
    }

    nonisolated static var usesUIKitTimelineInputOverlay: Bool {
        boolValue(
            name: "AISS_TIMELINE_UIKIT_INPUT_OVERLAY",
            defaultValue: defaultUsesUIKitTimelineInputOverlay
        )
    }

    nonisolated static var usesSubtitleSegmentDrawingGroup: Bool {
        boolValue(
            name: "AISS_SUBTITLE_SEGMENT_DRAWING_GROUP",
            defaultValue: defaultUsesSubtitleSegmentDrawingGroup
        )
    }

    nonisolated static var usesRenderOnlySubtitleDragPreview: Bool {
        boolValue(
            name: "AISS_SUBTITLE_DRAG_RENDER_ONLY_PREVIEW",
            defaultValue: defaultUsesRenderOnlySubtitleDragPreview
        )
    }

    nonisolated static var usesTimelineRenderDiagnosticsLogging: Bool {
        boolValue(
            name: "AISS_TIMELINE_DIAGNOSTICS_LOGGING",
            defaultValue: defaultUsesTimelineRenderDiagnosticsLogging
        )
    }

    nonisolated static func usesTimelineRenderDiagnosticsLogging(environment: [String: String]) -> Bool {
        boolValue(
            name: "AISS_TIMELINE_DIAGNOSTICS_LOGGING",
            defaultValue: defaultUsesTimelineRenderDiagnosticsLogging,
            environment: environment
        )
    }

    nonisolated static var usesTimelinePlaybackHitchDiagnostics: Bool {
        boolValue(
            name: "AISS_TIMELINE_PLAYBACK_HITCH_DIAGNOSTICS",
            defaultValue: defaultUsesTimelinePlaybackHitchDiagnostics
        )
    }

    nonisolated static func usesTimelinePlaybackHitchDiagnostics(environment: [String: String]) -> Bool {
        boolValue(
            name: "AISS_TIMELINE_PLAYBACK_HITCH_DIAGNOSTICS",
            defaultValue: defaultUsesTimelinePlaybackHitchDiagnostics,
            environment: environment
        )
    }

    nonisolated static var disablesSubtitleEditorPlaybackScrollAnimation: Bool {
        boolValue(
            name: "AISS_SUBTITLE_EDITOR_DISABLE_PLAYBACK_SCROLL_ANIMATION",
            defaultValue: defaultDisablesSubtitleEditorPlaybackScrollAnimation
        )
    }

    nonisolated static func disablesSubtitleEditorPlaybackScrollAnimation(environment: [String: String]) -> Bool {
        boolValue(
            name: "AISS_SUBTITLE_EDITOR_DISABLE_PLAYBACK_SCROLL_ANIMATION",
            defaultValue: defaultDisablesSubtitleEditorPlaybackScrollAnimation,
            environment: environment
        )
    }

    nonisolated static func usesRenderOnlySubtitleDragPreview(environment: [String: String]) -> Bool {
        boolValue(
            name: "AISS_SUBTITLE_DRAG_RENDER_ONLY_PREVIEW",
            defaultValue: defaultUsesRenderOnlySubtitleDragPreview,
            environment: environment
        )
    }

    nonisolated static var usesPlaybackRenderClockIsolation: Bool {
        boolValue(
            name: "AISS_PLAYBACK_RENDER_CLOCK_ISOLATION",
            defaultValue: true
        )
    }

    nonisolated static var playbackRenderFPSCap: Int {
        intValue(
            name: "AISS_PLAYBACK_RENDER_FPS_CAP",
            defaultValue: defaultPlaybackRenderFPSCap(for: timelineRenderBackend),
            range: 30...240
        )
    }

    nonisolated static func defaultPlaybackRenderFPSCap(for backend: TimelineRenderBackend) -> Int {
        switch backend {
        case .swiftui, .layer:
            return defaultPlaybackRenderFPSCap
        case .metal:
            return defaultMetalPlaybackRenderFPSCap
        }
    }

    nonisolated static func usesSwiftUISegmentChromeOverlay(for backend: TimelineRenderBackend) -> Bool {
        backend == .swiftui
    }

    nonisolated static func usesSwiftUISegmentPlayheadTailOverlay(for backend: TimelineRenderBackend) -> Bool {
        backend == .swiftui
    }

    nonisolated static func usesSwiftUIBoundaryHandleHitTargets(
        for backend: TimelineRenderBackend,
        usesUIKitInputOverlay: Bool
    ) -> Bool {
        backend == .swiftui || !usesUIKitInputOverlay
    }

    nonisolated static func swiftUIOverlayNodeEstimate(
        backend: TimelineRenderBackend,
        visibleSegmentCount: Int
    ) -> Int {
        let segmentCount = max(0, visibleSegmentCount)
        let textAndHitTargetNodes = segmentCount * 3
        let chromeOverlayNodes = usesSwiftUISegmentChromeOverlay(for: backend) ? segmentCount : 0
        return textAndHitTargetNodes + chromeOverlayNodes
    }

    nonisolated static var subtitleRenderWindowMarginFactor: Double {
        doubleValue(
            name: "AISS_SUBTITLE_RENDER_MARGIN_FACTOR",
            defaultValue: 0.28,
            range: 0.2...0.8
        )
    }

    nonisolated static var waveformColumnMode: WaveformColumnMode {
        guard let rawValue = environmentValue("AISS_WAVEFORM_COLUMNS_MODE"),
              let mode = WaveformColumnMode(rawValue: rawValue) else {
            return .optimized
        }
        return mode
    }

    private nonisolated static func boolValue(name: String, defaultValue: Bool) -> Bool {
        boolValue(rawValue: environmentValue(name), defaultValue: defaultValue)
    }

    private nonisolated static func boolValue(
        name: String,
        defaultValue: Bool,
        environment: [String: String]
    ) -> Bool {
        boolValue(rawValue: environment[name], defaultValue: defaultValue)
    }

    private nonisolated static func boolValue(rawValue: String?, defaultValue: Bool) -> Bool {
        guard let rawValue else { return defaultValue }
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

    private nonisolated static func intValue(
        name: String,
        defaultValue: Int,
        range: ClosedRange<Int>
    ) -> Int {
        guard let rawValue = environmentValue(name),
              let value = Int(rawValue) else {
            return defaultValue
        }
        return min(range.upperBound, max(range.lowerBound, value))
    }

    private nonisolated static func environmentValue(_ name: String) -> String? {
        guard let value = getenv(name) else { return nil }
        return String(cString: value)
    }
}
