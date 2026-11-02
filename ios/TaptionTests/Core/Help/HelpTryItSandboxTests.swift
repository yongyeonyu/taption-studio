import Foundation
import Testing
import UIKit
@testable import Taption

/// The sample timeline behind "I'll try it". The gestures are the editor's own; what
/// can go wrong here is what each callback does to the sample.
@MainActor
struct HelpTryItSandboxTests {
    private func sandbox() -> HelpTryItSandbox {
        HelpTryItSandbox(start: HelpRealStageContent())
    }

    private func frame(_ time: TimeInterval) -> Int {
        Int((time * HelpTryItSandbox.fps).rounded())
    }

    @Test func aTrackpadScrubMovesThePlayheadAndStaysInsideTheProject() {
        let model = sandbox()
        model.callbacks.onTrackpadPlayheadScrubToFrame(42, false, .touchWidget)
        #expect(model.playheadFrame == 42)
        model.callbacks.onTrackpadPlayheadScrubToFrame(99_999, true, .touchWidget)
        #expect(model.playheadFrame == HelpTryItSandbox.totalFrames)
        #expect(!model.canUndo)
    }

    @Test func aSliceSplitsTheRowUnderThePlayheadAndUndoRestoresIt() {
        let model = sandbox()
        let before = model.subtitles
        let row = before[0]
        let middle = (frame(row.start) + frame(row.end)) / 2
        model.scrub(to: middle)
        model.callbacks.onTrackpadTwoFingerSliceTriggered()
        #expect(model.subtitles.count == before.count + 1)
        #expect(frame(model.subtitles[0].end) == middle)
        #expect(frame(model.subtitles[1].start) == middle)
        #expect(model.callbacks.onTrackpadHistoryAction(.undo))
        #expect(model.subtitles == before)
        #expect(model.callbacks.onTrackpadHistoryAction(.redo))
        #expect(model.subtitles.count == before.count + 1)
        #expect(model.callbacks.onTrackpadHistoryAction(.redo) == false)
    }

    /// Discriminating case: outside every row there is nothing to slice.
    @Test func aSliceInASilenceChangesNothing() {
        let model = sandbox()
        let before = model.subtitles
        model.scrub(to: frame(before[0].end) + 2)
        model.callbacks.onTrackpadTwoFingerSliceTriggered()
        #expect(model.subtitles == before)
        #expect(!model.canUndo)
    }

    @Test func aBoundaryDragStopsAtTheNeighbour() {
        let model = sandbox()
        let first = model.subtitles[0]
        let secondStart = model.subtitles[1].start
        model.callbacks.onFinishSubtitleBoundaryDrag(first.id, .end, .pairedBoundary, HelpTryItSandbox.totalFrames)
        #expect(model.subtitles[0].end == secondStart)
        #expect(model.subtitles[0].id == first.id)
    }

    @Test func aClipSliceGoesThroughTheEditorAndKeepsFrames() {
        let model = sandbox()
        let clip = model.clips[0]
        model.selectClip(clip.id)
        model.scrub(to: 100)
        model.callbacks.onTrackpadTwoFingerSliceTriggered()
        #expect(model.clips.count == 2)
        #expect(model.clips[0].timelineEndFrame == 100)
        #expect(model.clips[1].timelineStartFrame == 100)
        #expect(model.clips[1].timelineEndFrame == clip.timelineEndFrame)
    }

    @Test func playbackAdvancesAndStops() async throws {
        let model = sandbox()
        let start = model.playheadFrame
        model.togglePlayback()
        try await Task.sleep(for: .milliseconds(300))
        model.stop()
        let stopped = model.playheadFrame
        #expect(stopped > start)
        try await Task.sleep(for: .milliseconds(150))
        #expect(model.playheadFrame == stopped)
        #expect(!model.isPlaying)
    }
}

/// The window gestures of the editor stop beneath a tour or Help; a surface inside Help keeps its own.
@MainActor
struct VideoSurfaceControlExclusionOwnerTests {
    @Test func aSurfaceOutsideTheExemptScreenIsExcludedAndOneInsideIsNot() {
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 400, height: 400))
        window.isHidden = false
        let editor = UIView(frame: window.bounds)
        let helpController = UIViewController()
        helpController.view.frame = window.bounds
        let exclusion = VideoSurfaceControlExclusionView(frame: window.bounds)
        exclusion.exemptsOwnScreen = true
        let stage = UIView(frame: window.bounds)
        helpController.view.addSubview(exclusion)
        helpController.view.addSubview(stage)
        window.addSubview(editor)
        window.addSubview(helpController.view)
        VideoSurfaceControlExclusionRegistry.register(exclusion)
        defer { VideoSurfaceControlExclusionRegistry.unregister(exclusion) }
        let point = CGPoint(x: 50, y: 50)

        #expect(VideoSurfaceControlExclusionRegistry.contains(point, in: window, owner: editor))
        #expect(VideoSurfaceControlExclusionRegistry.contains(point, in: window))
        #expect(!VideoSurfaceControlExclusionRegistry.contains(point, in: window, owner: stage))
    }

    /// Discriminating case: a tour's exclusion has no exempt screen, so nothing keeps its gestures.
    @Test func aPlainExclusionExemptsNothing() {
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 400, height: 400))
        window.isHidden = false
        let controller = UIViewController()
        controller.view.frame = window.bounds
        let exclusion = VideoSurfaceControlExclusionView(frame: window.bounds)
        let surface = UIView(frame: window.bounds)
        controller.view.addSubview(exclusion)
        controller.view.addSubview(surface)
        window.addSubview(controller.view)
        VideoSurfaceControlExclusionRegistry.register(exclusion)
        defer { VideoSurfaceControlExclusionRegistry.unregister(exclusion) }

        #expect(VideoSurfaceControlExclusionRegistry.contains(CGPoint(x: 50, y: 50), in: window, owner: surface))
    }
}
