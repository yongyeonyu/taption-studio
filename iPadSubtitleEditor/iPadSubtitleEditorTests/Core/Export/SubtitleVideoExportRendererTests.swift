import Testing
@testable import iPadSubtitleEditor

struct SubtitleVideoExportRendererTests {
    private let sampleSubtitles = [
        SubtitleSegment(index: 1, start: 0.0, end: 1.2, text: "Hello"),
        SubtitleSegment(index: 2, start: 1.4, end: 2.1, text: "World")
    ]

    @Test func autoWidthPlanUsesLoadedVideoWidthAndDesktopSuffix() throws {
        let plan = try SubtitleVideoExportRenderer.makePlan(
            subtitles: sampleSubtitles,
            settings: .desktopDefault,
            outputFormat: .mov,
            widthMode: .matchLoadedVideo,
            customWidth: nil,
            loadedVideoWidth: 1920,
            sourceDisplayName: "Interview.MP4",
            fallbackBaseName: "fallback",
            fps: 29.97
        )

        #expect(plan.widthMode == .matchLoadedVideo)
        #expect(plan.outputFormat == .mov)
        #expect(plan.renderWidth == 1920)
        #expect(plan.renderHeight > 0)
        #expect(plan.totalFrames > 0)
        #expect(plan.outputFilename == "Interview_자막.mov")
    }

    @Test func customWidthPlanUsesUserWidthWhenProvided() throws {
        let plan = try SubtitleVideoExportRenderer.makePlan(
            subtitles: sampleSubtitles,
            settings: .desktopDefault,
            outputFormat: .mp4,
            widthMode: .custom,
            customWidth: 1535,
            loadedVideoWidth: 3840,
            sourceDisplayName: nil,
            fallbackBaseName: "manual_width",
            fps: 30
        )

        #expect(plan.widthMode == .custom)
        #expect(plan.outputFormat == .mp4)
        #expect(plan.renderWidth == 1536)
        #expect(plan.outputFilename == "manual_width_자막.mp4")
    }

    @Test func autoWidthPlanFailsWithoutLoadedVideoWidth() {
        #expect(throws: SubtitleVideoExportValidationError.missingLoadedVideoWidth) {
            try SubtitleVideoExportRenderer.makePlan(
                subtitles: sampleSubtitles,
                settings: .desktopDefault,
                outputFormat: .mov,
                widthMode: .matchLoadedVideo,
                customWidth: nil,
                loadedVideoWidth: nil,
                sourceDisplayName: nil,
                fallbackBaseName: "fallback",
                fps: 30
            )
        }
    }

    @Test func premiumRequirementStartsAboveFHDForPresetAndMatchLoadedVideo() {
        #expect(
            SubtitleVideoExportRenderer.requiresPremium(
                widthMode: .custom,
                customWidth: 1920,
                loadedVideoWidth: nil
            ) == false
        )
        #expect(
            SubtitleVideoExportRenderer.requiresPremium(
                widthMode: .custom,
                customWidth: 3840,
                loadedVideoWidth: nil
            )
        )
        #expect(
            SubtitleVideoExportRenderer.requiresPremium(
                widthMode: .matchLoadedVideo,
                customWidth: nil,
                loadedVideoWidth: 1920
            ) == false
        )
        #expect(
            SubtitleVideoExportRenderer.requiresPremium(
                widthMode: .matchLoadedVideo,
                customWidth: nil,
                loadedVideoWidth: 3840
            )
        )
    }

    @Test func overlayRenderHeightMatchesSubtitlePlanHeight() throws {
        let settings = SubtitleStyleSettings.desktopDefault
        let plan = try SubtitleVideoExportRenderer.makePlan(
            subtitles: sampleSubtitles,
            settings: settings,
            outputFormat: .mp4,
            widthMode: .matchLoadedVideo,
            customWidth: nil,
            loadedVideoWidth: 1920,
            sourceDisplayName: "Interview.MP4",
            fallbackBaseName: "fallback",
            fps: 30
        )

        #expect(
            plan.renderHeight
                == SubtitleVideoExportRenderer.overlayRenderHeight(
                    settings: settings,
                    width: plan.renderWidth
                )
        )
    }

    @Test func burnedOverlayFrameUsesSubtitleStripHeightNearBottom() {
        let settings = SubtitleStyleSettings.desktopDefault
        let frame = BurnedSubtitleVideoExportRenderer.subtitleOverlayFrame(
            renderWidth: 1920,
            renderHeight: 1080,
            settings: settings
        )
        let expectedInset = SubtitleOverlayPresentationMetrics.bottomInset(
            containerWidth: 1920
        )

        #expect(frame.width == 1920)
        #expect(
            Int(frame.height.rounded())
                == SubtitleVideoExportRenderer.overlayRenderHeight(
                    settings: settings,
                    width: 1920
                )
        )
        #expect(Int(frame.minY.rounded()) == 1080 - Int(frame.height.rounded()) - Int(expectedInset.rounded()))
        #expect(frame.maxY < 1080)
    }
}
