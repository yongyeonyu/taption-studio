import Testing
import Foundation
@testable import Taption

/// Owner (2026-07-29): the silence highlight and the `I` alignment must read
/// ONE gap resolution. These tests pin that single source and the invariants
/// the alignment relies on.
struct SilenceGapPlayheadPolicyTests {
    private static let fps = 30.0

    private static func projectedRows(
        for captions: [SubtitleSegment],
        duration: TimeInterval
    ) -> [SubtitleSegment] {
        SubtitleTimelineRows.rows(
            for: captions,
            duration: duration,
            fps: fps,
            includeLeading: true,
            includeTrailing: true
        )
    }

    private static func resolution(
        captions: [SubtitleSegment],
        duration: TimeInterval,
        playheadFrame: Int
    ) -> SilenceGapPlayheadPolicy.Resolution? {
        let rows = projectedRows(for: captions, duration: duration)
        let index = FrameClockSegmentIndex(subtitles: rows, fps: fps)
        return SilenceGapPlayheadPolicy.resolve(
            projectedRows: rows,
            activeProjection: index.activeSegmentProjection(
                currentFrame: playheadFrame
            )
        )
    }

    @Test func playheadInsideSilenceResolvesBothNeighborCaptions() {
        let first = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "First")
        let second = SubtitleSegment(index: 2, start: 3.0, end: 4.0, text: "Second")

        let resolved = Self.resolution(
            captions: [first, second],
            duration: 5,
            playheadFrame: 45
        )

        #expect(resolved != nil)
        #expect(resolved?.precedingSubtitleID == first.id)
        #expect(resolved?.followingSubtitleID == second.id)
        #expect(resolved?.bridgesTwoSubtitles == true)
        #expect(resolved?.gapStartFrame == 30)
        #expect(resolved?.gapEndFrame == 90)
    }

    @Test func playheadInsideCaptionResolvesNoSilence() {
        let first = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "First")
        let second = SubtitleSegment(index: 2, start: 3.0, end: 4.0, text: "Second")

        #expect(
            Self.resolution(
                captions: [first, second],
                duration: 5,
                playheadFrame: 15
            ) == nil
        )
        #expect(
            Self.resolution(
                captions: [first, second],
                duration: 5,
                playheadFrame: 95
            ) == nil
        )
    }

    /// Half-open agreement: the caption's own start frame belongs to the
    /// CAPTION, not to the silence in front of it. The highlight uses the same
    /// projection, so the two can never disagree at a boundary frame.
    @Test func silenceEndFrameBelongsToTheFollowingCaption() {
        let first = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "First")
        let second = SubtitleSegment(index: 2, start: 3.0, end: 4.0, text: "Second")

        #expect(
            Self.resolution(
                captions: [first, second],
                duration: 5,
                playheadFrame: 30
            )?.bridgesTwoSubtitles == true
        )
        #expect(
            Self.resolution(
                captions: [first, second],
                duration: 5,
                playheadFrame: 90
            ) == nil
        )
    }

    @Test func leadingAndTrailingSilenceHaveOnlyOneNeighbor() {
        let only = SubtitleSegment(index: 1, start: 2.0, end: 3.0, text: "Only")

        let leading = Self.resolution(
            captions: [only],
            duration: 5,
            playheadFrame: 30
        )
        #expect(leading?.precedingSubtitleID == nil)
        #expect(leading?.followingSubtitleID == only.id)
        #expect(leading?.bridgesTwoSubtitles == false)

        let trailing = Self.resolution(
            captions: [only],
            duration: 5,
            playheadFrame: 120
        )
        #expect(trailing?.precedingSubtitleID == only.id)
        #expect(trailing?.followingSubtitleID == nil)
        #expect(trailing?.bridgesTwoSubtitles == false)
    }

    /// Both edges only ever grow inside a half-open silence, so the paired
    /// alignment can never collapse a caption to zero length.
    @Test func pairedAlignmentNeverShrinksEitherCaption() {
        #expect(
            SilenceGapPlayheadPolicy.alignmentGrowsBothCaptions(
                leftEndFrame: 30,
                rightStartFrame: 90,
                playheadFrame: 30
            )
        )
        #expect(
            SilenceGapPlayheadPolicy.alignmentGrowsBothCaptions(
                leftEndFrame: 30,
                rightStartFrame: 90,
                playheadFrame: 89
            )
        )
        #expect(
            !SilenceGapPlayheadPolicy.alignmentGrowsBothCaptions(
                leftEndFrame: 30,
                rightStartFrame: 90,
                playheadFrame: 90
            )
        )
        #expect(
            !SilenceGapPlayheadPolicy.alignmentGrowsBothCaptions(
                leftEndFrame: 30,
                rightStartFrame: 90,
                playheadFrame: 29
            )
        )
    }

    @Test func leadingGapRippleDeltaEndsAtPlayhead() {
        #expect(
            SilenceGapPlayheadPolicy.leadingGapRippleDelta(
                gapStartFrame: 0,
                gapEndFrame: 5,
                playheadFrame: 3
            ) == -2
        )
    }

    @Test func leadingGapRippleDeltaAdmitsZeroAndRejectsFollowingEdge() {
        #expect(
            SilenceGapPlayheadPolicy.leadingGapRippleDelta(
                gapStartFrame: 0,
                gapEndFrame: 5,
                playheadFrame: 0
            ) == -5
        )
        #expect(
            SilenceGapPlayheadPolicy.leadingGapRippleDelta(
                gapStartFrame: 0,
                gapEndFrame: 5,
                playheadFrame: 5
            ) == nil
        )
        #expect(
            SilenceGapPlayheadPolicy.leadingGapRippleDelta(
                gapStartFrame: 1,
                gapEndFrame: 5,
                playheadFrame: 3
            ) == nil
        )
    }

    @Test func leadingSilenceAtZeroRemovesOnlyTheCollapsedGap() throws {
        let gap = SubtitleSegment(index: 1, start: 0, end: 2, text: "", isGap: true)
        let cue = SubtitleSegment(index: 2, start: 2, end: 3, text: "First")
        let result = try #require(SubtitleSeamAlignment.leadingSilenceRippleRows(
            in: [gap, cue],
            gap: .init(
                gapSegmentID: gap.id,
                gapStartFrame: 0,
                gapEndFrame: 60,
                precedingSubtitleID: nil,
                followingSubtitleID: cue.id
            ),
            playheadFrame: 0,
            fps: 30
        ))
        #expect(result.count == 1)
        #expect(result[0].id == cue.id)
        #expect(result[0].text == cue.text)
        #expect(result[0].start == 0)
        #expect(result[0].end == 1)
    }

    /// The owner asked for a HIGHLIGHT, not for editable silence: a gap row tap
    /// still selects and never begins text editing, in either mode and even
    /// while an editing session holds the software keyboard.
    @Test func silenceRowTapStillNeverBeginsTextEditing() {
        for target in [SubtitleEditorTapTarget.rowChrome, .subtitleText] {
            for tapCount in [1, 2] {
                for hasSession in [false, true] {
                    #expect(
                        SubtitleEditorTapGesturePolicy.intent(
                            target: target,
                            tapCount: tapCount,
                            isGap: true,
                            isTextEditing: false,
                            hasActiveEditingSession: hasSession
                        ) == .select
                    )
                }
            }
        }
    }
}
