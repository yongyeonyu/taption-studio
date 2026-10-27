import CoreGraphics
import Foundation
import Testing
@testable import Taption

/// FEAT-027, the view model's two timelines. The editor draws the drawn one and
/// edits the stored one, and the whole projection design is only safe while the
/// two agree whenever nothing is deleted.
@MainActor
extension ContentViewModelTests {
    /// The swap the delete switch depends on: for a project with no deletes the
    /// drawn length is the length the app already computes from the clips, so
    /// serving it changes nothing. If this ever fails, every existing project
    /// changes shape the day the editor starts asking for the drawn timeline.
    @Test func aProjectWithoutDeletesDrawsExactlyWhatItStores() {
        let model = ContentViewModel()
        model.nleTimelineClips = [
            workingSetClip("a", 0, 60, order: 0),
            workingSetClip("b", 60, 180, order: 1)
        ]

        #expect(model.nleTimelineDisplay.isCompressed == false)
        #expect(model.nleTimelineDrawnClips == model.nleTimelineClips)
        #expect(model.nleTimelineDrawnTotalFrames == 180)
        #expect(model.nleTimelineDrawnTotalFrames == model.nleTimelineTotalFrames)
    }

    /// The stored timeline keeps the hidden clip at its frames; the drawn one
    /// closes over it. These are the two facts the delete switch will rely on,
    /// and they are the reason the drawn clips must never reach the engine.
    @Test func aHiddenClipStaysStoredAndLeavesTheDrawnTimeline() {
        let model = ContentViewModel()
        model.nleTimelineClips = [
            workingSetClip("a", 0, 60, order: 0),
            workingSetClip("b", 60, 120, order: 1, deleted: true),
            workingSetClip("c", 120, 180, order: 2)
        ]

        #expect(model.nleTimelineClips.map(\.id) == ["a", "b", "c"])
        #expect(model.nleTimelineDisplay.timelineFrameCount == 180)
        #expect(model.nleTimelineDisplay.isCompressed)

        #expect(model.nleTimelineDrawnClips.map(\.id) == ["a", "c"])
        #expect(model.nleTimelineDrawnClips.map(\.timelineStartFrame) == [0, 60])
        #expect(model.nleTimelineDrawnTotalFrames == 120)
    }

    /// The memo is keyed on the clips revision, so a new clips array must never
    /// be served the previous answer. A stale cache here would draw the timeline
    /// that was there one edit ago.
    @Test func theDrawnTimelineFollowsTheClips() {
        let model = ContentViewModel()
        model.nleTimelineClips = [workingSetClip("a", 0, 60, order: 0)]
        #expect(model.nleTimelineDrawnTotalFrames == 60)

        model.nleTimelineClips = [
            workingSetClip("a", 0, 60, order: 0),
            workingSetClip("b", 60, 120, order: 1, deleted: true),
            workingSetClip("c", 120, 150, order: 2)
        ]
        #expect(model.nleTimelineDisplay.isCompressed)
        #expect(model.nleTimelineDrawnClips.map(\.id) == ["a", "c"])
        #expect(model.nleTimelineDrawnTotalFrames == 90)

        model.nleTimelineClips = [
            workingSetClip("a", 0, 60, order: 0),
            workingSetClip("b", 60, 120, order: 1),
            workingSetClip("c", 120, 150, order: 2)
        ]
        #expect(model.nleTimelineDisplay.isCompressed == false)
        #expect(model.nleTimelineDrawnTotalFrames == 150)
    }

    /// Restoring a clip puts the length back, because nothing about the stored
    /// timeline moved while it was hidden.
    ///
    /// The hidden step asserts the drawn clips and not only the drawn length: a
    /// negative control showed that a length-only assertion survives a
    /// projection that returns the stored clips, because by the time the clip is
    /// restored the two are equal again.
    @Test func restoringAHiddenClipRestoresTheDrawnLength() {
        let model = ContentViewModel()
        let visible = [
            workingSetClip("a", 0, 60, order: 0),
            workingSetClip("b", 60, 120, order: 1),
            workingSetClip("c", 120, 180, order: 2)
        ]
        model.nleTimelineClips = [
            visible[0],
            workingSetClip("b", 60, 120, order: 1, deleted: true),
            visible[2]
        ]
        #expect(model.nleTimelineDrawnTotalFrames == 120)
        #expect(model.nleTimelineDrawnClips.map(\.id) == ["a", "c"])

        model.nleTimelineClips = visible
        #expect(model.nleTimelineDrawnTotalFrames == 180)
        #expect(model.nleTimelineDrawnClips == visible)
    }
    /// The video envelope is the pivot of the whole switch. `videoState` is what
    /// the canvas measures the timeline by, and `editableTimelineTotalFrames` is a
    /// `max` over it, so an envelope built from the stored clips would keep the
    /// hole's width on screen no matter what the drawing code did.
    @Test func aHiddenClipLeavesTheVideoEnvelope() {
        let model = ContentViewModel()
        model.nleTimelineClips = [
            workingSetClip("a", 0, 60, order: 0),
            workingSetClip("b", 60, 120, order: 1, deleted: true),
            workingSetClip("c", 120, 180, order: 2)
        ]
        model.refreshNLETimelinePresentation(
            focusFrame: 0,
            sourceName: "test",
            resolution: CGSize(width: 1_920, height: 1_080),
            details: .empty,
            sourceTimecode: nil
        )

        #expect(model.videoState.totalFrames == 120)
        #expect(model.videoState.duration == FrameClockSync.time(for: 120, fps: 30))
        // The stored timeline still holds all three clips and its own length.
        #expect(model.nleTimelineClips.count == 3)
        #expect(model.nleTimelineTotalFrames == 180)
    }

    /// The identity half of the same rule: with nothing deleted the envelope is
    /// the number it has always been, so the switch cannot reshape an existing
    /// project.
    @Test func aProjectWithoutDeletesKeepsItsVideoEnvelope() {
        let model = ContentViewModel()
        model.nleTimelineClips = [
            workingSetClip("a", 0, 60, order: 0),
            workingSetClip("b", 60, 180, order: 1)
        ]
        model.refreshNLETimelinePresentation(
            focusFrame: 0,
            sourceName: "test",
            resolution: CGSize(width: 1_920, height: 1_080),
            details: .empty,
            sourceTimecode: nil
        )

        #expect(model.videoState.totalFrames == 180)
        #expect(model.videoState.totalFrames == model.nleTimelineTotalFrames)
    }

    /// Every waveform computation reads the drawn clips, because the waveform is
    /// the composition's and the composition is drawn. This pins the seam those
    /// call sites share, so the rule is testable in one place instead of six.
    @Test func thePresentedWaveformDescribesTheDrawnTimeline() {
        let model = ContentViewModel()
        let visible = [
            workingSetClip("a", 0, 60, order: 0),
            workingSetClip("b", 60, 120, order: 1),
            workingSetClip("c", 120, 180, order: 2)
        ]
        model.nleTimelineClips = visible
        #expect(model.nleWaveformTimelineClips == model.nleTimelineClips)

        model.nleTimelineClips = [
            visible[0],
            workingSetClip("b", 60, 120, order: 1, deleted: true),
            visible[2]
        ]
        #expect(model.nleWaveformTimelineClips.map(\.id) == ["a", "c"])
        #expect(model.nleWaveformTimelineClips.map(\.timelineStartFrame) == [0, 60])
    }

    /// The speech marks are painted over the waveform, and the waveform is the
    /// composition's — drawn. A mark left at stored time points at footage the
    /// delete removed, so the drawing has to project them the same way the
    /// export projects subtitle times.
    @Test func theSpeechMarksAreDrawnOnTheDrawnTimeline() {
        let model = ContentViewModel()
        let visible = [
            workingSetClip("a", 0, 60, order: 0),
            workingSetClip("b", 60, 120, order: 1),
            workingSetClip("c", 120, 180, order: 2)
        ]
        let storedRanges = [
            WaveformSpeechRange(start: 0.5, end: 1.5),
            WaveformSpeechRange(start: 2.5, end: 3.5)
        ]
        model.nleTimelineClips = visible
        model.waveformSpeechRanges = storedRanges
        // Identity while nothing is deleted, so an ordinary project is untouched.
        #expect(model.waveformSpeechRangesOnDrawnTimeline == storedRanges)

        // Hide the middle clip (60..120 frames at 30 fps = 2 s..4 s). The mark
        // inside it collapses out; the one after it moves left by the hole.
        model.nleTimelineClips = [
            visible[0],
            workingSetClip("b", 60, 120, order: 1, deleted: true),
            visible[2]
        ]
        let drawn = model.waveformSpeechRangesOnDrawnTimeline
        #expect(drawn.count == 1)
        #expect(abs((drawn.first?.start ?? -1) - 0.5) < 0.0001)
        #expect(abs((drawn.first?.end ?? -1) - 1.5) < 0.0001)

        // The stored list is what the cut engine, VAD and every clip remap read,
        // and it did not move.
        #expect(model.waveformSpeechRanges == storedRanges)
    }

    /// Two marks that a delete pulls together become one. Drawing them apart
    /// would put a seam on the waveform where the audio is continuous.
    @Test func speechMarksPulledTogetherByADeleteAreDrawnAsOne() {
        let model = ContentViewModel()
        let visible = [
            workingSetClip("a", 0, 60, order: 0),
            workingSetClip("b", 60, 120, order: 1),
            workingSetClip("c", 120, 180, order: 2)
        ]
        model.nleTimelineClips = [
            visible[0],
            workingSetClip("b", 60, 120, order: 1, deleted: true),
            visible[2]
        ]
        // One ends exactly where the hidden clip starts; the other begins inside
        // the hole and runs past its end, so the delete pulls their drawn ends
        // together.
        model.waveformSpeechRanges = [
            WaveformSpeechRange(start: 1.0, end: 2.0),
            WaveformSpeechRange(start: 3.0, end: 5.0)
        ]

        let drawn = model.waveformSpeechRangesOnDrawnTimeline
        #expect(drawn.count == 1)
        #expect(abs((drawn.first?.start ?? -1) - 1.0) < 0.0001)
        #expect(abs((drawn.first?.end ?? -1) - 3.0) < 0.0001)
    }
}

private func workingSetClip(
    _ id: String,
    _ start: Int,
    _ end: Int,
    order: Int,
    deleted: Bool = false
) -> AISSProjectMappedClip {
    let frameCount = max(1, end - start)
    return AISSProjectMappedClip(
        id: id,
        order: order,
        kind: .video,
        sourceURL: URL(fileURLWithPath: "/tmp/\(id).mov"),
        displayName: "\(id).mov",
        timelineStartFrame: start,
        timelineEndFrame: end,
        timelineStart: FrameClockSync.time(for: start, fps: 30),
        timelineEnd: FrameClockSync.time(for: end, fps: 30),
        sourceFrameCount: frameCount,
        sourceDuration: FrameClockSync.time(for: frameCount, fps: 30),
        sourceStartFrame: 0,
        sourceEndFrame: frameCount,
        sourceMediaFrameCount: frameCount,
        fps: 30,
        sourceSize: CGSize(width: 1_920, height: 1_080),
        sourceInstanceID: "instance_\(id)",
        isDeleted: deleted
    )
}
