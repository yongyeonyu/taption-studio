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

    @Test func activeSubtitleTextMatchesEditorDisplayText() {
        let subtitle = SubtitleSegment(index: 1, start: 0, end: 1, text: "Line", source: "detail")
        let gap = SubtitleSegment(index: 0, start: 1, end: 2, text: "", isGap: true)

        #expect(PlaybackSubtitleSync.activeSubtitleText(in: [subtitle, gap], activeSubtitleID: subtitle.id) == "Line")
        #expect(PlaybackSubtitleSync.activeSubtitleText(in: [subtitle, gap], activeSubtitleID: gap.id) == "")
    }

    @Test func rangeIndexFindsActiveSubtitleWithoutLinearScanWhenRowsAreOrdered() {
        let gap = SubtitleSegment(index: 0, start: 0, end: 1, text: "", isGap: true)
        let first = SubtitleSegment(index: 1, start: 1, end: 2, text: "First")
        let second = SubtitleSegment(index: 2, start: 3, end: 4, text: "Second")
        let subtitles = [gap, first, second]
        let index = PlaybackSubtitleRangeIndex(subtitles: subtitles, fps: 30)

        #expect(index.isOrderedNonOverlapping)
        #expect(index.activeSubtitleID(currentFrame: -10, fallbackSubtitles: subtitles, fps: 30) == gap.id)
        #expect(index.activeSubtitleID(currentFrame: 15, fallbackSubtitles: subtitles, fps: 30) == gap.id)
        #expect(index.activeSubtitleID(currentFrame: 30, fallbackSubtitles: subtitles, fps: 30) == first.id)
        #expect(index.activeSubtitleID(currentFrame: 60, fallbackSubtitles: subtitles, fps: 30) == nil)
        #expect(index.activeSubtitleID(currentFrame: 90, fallbackSubtitles: subtitles, fps: 30) == second.id)
        #expect(index.activeSubtitleID(currentFrame: 150, fallbackSubtitles: subtitles, fps: 30) == second.id)
    }

    @Test func rangeIndexFallsBackToLinearScanForOverlappingRows() {
        let first = SubtitleSegment(index: 1, start: 0, end: 2, text: "First")
        let second = SubtitleSegment(index: 2, start: 1, end: 3, text: "Second")
        let subtitles = [first, second]
        let index = PlaybackSubtitleRangeIndex(subtitles: subtitles, fps: 30)

        #expect(!index.isOrderedNonOverlapping)
        #expect(index.activeSubtitleID(currentFrame: 45, fallbackSubtitles: subtitles, fps: 30) == first.id)
    }

    @Test func rangeIndexResolvedActiveSubtitlePreservesSelectionPolicy() {
        let first = SubtitleSegment(index: 1, start: 0, end: 1, text: "First")
        let second = SubtitleSegment(index: 2, start: 2, end: 3, text: "Second")
        let subtitles = [first, second]
        let index = PlaybackSubtitleRangeIndex(subtitles: subtitles, fps: 30)

        #expect(
            PlaybackSubtitleSync.resolvedActiveSubtitleID(
                rangeIndex: index,
                fallbackSubtitles: subtitles,
                currentFrame: 75,
                fps: 30,
                selectedSubtitleID: first.id,
                isPlaying: false
            ) == first.id
        )
        #expect(
            PlaybackSubtitleSync.resolvedActiveSubtitleID(
                rangeIndex: index,
                fallbackSubtitles: subtitles,
                currentFrame: 75,
                fps: 30,
                selectedSubtitleID: first.id,
                isPlaying: true
            ) == second.id
        )
    }
}
