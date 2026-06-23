import Testing
@testable import Taption

struct TimelineRenderPerformanceTuningTests {
    @Test func subtitleSegmentDrawingGroupDefaultsToTwoDPath() {
        #expect(TimelineRenderPerformanceTuning.defaultUsesSubtitleSegmentDrawingGroup == false)
    }

    @Test func timelineRenderBackendDefaultsToSwiftUIFallback() {
        #expect(TimelineRenderPerformanceTuning.defaultTimelineRenderBackend == .swiftui)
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

    @Test func uiKitTimelineInputOverlayDefaultsToDisabled() {
        #expect(TimelineRenderPerformanceTuning.defaultUsesUIKitTimelineInputOverlay == false)
    }

    @Test func renderOnlySubtitleDragPreviewDefaultsToRenderOnlyPath() {
        #expect(TimelineRenderPerformanceTuning.defaultUsesRenderOnlySubtitleDragPreview)
        #expect(TimelineRenderPerformanceTuning.usesRenderOnlySubtitleDragPreview(environment: [:]))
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

    @Test func playbackRenderClockIsolationDefaultsToOptimizedPath() {
        #expect(TimelineRenderPerformanceTuning.usesPlaybackRenderClockIsolation)
    }

    @Test func playbackRenderFPSCapDefaultsToStableCadence() {
        #expect(TimelineRenderPerformanceTuning.playbackRenderFPSCap == 60)
    }

    @Test func metalBackendDefaultsToPromotionCadence() {
        #expect(TimelineRenderPerformanceTuning.defaultPlaybackRenderFPSCap(for: .metal) == 120)
        #expect(TimelineRenderPerformanceTuning.defaultPlaybackRenderFPSCap(for: .swiftui) == 60)
        #expect(TimelineRenderPerformanceTuning.defaultPlaybackRenderFPSCap(for: .layer) == 60)
    }

    @Test func swiftUISegmentChromeOverlayMountsOnlyForSwiftUIBackend() {
        #expect(TimelineRenderPerformanceTuning.usesSwiftUISegmentChromeOverlay(for: .swiftui))
        #expect(!TimelineRenderPerformanceTuning.usesSwiftUISegmentChromeOverlay(for: .layer))
        #expect(!TimelineRenderPerformanceTuning.usesSwiftUISegmentChromeOverlay(for: .metal))
    }

    @Test func swiftUISegmentPlayheadTailOverlayMountsOnlyForSwiftUIBackend() {
        #expect(TimelineRenderPerformanceTuning.usesSwiftUISegmentPlayheadTailOverlay(for: .swiftui))
        #expect(!TimelineRenderPerformanceTuning.usesSwiftUISegmentPlayheadTailOverlay(for: .layer))
        #expect(!TimelineRenderPerformanceTuning.usesSwiftUISegmentPlayheadTailOverlay(for: .metal))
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

    @Test func swiftUINodeEstimateDropsChromeOverlayForLayerAndMetal() {
        #expect(
            TimelineRenderPerformanceTuning.swiftUIOverlayNodeEstimate(
                backend: .swiftui,
                visibleSegmentCount: 10
            ) == 40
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
