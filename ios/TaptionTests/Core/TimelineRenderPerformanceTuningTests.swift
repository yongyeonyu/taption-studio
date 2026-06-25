import Foundation
import Testing
@testable import Taption

struct TimelineRenderPerformanceTuningTests {
    @Test func subtitleSegmentDrawingGroupDefaultsToTwoDPath() {
        #expect(TimelineRenderPerformanceTuning.defaultUsesSubtitleSegmentDrawingGroup == false)
    }

    @Test func timelineRenderBackendDefaultsToMetalFallbackChrome() {
        #expect(TimelineRenderPerformanceTuning.defaultTimelineRenderBackend == .metal)
        #expect(TimelineRenderPerformanceTuning.defaultPlaybackRenderFPSCap(for: .swiftui) == 60)
        #expect(TimelineRenderPerformanceTuning.defaultPlaybackRenderFPSCap(for: .metal) == 120)
    }

    @Test func launchEnvironmentOverridesCanPersistForDeviceCandidateRuns() {
        #if DEBUG
        let suiteName = "TimelineRenderPerformanceTuningTests-\(UUID().uuidString)"
        let defaults = try! #require(UserDefaults(suiteName: suiteName))
        defer {
            defaults.removePersistentDomain(forName: suiteName)
        }

        let didPersist = TimelineRenderPerformanceTuning.persistLaunchEnvironmentOverrides(
            environment: [
                TimelineRenderPerformanceTuning.persistLaunchOverrideFlag: "1",
                "AISS_TIMELINE_RENDER_BACKEND": "metal",
                "AISS_PLAYBACK_RENDER_FPS_CAP": "120",
                "AISS_TIMELINE_UIKIT_INPUT_OVERLAY": "0",
                "AISS_TIMELINE_METAL_BOUNDARY_HANDLE_CHROME": "0",
                "AISS_TIMELINE_ON_DEMAND_HANDLES": "1",
                "IGNORED_KEY": "value"
            ],
            defaults: defaults
        )

        #expect(didPersist)
        #expect(
            TimelineRenderPerformanceTuning.persistedEnvironmentValue(
                "AISS_TIMELINE_RENDER_BACKEND",
                defaults: defaults
            ) == "metal"
        )
        #expect(
            TimelineRenderPerformanceTuning.persistedEnvironmentValue(
                "AISS_PLAYBACK_RENDER_FPS_CAP",
                defaults: defaults
            ) == "120"
        )
        #expect(
            TimelineRenderPerformanceTuning.persistedEnvironmentValue(
                "AISS_TIMELINE_ON_DEMAND_HANDLES",
                defaults: defaults
            ) == "1"
        )
        #expect(
            TimelineRenderPerformanceTuning.persistedEnvironmentValue(
                "AISS_TIMELINE_UIKIT_INPUT_OVERLAY",
                defaults: defaults
            ) == nil
        )
        #expect(
            TimelineRenderPerformanceTuning.persistedEnvironmentValue(
                "AISS_TIMELINE_METAL_BOUNDARY_HANDLE_CHROME",
                defaults: defaults
            ) == nil
        )
        #expect(
            TimelineRenderPerformanceTuning.launchOverrideValue(
                "AISS_TIMELINE_METAL_BOUNDARY_HANDLE_CHROME",
                environment: ["AISS_TIMELINE_METAL_BOUNDARY_HANDLE_CHROME": "0"],
                defaults: defaults
            ) == "0"
        )
        #expect(
            TimelineRenderPerformanceTuning.launchOverrideValue(
                "AISS_TIMELINE_RENDER_BACKEND",
                environment: [:],
                defaults: defaults
            ) == "metal"
        )
        #expect(
            TimelineRenderPerformanceTuning.persistedEnvironmentValue(
                "IGNORED_KEY",
                defaults: defaults
            ) == nil
        )

        defaults.set(
            "1",
            forKey: TimelineRenderPerformanceTuning.persistedOverrideKey(
                for: "AISS_DISABLE_SYSTEM_VOLUME_BRIDGE"
            )
        )

        let didPersistWithoutFlag = TimelineRenderPerformanceTuning.persistLaunchEnvironmentOverrides(
            environment: [:],
            defaults: defaults
        )
        #expect(!didPersistWithoutFlag)
        #expect(
            TimelineRenderPerformanceTuning.persistedEnvironmentValue(
                "AISS_TIMELINE_RENDER_BACKEND",
                defaults: defaults
            ) == nil
        )
        #expect(
            defaults.string(
                forKey: TimelineRenderPerformanceTuning.persistedOverrideKey(for: "AISS_DISABLE_SYSTEM_VOLUME_BRIDGE")
            ) == "1"
        )

        let didPersistAfterClear = TimelineRenderPerformanceTuning.persistLaunchEnvironmentOverrides(
            environment: [
                TimelineRenderPerformanceTuning.clearPersistedOverrideFlag: "1"
            ],
            defaults: defaults
        )
        #expect(!didPersistAfterClear)
        #expect(
            TimelineRenderPerformanceTuning.persistedEnvironmentValue(
                "AISS_TIMELINE_RENDER_BACKEND",
                defaults: defaults
            ) == nil
        )
        #endif
    }

    @Test func onDemandTimelineHandleMountingDefaultsToFullVisibleChrome() {
        #expect(TimelineRenderPerformanceTuning.defaultUsesOnDemandTimelineHandleMounting == false)
        #expect(TimelineRenderPerformanceTuning.usesOnDemandTimelineHandleMounting(environment: [:]) == false)
        #expect(TimelineRenderPerformanceTuning.usesOnDemandTimelineHandleMounting(environment: ["AISS_TIMELINE_ON_DEMAND_HANDLES": "1"]))
    }

    @Test func onDemandTimelineChromeOverlaysDefaultToFullVisibleChrome() {
        #expect(TimelineRenderPerformanceTuning.defaultUsesOnDemandTimelineChromeOverlays == false)
        #expect(TimelineRenderPerformanceTuning.usesOnDemandTimelineChromeOverlays(environment: [:]) == false)
        #expect(TimelineRenderPerformanceTuning.usesOnDemandTimelineChromeOverlays(environment: ["AISS_TIMELINE_ON_DEMAND_CHROME_OVERLAYS": "1"]))
    }

    @Test func uiKitTimelineInputOverlayDefaultsToSwiftUIHandlePath() {
        #expect(!TimelineRenderPerformanceTuning.defaultUsesUIKitTimelineInputOverlay)
        #expect(!TimelineRenderPerformanceTuning.usesUIKitTimelineInputOverlay)
    }

    @Test func renderOnlySubtitleDragPreviewDefaultsToLiveModelPath() {
        #expect(!TimelineRenderPerformanceTuning.defaultUsesRenderOnlySubtitleDragPreview)
        #expect(!TimelineRenderPerformanceTuning.usesRenderOnlySubtitleDragPreview(environment: [:]))
        #expect(TimelineRenderPerformanceTuning.usesRenderOnlySubtitleDragPreview(environment: ["AISS_SUBTITLE_DRAG_RENDER_ONLY_PREVIEW": "1"]))
        #expect(!TimelineRenderPerformanceTuning.usesRenderOnlySubtitleDragPreview(environment: ["AISS_SUBTITLE_DRAG_RENDER_ONLY_PREVIEW": "0"]))
    }

    @Test func timelineRenderDiagnosticsLoggingDefaultsToUnmountedPath() {
        #expect(!TimelineRenderPerformanceTuning.defaultUsesTimelineRenderDiagnosticsLogging)
        #expect(!TimelineRenderPerformanceTuning.usesTimelineRenderDiagnosticsLogging(environment: [:]))
        #expect(TimelineRenderPerformanceTuning.usesTimelineRenderDiagnosticsLogging(environment: ["AISS_TIMELINE_DIAGNOSTICS_LOGGING": "1"]))
        #expect(!TimelineRenderPerformanceTuning.usesTimelineRenderDiagnosticsLogging(environment: ["AISS_TIMELINE_DIAGNOSTICS_LOGGING": "0"]))
    }

    @Test func timelinePlaybackHitchDiagnosticsDefaultsToMetricOptInPath() {
        #expect(!TimelineRenderPerformanceTuning.defaultUsesTimelinePlaybackHitchDiagnostics)
        #expect(!TimelineRenderPerformanceTuning.usesTimelinePlaybackHitchDiagnostics(environment: [:]))
        #expect(TimelineRenderPerformanceTuning.usesTimelinePlaybackHitchDiagnostics(environment: ["AISS_TIMELINE_PLAYBACK_HITCH_DIAGNOSTICS": "1"]))
        #expect(!TimelineRenderPerformanceTuning.usesTimelinePlaybackHitchDiagnostics(environment: ["AISS_TIMELINE_PLAYBACK_HITCH_DIAGNOSTICS": "0"]))
    }

    @Test func subtitleEditorPlaybackScrollAnimationOptimizationDefaultsOff() {
        #expect(!TimelineRenderPerformanceTuning.defaultDisablesSubtitleEditorPlaybackScrollAnimation)
        #expect(!TimelineRenderPerformanceTuning.disablesSubtitleEditorPlaybackScrollAnimation(environment: [:]))
        #expect(TimelineRenderPerformanceTuning.disablesSubtitleEditorPlaybackScrollAnimation(environment: ["AISS_SUBTITLE_EDITOR_DISABLE_PLAYBACK_SCROLL_ANIMATION": "1"]))
        #expect(!TimelineRenderPerformanceTuning.disablesSubtitleEditorPlaybackScrollAnimation(environment: ["AISS_SUBTITLE_EDITOR_DISABLE_PLAYBACK_SCROLL_ANIMATION": "0"]))
    }

    @Test func metalBoundaryHandleChromeDefaultsOffForSwiftUIHandlePath() {
        #expect(!TimelineRenderPerformanceTuning.defaultUsesMetalBoundaryHandleChrome)
        #expect(!TimelineRenderPerformanceTuning.usesMetalBoundaryHandleChrome)
    }

    @Test func playbackRenderClockIsolationDefaultsToOptimizedPath() {
        #expect(TimelineRenderPerformanceTuning.usesPlaybackRenderClockIsolation)
    }

    @Test func playbackRenderFPSCapDefaultsToMetalCadence() {
        #expect(TimelineRenderPerformanceTuning.playbackRenderFPSCap == 120)
    }

    @Test func metalBackendDefaultsToPromotionCadence() {
        #expect(TimelineRenderPerformanceTuning.defaultPlaybackRenderFPSCap(for: .metal) == 120)
        #expect(TimelineRenderPerformanceTuning.defaultPlaybackRenderFPSCap(for: .swiftui) == 60)
        #expect(TimelineRenderPerformanceTuning.defaultPlaybackRenderFPSCap(for: .layer) == 60)
    }

    @Test func subtitleTrack2DRendererOwnsSwiftUIAndMetalFallbackPath() {
        #expect(TimelineRenderPerformanceTuning.usesSubtitleTrack2DRenderer(for: .swiftui))
        #expect(!TimelineRenderPerformanceTuning.usesSubtitleTrack2DRenderer(for: .layer))
        #expect(TimelineRenderPerformanceTuning.usesSubtitleTrack2DRenderer(for: .metal))
        #expect(!TimelineRenderPerformanceTuning.usesSwiftUISegmentChromeOverlay(for: .swiftui))
        #expect(!TimelineRenderPerformanceTuning.usesSwiftUISegmentChromeOverlay(for: .layer))
        #expect(!TimelineRenderPerformanceTuning.usesSwiftUISegmentChromeOverlay(for: .metal))
        #expect(!TimelineRenderPerformanceTuning.usesMetalSubtitleSegmentPrimitives(for: .swiftui))
        #expect(!TimelineRenderPerformanceTuning.usesMetalSubtitleSegmentPrimitives(for: .layer))
        #expect(!TimelineRenderPerformanceTuning.usesMetalSubtitleSegmentPrimitives(for: .metal))
    }

    @Test func boundaryHandleLayoutIdentityInvalidatesDuringLoadTimeZoomChanges() {
        let requestID = UUID()
        let fitKey = TimelineBoundaryHandleLayoutIdentity.key(
            waveformLoadState: .loading(requestID: requestID),
            zoomScale: 1,
            viewportWidth: 1_200,
            contentWidth: 1_200
        )
        let zoomedKey = TimelineBoundaryHandleLayoutIdentity.key(
            waveformLoadState: .loading(requestID: requestID),
            zoomScale: 150.03738819635578,
            viewportWidth: 1_200,
            contentWidth: 180_045
        )

        #expect(fitKey != zoomedKey)
    }

    @Test func boundaryHandleLayoutIdentityInvalidatesWhenVisibleWindowChanges() {
        let requestID = UUID()
        let firstWindowKey = TimelineBoundaryHandleLayoutIdentity.key(
            waveformLoadState: .loading(requestID: requestID),
            zoomScale: 150.03738819635578,
            viewportWidth: 1_200,
            contentWidth: 180_045,
            visibleSegmentCount: 5,
            firstVisibleSegmentID: UUID(uuidString: "00000000-0000-0000-0000-000000000001"),
            lastVisibleSegmentID: UUID(uuidString: "00000000-0000-0000-0000-000000000005")
        )
        let nextWindowKey = TimelineBoundaryHandleLayoutIdentity.key(
            waveformLoadState: .loading(requestID: requestID),
            zoomScale: 150.03738819635578,
            viewportWidth: 1_200,
            contentWidth: 180_045,
            visibleSegmentCount: 5,
            firstVisibleSegmentID: UUID(uuidString: "00000000-0000-0000-0000-000000000002"),
            lastVisibleSegmentID: UUID(uuidString: "00000000-0000-0000-0000-000000000006")
        )

        #expect(firstWindowKey != nextWindowKey)
    }

    @Test func boundaryHandleChromeDefersForCompressedRestoreLayout() {
        #expect(TimelineBoundaryHandleLayoutIdentity.isCompressedRestoreLayout(
            visibleSegmentCount: 436,
            viewportWidth: 1_366,
            contentWidth: 1_366
        ))
        #expect(!TimelineBoundaryHandleLayoutIdentity.isCompressedRestoreLayout(
            visibleSegmentCount: 5,
            viewportWidth: 1_366,
            contentWidth: 204_951
        ))
    }

    @Test func boundaryHandleLayoutIdentityInvalidatesWhenWaveformFinishesLoading() {
        let requestID = UUID()
        let loadingKey = TimelineBoundaryHandleLayoutIdentity.key(
            waveformLoadState: .loading(requestID: requestID),
            zoomScale: 150.03738819635578,
            viewportWidth: 1_200,
            contentWidth: 180_045
        )
        let loadedKey = TimelineBoundaryHandleLayoutIdentity.key(
            waveformLoadState: .loaded(requestID: requestID, peakCount: 115_228, cacheLevelCount: 8),
            zoomScale: 150.03738819635578,
            viewportWidth: 1_200,
            contentWidth: 180_045
        )

        #expect(loadingKey != loadedKey)
    }

    @Test func swiftUISegmentPlayheadTailOverlayMountsFor2DRendererBackends() {
        #expect(TimelineRenderPerformanceTuning.usesSwiftUISegmentPlayheadTailOverlay(for: .swiftui))
        #expect(!TimelineRenderPerformanceTuning.usesSwiftUISegmentPlayheadTailOverlay(for: .layer))
        #expect(TimelineRenderPerformanceTuning.usesSwiftUISegmentPlayheadTailOverlay(for: .metal))
    }

    @Test func swiftUIBoundaryHandleHitTargetsRemainFallbackUntilInputOverlayOwnsThem() {
        #expect(
            TimelineRenderPerformanceTuning.usesSwiftUIBoundaryHandleHitTargets(
                for: .swiftui,
                usesUIKitInputOverlay: false
            )
        )
        #expect(
            TimelineRenderPerformanceTuning.usesSwiftUIBoundaryHandleHitTargets(
                for: .swiftui,
                usesUIKitInputOverlay: true
            )
        )
        #expect(
            TimelineRenderPerformanceTuning.usesSwiftUIBoundaryHandleHitTargets(
                for: .metal,
                usesUIKitInputOverlay: false
            )
        )
        #expect(
            !TimelineRenderPerformanceTuning.usesSwiftUIBoundaryHandleHitTargets(
                for: .metal,
                usesUIKitInputOverlay: true
            )
        )
        #expect(
            !TimelineRenderPerformanceTuning.usesSwiftUIBoundaryHandleHitTargets(
                for: .layer,
                usesUIKitInputOverlay: true
            )
        )
    }

    @Test func swiftUIBoundaryHandleViewsMountForFallbackHandlePath() {
        #expect(
            TimelineRenderPerformanceTuning.mountsSwiftUIBoundaryHandleViews(
                for: .metal,
                usesUIKitInputOverlay: true
            )
        )
        #expect(
            TimelineRenderPerformanceTuning.mountsSwiftUIBoundaryHandleViews(
                for: .layer,
                usesUIKitInputOverlay: true
            )
        )
        #expect(
            TimelineRenderPerformanceTuning.mountsSwiftUIBoundaryHandleViews(
                for: .swiftui,
                usesUIKitInputOverlay: true
            )
        )
    }

    @Test func subtitleTrackUIKitInputOverlayDefersToSwiftUIFallbackHandles() {
        #expect(
            !TimelineRenderPerformanceTuning.effectiveSubtitleTrackUsesUIKitInputOverlay(
                for: .metal,
                requestedUsesUIKitInputOverlay: true,
                usesMetalBoundaryHandleChrome: false
            )
        )
        #expect(
            TimelineRenderPerformanceTuning.effectiveSubtitleTrackUsesUIKitInputOverlay(
                for: .metal,
                requestedUsesUIKitInputOverlay: true,
                usesMetalBoundaryHandleChrome: true
            )
        )
        #expect(
            !TimelineRenderPerformanceTuning.effectiveSubtitleTrackUsesUIKitInputOverlay(
                for: .swiftui,
                requestedUsesUIKitInputOverlay: true,
                usesMetalBoundaryHandleChrome: false
            )
        )
        #expect(
            !TimelineRenderPerformanceTuning.effectiveSubtitleTrackUsesUIKitInputOverlay(
                for: .metal,
                requestedUsesUIKitInputOverlay: false,
                usesMetalBoundaryHandleChrome: true
            )
        )
    }

    @Test func swiftUINodeEstimateKeepsChromeInside2DRendererOnDefaultPath() {
        #expect(
            TimelineRenderPerformanceTuning.swiftUIOverlayNodeEstimate(
                backend: .swiftui,
                visibleSegmentCount: 10
            ) == 30
        )
        #expect(
            TimelineRenderPerformanceTuning.swiftUIOverlayNodeEstimate(
                backend: .layer,
                visibleSegmentCount: 10
            ) == 30
        )
        #expect(
            TimelineRenderPerformanceTuning.swiftUIOverlayNodeEstimate(
                backend: .metal,
                visibleSegmentCount: 10
            ) == 30
        )
    }
}
