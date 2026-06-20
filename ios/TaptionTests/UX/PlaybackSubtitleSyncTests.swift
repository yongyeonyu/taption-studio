import Testing
@testable import Taption

struct PlaybackSubtitleSyncTests {
    @Test func findsActiveSubtitleByFrameIncludingSilenceRows() {
        let gap = SubtitleSegment(index: 0, start: 0, end: 1, text: "", isGap: true)
        let first = SubtitleSegment(index: 1, start: 1, end: 2, text: "First")
        let second = SubtitleSegment(index: 2, start: 3, end: 4, text: "Second")

        #expect(PlaybackSubtitleSync.activeSubtitleID(in: [gap, first, second], currentFrame: 15, fps: 30) == gap.id)
        #expect(PlaybackSubtitleSync.activeSubtitleID(in: [gap, first, second], currentFrame: 30, fps: 30) == first.id)
        #expect(PlaybackSubtitleSync.activeSubtitleID(in: [gap, first, second], currentFrame: 60, fps: 30) == nil)
        #expect(PlaybackSubtitleSync.activeSubtitleID(in: [gap, first, second], currentFrame: 90, fps: 30) == second.id)
    }

    @Test func playbackFrameWinsOverManualSelectionOnlyWhilePlaying() {
        let first = SubtitleSegment(index: 1, start: 0, end: 1, text: "First")
        let second = SubtitleSegment(index: 2, start: 2, end: 3, text: "Second")
        let subtitles = [first, second]

        #expect(
            PlaybackSubtitleSync.resolvedActiveSubtitleID(
                in: subtitles,
                currentFrame: 75,
                fps: 30,
                selectedSubtitleID: first.id,
                isPlaying: false
            ) == first.id
        )
        #expect(
            PlaybackSubtitleSync.resolvedActiveSubtitleID(
                in: subtitles,
                currentFrame: 75,
                fps: 30,
                selectedSubtitleID: first.id,
                isPlaying: true
            ) == second.id
        )
    }

    @Test func activeSubtitleResolvesToNilInSilenceGapInBothModes() {
        let first = SubtitleSegment(index: 1, start: 1.0, end: 2.0, text: "First")
        let second = SubtitleSegment(index: 2, start: 3.0, end: 4.0, text: "Second")
        let subtitles = [first, second]

        #expect(
            PlaybackSubtitleSync.resolvedActiveSubtitleID(
                in: subtitles,
                currentFrame: 15,
                fps: 30,
                selectedSubtitleID: nil,
                isPlaying: false
            ) == nil
        )

        #expect(
            PlaybackSubtitleSync.resolvedActiveSubtitleID(
                in: subtitles,
                currentFrame: 75,
                fps: 30,
                selectedSubtitleID: nil,
                isPlaying: false
            ) == nil
        )

        #expect(
            PlaybackSubtitleSync.resolvedActiveSubtitleID(
                in: subtitles,
                currentFrame: 135,
                fps: 30,
                selectedSubtitleID: nil,
                isPlaying: false
            ) == nil
        )
    }

    @Test func activeSubtitleTextMatchesEditorDisplayText() {
        let subtitle = SubtitleSegment(index: 1, start: 0, end: 1, text: "Line", source: "detail")
        let gap = SubtitleSegment(index: 0, start: 1, end: 2, text: "", isGap: true)

        #expect(PlaybackSubtitleSync.activeSubtitleText(in: [subtitle, gap], activeSubtitleID: subtitle.id) == "Line")
        #expect(PlaybackSubtitleSync.activeSubtitleText(in: [subtitle, gap], activeSubtitleID: gap.id) == "")
    }
}
