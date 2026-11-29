import AVFoundation
import CoreGraphics
import Foundation
import Testing
import TaptionSpeechPolicy
@testable import Taption

@MainActor
extension ContentViewModelTests {
    /// 2 s at 30 fps: a filler-only caption at 0..0.3 s, real speech 0.4..1.2 s.
    private func speechCleanupFixture(filename: String, loadsVAD: Bool) async throws -> ContentViewModel {
        let url = temporaryNLEVideoURL(filename: filename)
        try await makeTinyNLEVideo(at: url, frameCount: 60)
        let model = ContentViewModel(previewMode: false)
        model.selectedVideoURL = url
        model.videoState = VideoPresentationState(
            currentTime: 0, duration: 2, currentFrame: 0,
            totalFrames: 60, fps: 30, resolution: CGSize(width: 160, height: 90),
            sourceName: url.lastPathComponent
        )
        model.nleTimelinePrimaryFPS = 30
        let clip = makeNLESaveClip(
            id: "cleanup-source", order: 0, sourcePath: url.path,
            startFrame: 0, endFrame: 60, sourceStartFrame: 0,
            sourceEndFrame: 60, sourceMediaFrameCount: 60, fps: 30
        )
        model.nleTimelineClips = [clip]
        model.nleRuntimeAssetByClipID = [clip.id: AVURLAsset(url: url)]
        model.subtitles = [
            SubtitleSegment(index: 1, start: 0, end: 0.3, text: "음..."),
            SubtitleSegment(index: 2, start: 0.4, end: 1.2, text: "안녕하세요 여러분")
        ]
        model.waveformSpeechRanges = [WaveformSpeechRange(start: 0.4, end: 1.2)]
        if loadsVAD {
            model.waveformSpeechRegionLoadState = .loaded(requestID: UUID(), rangeCount: 1, detectorLabel: "fixture")
        }
        return model
    }

    @Test func speechCleanupCutsTheFillerLineInOneUndoStep() async throws {
        let model = try await speechCleanupFixture(filename: "speech-cleanup-filler.mov", loadsVAD: true)
        let undoCount = model.subtitleEditHistory.undoCount

        model.presentSpeechCleanup()
        await model.speechCleanup.waitForDetection()
        let state = try #require(model.speechCleanup.state)
        #expect(state.selectedCutPlan == [SpeechCleanupFrameRange(start: 0, end: 9)])

        await model.speechCleanup.applySelected()
        #expect(model.speechCleanup.state?.phase == .applied(rangeCount: 1, removedFrames: 9))
        #expect(model.videoState.totalFrames == 51)
        #expect(model.subtitleEditHistory.undoCount == undoCount + 1)
        let kept = try #require(model.subtitles.first { $0.text == "안녕하세요 여러분" })
        #expect(abs(kept.start - 0.1) < 0.0001)
        #expect(!model.subtitles.contains { $0.text == "음..." && !$0.isGap })

        // One undo restores the whole cut.
        model.speechCleanup.undoLastApply()
        #expect(model.nleTimelineClips.map(\.sourceFrameCount) == [60])
        #expect(model.subtitles.first { $0.text == "안녕하세요 여러분" }.map { abs($0.start - 0.4) < 0.0001 } == true)
        model.exitEditorSession()
    }

    @Test func speechCleanupRefusesWithoutSpeechDetection() async throws {
        let model = try await speechCleanupFixture(filename: "speech-cleanup-no-vad.mov", loadsVAD: false)
        #expect(model.speechCleanupSnapshot() == .unavailable(.speechDetectionMissing))
        model.exitEditorSession()
    }

    @Test func speechCleanupApplyRefusesAPlanAfterTheDocumentChanged() async throws {
        let model = try await speechCleanupFixture(filename: "speech-cleanup-stale.mov", loadsVAD: true)
        model.presentSpeechCleanup()
        await model.speechCleanup.waitForDetection()
        // An edit after the search bumps the subtitle revision.
        model.subtitles[1] = SubtitleSegment(id: model.subtitles[1].id, index: 2, start: 0.4, end: 1.2, text: "안녕하세요")
        await model.speechCleanup.applySelected()
        #expect(model.speechCleanup.state?.phase == .stale)
        #expect(model.videoState.totalFrames == 60)
        model.exitEditorSession()
    }
}
