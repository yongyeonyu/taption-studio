import CoreGraphics
import Foundation
import TaptionCoreEngine
import Testing
@testable import Taption

/// How long the playback composition is built to.
///
/// Two things shorten the timeline and only one of them used to reach this
/// number. A delete was handled in FEAT-027 4c: the composition was built to the
/// drawn clip total instead of the stored one, because a hidden clip contributes
/// no frames. A dissolve was not, and it removes frames the same way — the
/// overlap between two clips. On the iPad on 2026-10-28 the player item stayed at
/// 5400 while the timeline was 5385 after a 15-frame dissolve, so playback ran
/// past the last frame into black.
///
/// The delete half lives in `ContentViewModelTests+DrawnStripFrames.swift`, where
/// the tombstone model helpers are.
@MainActor
extension ContentViewModelTests {
    /// Nothing is deleted and nothing dissolves, so the composition is exactly as
    /// long as the clips — the value every project had before transitions existed.
    @Test func theCompositionIsAsLongAsTheClipsWhenNothingShortensThem() {
        let model = compositionLengthModel(clipCount: 2)

        #expect(model.nleTimelineDisplay.isCompressed == false)
        #expect(model.nleTimelineDrawnTotalFrames == 60)
        #expect(model.nleTimelineTotalFrames == 60)
        #expect(model.nlePlaybackMinimumTimelineFrames() == 60)
    }

    /// A dissolve overlaps its two clips, so the film is shorter than the clips
    /// are. The composition follows it; the drawn clip total does not.
    @Test func aDissolveShortensTheCompositionWithTheTimeline() {
        let model = compositionLengthModel(clipCount: 2)
        model.nleClipTransitions = [
            NLEClipTransition(
                leftClipID: "clip_0_first",
                rightClipID: "clip_1_second",
                durationFrames: 6
            )
        ]

        #expect(model.nleTimelineTotalFrames == 54, "60 frames of clip, 6 of overlap")
        // The negative control: this is the number the composition used to be
        // built to, and it still counts the frames the dissolve removes.
        #expect(model.nleTimelineDrawnTotalFrames == 60)
        #expect(model.nlePlaybackMinimumTimelineFrames() == 54)
    }

    /// A subtitle that runs to the last frame adds nothing to the length — it is
    /// inside the film. Only the part hanging past the end does.
    @Test func aSubtitleAddsOnlyThePartThatHangsPastTheEnd() {
        let model = compositionLengthModel(clipCount: 2)
        model.nleClipTransitions = [
            NLEClipTransition(
                leftClipID: "clip_0_first",
                rightClipID: "clip_1_second",
                durationFrames: 6
            )
        ]

        model.subtitles = [
            SubtitleSegment(
                index: 1,
                start: FrameClockSync.time(for: 0, fps: 30),
                end: FrameClockSync.time(for: 60, fps: 30),
                text: "runs to the last frame"
            )
        ]
        #expect(
            model.nlePlaybackMinimumTimelineFrames() == 54,
            "a row ending with the picture must not put the dissolve's frames back"
        )

        model.subtitles = [
            SubtitleSegment(
                index: 1,
                start: FrameClockSync.time(for: 40, fps: 30),
                end: FrameClockSync.time(for: 70, fps: 30),
                text: "hangs 10 frames past the end"
            )
        ]
        #expect(
            model.nlePlaybackMinimumTimelineFrames() == 64,
            "54 frames of film plus the 10 the row hangs past it"
        )
    }

    /// Two dissolves overlap twice, so the composition is short by their sum.
    @Test func everyDissolveTakesItsFramesOffTheComposition() {
        let model = compositionLengthModel(clipCount: 3)
        model.nleClipTransitions = [
            NLEClipTransition(
                leftClipID: "clip_0_first",
                rightClipID: "clip_1_second",
                durationFrames: 6
            ),
            NLEClipTransition(
                leftClipID: "clip_1_second",
                rightClipID: "clip_2_third",
                durationFrames: 9
            )
        ]

        #expect(model.nleTimelineDrawnTotalFrames == 90)
        #expect(model.nlePlaybackMinimumTimelineFrames() == 75, "90 - 6 - 9")
    }
}

// MARK: - Helpers

/// One second per clip at 30 fps, so every frame number is readable: two clips
/// span 60 frames, three span 90.
@MainActor
private func compositionLengthModel(clipCount: Int) -> ContentViewModel {
    let model = ContentViewModel(previewMode: false)
    model.editorInterfaceSettings.enableMagnetSnapping = false
    let names = ["First", "Second", "Third"]
    for index in 0..<clipCount {
        appendNLEMetadataClip(
            to: model,
            sourceName: "\(names[index]).mov",
            duration: 1,
            fps: 30,
            resolution: CGSize(width: 1_920, height: 1_080)
        )
    }
    return model
}
