import FinalierProjectFormatKit
import Testing
@testable import Taption

struct YouTubeChapterExportTests {
    // 30 fps keeps frame -> seconds exact: frame N -> N/30 seconds.
    private let fps = 30.0

    @Test func emptyMarkersReturnNil() {
        #expect(YouTubeChapterExport.chapterText(markers: [], fps: fps) == nil)
    }

    @Test func firstChapterIsPinnedToZero() {
        // Earliest marker sits at 30s but must still emit 0:00 (YouTube rule).
        let markers = [
            TimelineMarker(id: "a", frame: 900, label: "Intro"),
            TimelineMarker(id: "b", frame: 3_690, label: "Topic")
        ]
        let lines = YouTubeChapterExport.chapterLines(markers: markers, fps: fps)
        #expect(lines == ["0:00 Intro", "2:03 Topic"])
    }

    @Test func timestampsUseRealMarkerTimesAfterFirst() {
        let markers = [
            TimelineMarker(id: "a", frame: 0, label: "Start"),
            TimelineMarker(id: "b", frame: 900, label: "Middle"),
            TimelineMarker(id: "c", frame: 108_000, label: "End")
        ]
        let lines = YouTubeChapterExport.chapterLines(markers: markers, fps: fps)
        #expect(lines == ["0:00 Start", "0:30 Middle", "1:00:00 End"])
    }

    @Test func markersAreSortedByFrame() {
        let markers = [
            TimelineMarker(id: "b", frame: 900, label: "Second"),
            TimelineMarker(id: "a", frame: 0, label: "First")
        ]
        let lines = YouTubeChapterExport.chapterLines(markers: markers, fps: fps)
        #expect(lines == ["0:00 First", "0:30 Second"])
    }

    @Test func emptyMemoFallsBackToChapterNumber() {
        let markers = [
            TimelineMarker(id: "a", frame: 0, label: ""),
            TimelineMarker(id: "b", frame: 900, label: "  ")
        ]
        let lines = YouTubeChapterExport.chapterLines(markers: markers, fps: fps)
        #expect(lines == ["0:00 Chapter 1", "0:30 Chapter 2"])
    }

    @Test func multilineMemoIsFlattenedToSingleLine() {
        let markers = [TimelineMarker(id: "a", frame: 0, label: "Line one\nLine two")]
        let lines = YouTubeChapterExport.chapterLines(markers: markers, fps: fps)
        #expect(lines == ["0:00 Line one Line two"])
    }

    @Test func chapterTextJoinsLinesWithNewlines() {
        let markers = [
            TimelineMarker(id: "a", frame: 0, label: "One"),
            TimelineMarker(id: "b", frame: 900, label: "Two")
        ]
        #expect(YouTubeChapterExport.chapterText(markers: markers, fps: fps) == "0:00 One\n0:30 Two")
    }

    @Test func timestampFormatsSecondsMinutesAndHours() {
        #expect(TaptionChapterTextCodec.timestamp(forSeconds: 0) == "0:00")
        #expect(TaptionChapterTextCodec.timestamp(forSeconds: 5) == "0:05")
        #expect(TaptionChapterTextCodec.timestamp(forSeconds: 83) == "1:23")
        #expect(TaptionChapterTextCodec.timestamp(forSeconds: 3_723) == "1:02:03")
    }

    @Test func onlyChapterKindMarkersFeedTheExport() {
        // Owner (07-17): plain memos stay private; only YouTube-chapter
        // markers appear in the exported block.
        let markers = [
            TimelineMarker(id: "a", frame: 0, label: "Private note"),
            TimelineMarker(id: "b", frame: 900, label: "note b", chapterTitle: "Intro"),
            TimelineMarker(id: "c", frame: 3_690, chapterTitle: "Topic")
        ]
        let chapterOnly = YouTubeChapterExport.chapterMarkers(markers)
        #expect(chapterOnly.map(\.id) == ["b", "c"])
        let lines = YouTubeChapterExport.chapterLines(markers: chapterOnly, fps: fps)
        #expect(lines == ["0:00 Intro", "2:03 Topic"])

        // All-memo projects export nothing.
        #expect(YouTubeChapterExport.chapterMarkers([markers[0]]).isEmpty)
    }
}
