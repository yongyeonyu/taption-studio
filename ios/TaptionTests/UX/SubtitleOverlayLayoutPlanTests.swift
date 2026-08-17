import CoreGraphics
import Testing
@testable import Taption

struct SubtitleOverlayLayoutPlanTests {
    @Test func layoutPlanAndExportEntryPointSharePackagedGeometry() {
        let settings = SubtitleStyleSettings.desktopDefault
        let plan = SubtitleOverlayLayoutPlan.make(
            settings: settings,
            renderWidth: 3840,
            sourceVideoWidth: 3840,
            sourceVideoHeight: 2160
        )
        let widthOnlyHeight = SubtitleVideoExportRenderer.overlayRenderHeight(
            settings: settings,
            width: 3840
        )

        #expect(plan.renderWidth == 3840)
        #expect(plan.referenceVideoHeight == 2160)
        #expect(plan.renderHeight == widthOnlyHeight)
        #expect(plan.renderHeight < plan.referenceVideoHeight)
        #expect(plan.renderHeight.isMultiple(of: 2))
    }

    @Test func layoutPlanPreservesPortraitSourceAspectAtCustomWidth() {
        let plan = SubtitleOverlayLayoutPlan.make(
            settings: .desktopDefault,
            renderWidth: 1080,
            sourceVideoWidth: 1080,
            sourceVideoHeight: 1920
        )

        #expect(plan.referenceVideoHeight == 1920)
        #expect(plan.renderWidth == 1080)
        #expect(plan.renderHeight < 1920)
    }

    @Test func layoutPlanReservesAuthoredBackgroundHeight() {
        var settings = SubtitleStyleSettings.desktopDefault
        let base = SubtitleOverlayLayoutPlan.make(
            settings: settings,
            renderWidth: 3840,
            sourceVideoWidth: 3840,
            sourceVideoHeight: 2160
        )
        settings.backgroundHeight = 320
        let expanded = SubtitleOverlayLayoutPlan.make(
            settings: settings,
            renderWidth: 3840,
            sourceVideoWidth: 3840,
            sourceVideoHeight: 2160
        )

        #expect(expanded.renderHeight > base.renderHeight)
        #expect(expanded.renderHeight <= expanded.referenceVideoHeight)
    }

    @Test func adjacentCuesOwnExactHalfOpenFramesAtCommonRates() throws {
        for fps in [23.976, 24, 29.97, 30, 59.94, 60] {
            let boundary = FrameClockSync.time(for: 48, fps: fps)
            let nextBoundary = FrameClockSync.time(for: 49, fps: fps)
            let first = try #require(
                SubtitleCueFrameSchedule.interval(
                    startSeconds: FrameClockSync.time(for: 47, fps: fps),
                    endSeconds: boundary,
                    fps: fps
                )
            )
            let second = try #require(
                SubtitleCueFrameSchedule.interval(
                    startSeconds: boundary,
                    endSeconds: nextBoundary,
                    fps: fps
                )
            )

            #expect(first.startFrame == 47)
            #expect(first.endFrameExclusive == 48)
            #expect(first.contains(47))
            #expect(!first.contains(48))
            #expect(second.startFrame == 48)
            #expect(second.endFrameExclusive == 49)
            #expect(second.frameCount == 1)
            #expect(second.contains(48))
        }
    }
}
