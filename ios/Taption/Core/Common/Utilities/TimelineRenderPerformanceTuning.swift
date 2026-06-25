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

    nonisolated static let defaultTimelineRenderBackend: TimelineRenderBackend = .metal
    nonisolated static let defaultUsesOnDemandTimelineHandleMounting = false
    nonisolated static let defaultUsesOnDemandTimelineChromeOverlays = false
    nonisolated static let defaultUsesUIKitTimelineInputOverlay = false
    nonisolated static let defaultUsesSubtitleSegmentDrawingGroup = false
    nonisolated static let defaultUsesRenderOnlySubtitleDragPreview = false
    nonisolated static let defaultUsesTimelineRenderDiagnosticsLogging = false
    nonisolated static let defaultUsesTimelinePlaybackHitchDiagnostics = false
    nonisolated static let defaultDisablesSubtitleEditorPlaybackScrollAnimation = false
    nonisolated static let defaultUsesMetalBoundaryHandleChrome = false
    nonisolated static let defaultPlaybackRenderFPSCap = 60
    nonisolated static let defaultMetalPlaybackRenderFPSCap = 120
    nonisolated static let persistLaunchOverrideFlag = "AISS_PERSIST_TIMELINE_RENDER_OVERRIDES"
    nonisolated static let clearPersistedOverrideFlag = "AISS_CLEAR_PERSISTED_TIMELINE_RENDER_OVERRIDES"
    nonisolated static let persistedOverrideKeyPrefix = "com.taption.timelineRenderPerformanceTuning.override."
    nonisolated static let persistedOverrideNames: Set<String> = [
        "AISS_TIMELINE_RENDER_BACKEND",
        "AISS_TIMELINE_DIAGNOSTICS_LOGGING",
        "AISS_TIMELINE_PLAYBACK_HITCH_DIAGNOSTICS",
        "AISS_PLAYBACK_RENDER_FPS_CAP",
        "AISS_TIMELINE_ON_DEMAND_HANDLES",
        "AISS_TIMELINE_ON_DEMAND_CHROME_OVERLAYS",
        "AISS_SUBTITLE_DRAG_RENDER_ONLY_PREVIEW",
        "AISS_DISABLE_SYSTEM_VOLUME_BRIDGE"
    ]
    nonisolated static let persistedTimelineRenderOverrideNames: Set<String> = [
        "AISS_TIMELINE_RENDER_BACKEND",
        "AISS_TIMELINE_DIAGNOSTICS_LOGGING",
        "AISS_TIMELINE_PLAYBACK_HITCH_DIAGNOSTICS",
        "AISS_PLAYBACK_RENDER_FPS_CAP",
        "AISS_TIMELINE_ON_DEMAND_HANDLES",
        "AISS_TIMELINE_ON_DEMAND_CHROME_OVERLAYS",
        "AISS_SUBTITLE_DRAG_RENDER_ONLY_PREVIEW",
        "AISS_TIMELINE_UIKIT_INPUT_OVERLAY",
        "AISS_TIMELINE_METAL_BOUNDARY_HANDLE_CHROME"
    ]

    nonisolated static func persistLaunchEnvironmentOverrides() -> Bool {
        persistLaunchEnvironmentOverrides(
            environment: ProcessInfo.processInfo.environment,
            defaults: .standard
        )
    }

    @discardableResult
    nonisolated static func persistLaunchEnvironmentOverrides(
        environment: [String: String],
        defaults: UserDefaults
    ) -> Bool {
        if boolValue(rawValue: environment[clearPersistedOverrideFlag], defaultValue: false) {
            clearPersistedLaunchEnvironmentOverrides(defaults: defaults)
            return false
        }

        guard boolValue(rawValue: environment[persistLaunchOverrideFlag], defaultValue: false) else {
            clearPersistedTimelineRenderOverrides(defaults: defaults)
            return false
        }
        guard AppEnvironment(environment: environment).supportsInternalBuildControls else {
            return false
        }

        var persisted = false
        for name in persistedOverrideNames.sorted() {
            guard let rawValue = environment[name]?.trimmingCharacters(in: .whitespacesAndNewlines),
                  !rawValue.isEmpty else {
                continue
            }
            defaults.set(rawValue, forKey: persistedOverrideKey(for: name))
            persisted = true
        }
        return persisted
    }

    nonisolated static func clearPersistedLaunchEnvironmentOverrides(defaults: UserDefaults = .standard) {
        for name in persistedOverrideNames {
            defaults.removeObject(forKey: persistedOverrideKey(for: name))
        }
    }

    nonisolated static func clearPersistedTimelineRenderOverrides(defaults: UserDefaults = .standard) {
        for name in persistedTimelineRenderOverrideNames {
            defaults.removeObject(forKey: persistedOverrideKey(for: name))
        }
    }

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

    nonisolated static var usesMetalBoundaryHandleChrome: Bool {
        boolValue(
            name: "AISS_TIMELINE_METAL_BOUNDARY_HANDLE_CHROME",
            defaultValue: defaultUsesMetalBoundaryHandleChrome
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
        _ = backend
        return false
    }

    nonisolated static func usesSwiftUISegmentPlayheadTailOverlay(for backend: TimelineRenderBackend) -> Bool {
        usesSubtitleTrack2DRenderer(for: backend)
    }

    nonisolated static func usesSubtitleTrack2DRenderer(for backend: TimelineRenderBackend) -> Bool {
        backend == .swiftui || (backend == .metal && !usesMetalBoundaryHandleChrome)
    }

    nonisolated static func usesMetalSubtitleSegmentPrimitives(for backend: TimelineRenderBackend) -> Bool {
        backend == .metal && !usesSubtitleTrack2DRenderer(for: backend)
    }

    nonisolated static func usesSwiftUIBoundaryHandleHitTargets(
        for backend: TimelineRenderBackend,
        usesUIKitInputOverlay: Bool
    ) -> Bool {
        backend == .swiftui || !usesUIKitInputOverlay
    }

    nonisolated static func effectiveSubtitleTrackUsesUIKitInputOverlay(
        for backend: TimelineRenderBackend,
        requestedUsesUIKitInputOverlay: Bool,
        usesMetalBoundaryHandleChrome: Bool
    ) -> Bool {
        guard requestedUsesUIKitInputOverlay else { return false }
        guard backend != .swiftui else { return false }
        return usesMetalBoundaryHandleChrome
    }

    nonisolated static func mountsSwiftUIBoundaryHandleViews(
        for backend: TimelineRenderBackend,
        usesUIKitInputOverlay: Bool
    ) -> Bool {
        usesSwiftUIBoundaryHandleHitTargets(
            for: backend,
            usesUIKitInputOverlay: usesUIKitInputOverlay
        ) || backend != .swiftui && !usesMetalBoundaryHandleChrome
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

    nonisolated static func launchOverrideValue(
        _ name: String,
        environment: [String: String] = ProcessInfo.processInfo.environment,
        defaults: UserDefaults = .standard
    ) -> String? {
        if let rawValue = environment[name]?.trimmingCharacters(in: .whitespacesAndNewlines),
           !rawValue.isEmpty {
            return rawValue
        }
        return persistedEnvironmentValue(name, defaults: defaults)
    }

    private nonisolated static func environmentValue(_ name: String) -> String? {
        launchOverrideValue(name)
    }

    nonisolated static func persistedOverrideKey(for name: String) -> String {
        persistedOverrideKeyPrefix + name
    }

    nonisolated static func persistedEnvironmentValue(_ name: String, defaults: UserDefaults) -> String? {
        guard persistedOverrideNames.contains(name) else { return nil }
        guard AppEnvironment.current.supportsInternalBuildControls else { return nil }
        return defaults.string(forKey: persistedOverrideKey(for: name))
    }
}
