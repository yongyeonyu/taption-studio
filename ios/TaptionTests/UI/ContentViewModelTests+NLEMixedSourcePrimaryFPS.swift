import AVFoundation
import CoreGraphics
import Foundation
import Testing
@testable import Taption

/// A-5 precheck: the owner contract is "혼합 소스는 최대 fps 기준" — a timeline
/// mixing 30 fps and 60 fps sources must resolve `nleTimelinePrimaryFPS` to the
/// HIGHEST source fps, not the first/primary clip's fps.
///
/// These tests pin the clock path end to end (media open ->
/// `refreshTimelinePrimaryFPS`) while also fencing the project-canvas rule:
/// appending a new clip may not resize an established canvas.
@MainActor
extension ContentViewModelTests {
    @Test func mixedSourceTimelineResolvesPrimaryFPSToTheHighestSourceFPS() {
        let model = ContentViewModel(previewMode: false)
        appendNLEMetadataClip(
            to: model,
            sourceName: "Thirty.mov",
            duration: 3,
            fps: 30,
            resolution: CGSize(width: 1920, height: 1080)
        )

        #expect(model.nleTimelinePrimaryFPS == FrameClockSync.normalizeFPS(30))

        appendNLEMetadataClip(
            to: model,
            sourceName: "Sixty.mov",
            duration: 2,
            fps: 60,
            resolution: CGSize(width: 1280, height: 720)
        )

        // Contract: max fps across the video clips, regardless of open order.
        #expect(model.nleTimelinePrimaryFPS == FrameClockSync.normalizeFPS(60))
        #expect(model.videoState.fps == FrameClockSync.normalizeFPS(60))
        #expect(model.nleTimelineClips.map(\.fps) == [
            FrameClockSync.normalizeFPS(30),
            FrameClockSync.normalizeFPS(60)
        ])
    }

    @Test func highestSourceFPSWinsWhenTheFasterSourceIsOpenedFirst() {
        let model = ContentViewModel(previewMode: false)
        appendNLEMetadataClip(
            to: model,
            sourceName: "Sixty.mov",
            duration: 2,
            fps: 60,
            resolution: CGSize(width: 1920, height: 1080)
        )
        appendNLEMetadataClip(
            to: model,
            sourceName: "Thirty.mov",
            duration: 3,
            fps: 30,
            resolution: CGSize(width: 1280, height: 720)
        )

        #expect(model.nleTimelinePrimaryFPS == FrameClockSync.normalizeFPS(60))
    }

    /// A-5 hand-off tripwire (current behavior, NOT an endorsement).
    ///
    /// The appended clip's timeline frames are planned at the fps that was
    /// primary BEFORE the append, and the promotion to the new maximum happens
    /// afterwards without reprojecting any existing clip frame. The frame
    /// numbers below are therefore still in the pre-promotion 30 fps domain
    /// while the presentation now reads them at 60 fps, which halves the
    /// timeline's wall-clock duration.
    ///
    /// Changing this is a frame-arithmetic/persistence change owned by the A-5
    /// body; this test exists so that change cannot land silently.
    @Test func mixedSourcePromotionDoesNotYetReprojectExistingClipFrames() {
        let model = ContentViewModel(previewMode: false)
        appendNLEMetadataClip(
            to: model,
            sourceName: "Thirty.mov",
            duration: 3,
            fps: 30,
            resolution: CGSize(width: 1920, height: 1080)
        )
        appendNLEMetadataClip(
            to: model,
            sourceName: "Sixty.mov",
            duration: 2,
            fps: 60,
            resolution: CGSize(width: 1280, height: 720)
        )

        // 3 s @ 30 fps = 90 frames, then 2 s @ the pre-promotion 30 fps = 60.
        #expect(model.nleTimelineClips.map(\.timelineStartFrame) == [0, 90])
        #expect(model.nleTimelineClips.map(\.timelineEndFrame) == [90, 150])
        #expect(model.videoState.totalFrames == 150)
        // 150 frames read at the promoted 60 fps = 2.5 s, while the two sources
        // really run 5 s.
        #expect(abs(model.videoState.duration - 2.5) < 0.001)
    }

    @Test func primaryFPSStillPromotesWhenClipsHaveNoUsableSize() {
        let model = ContentViewModel(previewMode: false)
        appendNLEMetadataClip(
            to: model,
            sourceName: "Thirty.mov",
            duration: 3,
            fps: 30,
            resolution: .zero
        )
        appendNLEMetadataClip(
            to: model,
            sourceName: "Sixty.mov",
            duration: 2,
            fps: 60,
            resolution: .zero
        )

        #expect(model.nleTimelineClips.count == 2)
        #expect(model.nleTimelinePrimaryFPS == FrameClockSync.normalizeFPS(60))
    }

    @Test func albumAppendKeepsTheEstablishedProjectCanvas() {
        let model = ContentViewModel(previewMode: false)
        appendNLEMetadataClip(
            to: model,
            sourceName: "Landscape.mov",
            duration: 3,
            fps: 30,
            resolution: CGSize(width: 1920, height: 1080)
        )

        var establishedCanvas = model.videoCanvasDisplaySettings
        establishedCanvas.resolutionPreset = .custom
        establishedCanvas.customWidth = 1920
        establishedCanvas.customHeight = 1080
        model.videoCanvasDisplaySettings = establishedCanvas

        appendNLEMetadataClip(
            to: model,
            sourceName: "iPadRecording.mov",
            duration: 2,
            fps: 60,
            resolution: CGSize(width: 2732, height: 2048)
        )

        #expect(model.videoCanvasDisplaySettings == establishedCanvas)
        #expect(model.nleTimelinePrimaryFPS == FrameClockSync.normalizeFPS(60))
    }
}
