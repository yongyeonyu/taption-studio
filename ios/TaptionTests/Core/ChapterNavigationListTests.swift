import Foundation
import FinalierProjectFormatKit
import Testing
@testable import Taption

struct ChapterNavigationListTests {
    // 30 fps keeps frame -> seconds exact: frame N -> N/30 seconds.
    private let fps = 30.0

    @Test func emptyMarkersProduceNoRows() {
        #expect(ChapterNavigationList.entries(markers: [], fps: fps).isEmpty)
        #expect(ChapterNavigationList.currentIndex(entries: [], frame: 0) == nil)
        #expect(ChapterNavigationList.currentEntryID(entries: [], frame: 0) == nil)
    }

    @Test func rowsAreSortedByFrameAndIndexedFromZero() {
        let markers = [
            TimelineMarker(id: "b", frame: 900, chapterTitle: "Second"),
            TimelineMarker(id: "a", frame: 0, chapterTitle: "First"),
            TimelineMarker(id: "c", frame: 108_000, chapterTitle: "Third")
        ]
        let entries = ChapterNavigationList.entries(markers: markers, fps: fps)
        #expect(entries.map(\.id) == ["a", "b", "c"])
        #expect(entries.map(\.index) == [0, 1, 2])
        #expect(entries.map(\.title) == ["First", "Second", "Third"])
    }

    @Test func rowTimestampsUseRealPositionsIncludingTheFirstRow() {
        // The export pins its first line to 0:00 for YouTube; the navigation
        // list must instead show where tapping the row actually lands.
        let markers = [
            TimelineMarker(id: "a", frame: 900, chapterTitle: "Intro"),
            TimelineMarker(id: "b", frame: 3_690, chapterTitle: "Topic"),
            TimelineMarker(id: "c", frame: 108_000, chapterTitle: "Outro")
        ]
        let entries = ChapterNavigationList.entries(markers: markers, fps: fps)
        #expect(entries.map(\.timestamp) == ["0:30", "2:03", "1:00:00"])

        // The export path is unchanged by the list existing.
        #expect(
            YouTubeChapterExport.chapterLines(markers: markers, fps: fps)
                == ["0:00 Intro", "2:03 Topic", "1:00:00 Outro"]
        )
    }

    @Test func panelCopyPreservesTheFirstMarkerProjectTimestamp() {
        let markers = [
            TimelineMarker(id: "a", frame: 900, chapterTitle: "Intro"),
            TimelineMarker(id: "b", frame: 3_690, chapterTitle: "Topic")
        ]
        let entries = ChapterNavigationList.entries(markers: markers, fps: fps)

        #expect(
            ChapterNavigationList.copyText(entries: entries)
                == "0:30 Intro\n2:03 Topic"
        )
        // The externally exported YouTube text remains deliberately zero-based.
        #expect(
            YouTubeChapterExport.chapterLines(markers: markers, fps: fps)
                == ["0:00 Intro", "2:03 Topic"]
        )
    }

    @Test func seekTargetIsTheMarkerFrameForEveryRow() {
        let markers = [
            TimelineMarker(id: "a", frame: 901, chapterTitle: "Intro"),
            TimelineMarker(id: "b", frame: 3_691, chapterTitle: "Topic")
        ]
        let entries = ChapterNavigationList.entries(markers: markers, fps: fps)
        // Exact frames, not seconds rounded back through the timestamp text.
        #expect(entries.map(\.frame) == [901, 3_691])
        // Row id is the marker id, so the row reuses jumpToMarker(id:).
        #expect(entries.map(\.id) == ["a", "b"])
    }

    @Test func missingTitleFallsBackToChapterNumber() {
        let markers = [
            TimelineMarker(id: "a", frame: 0, label: ""),
            TimelineMarker(id: "b", frame: 900, label: "  "),
            TimelineMarker(id: "c", frame: 1_800, chapterTitle: "Named")
        ]
        let entries = ChapterNavigationList.entries(markers: markers, fps: fps)
        #expect(entries.map(\.title) == ["Chapter 1", "Chapter 2", "Named"])
    }

    @Test func memoIsUsedWhenNoChapterTitleIsSet() {
        let markers = [TimelineMarker(id: "a", frame: 0, label: "Memo line one\nline two")]
        let entries = ChapterNavigationList.entries(markers: markers, fps: fps)
        #expect(entries.map(\.title) == ["Memo line one line two"])
    }

    @Test func titlesAreLengthCappedLikeTheExport() {
        let long = String(repeating: "x", count: 250)
        let entries = ChapterNavigationList.entries(
            markers: [TimelineMarker(id: "a", frame: 0, chapterTitle: long)],
            fps: fps
        )
        #expect(entries[0].title.count == TaptionChapterTextCodec.maximumTitleLength)
    }

    @Test func currentChapterIsTheLastOneAtOrBeforeThePlayhead() {
        let entries = ChapterNavigationList.entries(
            markers: [
                TimelineMarker(id: "a", frame: 900, chapterTitle: "One"),
                TimelineMarker(id: "b", frame: 1_800, chapterTitle: "Two"),
                TimelineMarker(id: "c", frame: 3_600, chapterTitle: "Three")
            ],
            fps: fps
        )
        #expect(ChapterNavigationList.currentIndex(entries: entries, frame: 900) == 0)
        #expect(ChapterNavigationList.currentIndex(entries: entries, frame: 1_799) == 0)
        #expect(ChapterNavigationList.currentIndex(entries: entries, frame: 1_800) == 1)
        #expect(ChapterNavigationList.currentIndex(entries: entries, frame: 3_599) == 1)
        #expect(ChapterNavigationList.currentIndex(entries: entries, frame: 3_600) == 2)
        #expect(ChapterNavigationList.currentIndex(entries: entries, frame: 999_999) == 2)
        #expect(ChapterNavigationList.currentEntryID(entries: entries, frame: 1_800) == "b")
    }

    @Test func firstChapterOwnsEverythingBeforeIt() {
        // Matches the export semantic that the first chapter starts at 0:00, so
        // the list never shows an unhighlighted dead zone at the head.
        let entries = ChapterNavigationList.entries(
            markers: [
                TimelineMarker(id: "a", frame: 900, chapterTitle: "One"),
                TimelineMarker(id: "b", frame: 1_800, chapterTitle: "Two")
            ],
            fps: fps
        )
        #expect(ChapterNavigationList.currentIndex(entries: entries, frame: 0) == 0)
        #expect(ChapterNavigationList.currentIndex(entries: entries, frame: 899) == 0)
        #expect(ChapterNavigationList.currentEntryID(entries: entries, frame: 0) == "a")
    }

    @Test func listSourceIsTheChapterMarkerSubset() {
        // Plain memo markers stay private to the editor, exactly as in the
        // export path.
        let markers = [
            TimelineMarker(id: "a", frame: 0, label: "Private note"),
            TimelineMarker(id: "b", frame: 900, label: "note b", chapterTitle: "Intro"),
            TimelineMarker(id: "c", frame: 3_690, chapterTitle: "Topic")
        ]
        let entries = ChapterNavigationList.entries(
            markers: YouTubeChapterExport.chapterMarkers(markers),
            fps: fps
        )
        #expect(entries.map(\.id) == ["b", "c"])
        #expect(entries.map(\.title) == ["Intro", "Topic"])
        #expect(entries.map(\.timestamp) == ["0:30", "2:03"])
    }

    @Test func chapterListPanelIsASeparateSurfaceFromTheExportPopup() throws {
        // The subtitle editor panel is owner-frozen and the external YouTube
        // export must not regress, so the ordinary panel copy has its own
        // explicit path.
        let panel = try Self.sourceText("Taption/UI/Release/ChapterNavigationListPanelView.swift")
        #expect(panel.contains("panel.chapters"))
        #expect(panel.contains("list.chapters"))
        #expect(panel.contains("row.chapter.\\(entry.index)"))

        let export = try Self.sourceText("Taption/UI/Release/ContentViewModel+ChapterExport.swift")
        #expect(export.contains("func copyYouTubeChaptersToClipboard"))
        #expect(export.contains("YouTubeChapterExport.chapterText"))
        #expect(export.contains("func copyChapterNavigationListToClipboard"))
        #expect(export.contains("ChapterNavigationList.copyText"))
    }

    @Test func chapterRowsKeepTheListMountedAcrossEditAndDeleteFlows() throws {
        let panel = try Self.sourceText("Taption/UI/Release/ChapterNavigationListPanelView.swift")
        #expect(panel.contains("let onEditChapter: (ChapterNavigationEntry) -> Void"))
        #expect(panel.contains("let onDeleteChapter: (ChapterNavigationEntry) -> Void"))
        #expect(panel.contains("button.chapter.edit.\\(entry.index)"))
        #expect(panel.contains("button.chapter.delete.\\(entry.index)"))
        #expect(panel.contains("deleteConfirmationEntry = entry"))
        #expect(panel.contains("button.chapter.delete_confirm"))
        #expect(panel.contains("onDeleteChapter(entry)"))

        let content = try Self.sourceText("Taption/ContentView.swift")
        #expect(content.contains("onEditChapterNavigationEntry: { entry in"))
        #expect(content.contains("pendingChapterMarkerMemo = marker"))
        #expect(content.contains("onDeleteChapterNavigationEntry: { entry in"))
        #expect(content.contains("model.removeMarker(id: entry.id)"))
        #expect(content.contains("private var chapterMarkerMemoPopupOverlay: some View"))
        #expect(content.contains("TimelineMarkerMemoPopupView("))
        #expect(content.contains(".overlay { chapterMarkerMemoPopupOverlay }"))

        // Editing is a child level. No cancel path in the child overlay may
        // directly dismiss the chapter list behind it.
        let popupStart = try #require(
            content.range(of: "private var chapterMarkerMemoPopupOverlay: some View {")
        )
        let popupEnd = try #require(
            content.range(
                of: "private var lumaPromptTitle: String {",
                range: popupStart.upperBound..<content.endIndex
            )
        )
        let popup = content[popupStart.upperBound..<popupEnd.lowerBound]
        #expect(popup.contains("onCancel: {"))
        #expect(popup.contains("pendingChapterMarkerMemo = nil"))
        #expect(!popup.contains("isChapterNavigationListPresented"))
    }

    @Test func chapterRowSeekReusesTheExistingMarkerJumpPath() throws {
        let source = try Self.sourceText("Taption/UI/Release/ContentViewModel+ChapterExport.swift")
        #expect(source.contains("func jumpToChapter(_ entry: ChapterNavigationEntry)"))
        // No bespoke seek: the row hands off to the shared marker jump.
        #expect(source.contains("jumpToMarker(id: entry.id)"))
        #expect(!source.contains("seek(toFrame:"))
    }

    // MARK: - Owner 2026-08-05: the gray memo line under each chapter row

    @Test func chapterRowsCarryTheMarkerMemoAsTheirSecondLine() {
        // The panel's real feed: chapter-titled markers. Title and memo are
        // separate persisted fields, so the whole memo is new information.
        let markers = [
            TimelineMarker(id: "a", frame: 0, label: "check the mic level", chapterTitle: "Intro"),
            TimelineMarker(id: "b", frame: 900, chapterTitle: "Body"),
            TimelineMarker(id: "c", frame: 1_800, label: "line one\nline two", chapterTitle: "Outro")
        ]
        let entries = ChapterNavigationList.entries(
            markers: YouTubeChapterExport.chapterMarkers(markers),
            fps: fps
        )
        #expect(entries.map(\.title) == ["Intro", "Body", "Outro"])
        // Row 2 has no memo at all -> empty string -> the view builds no
        // secondary line, so a memo-less row keeps its exact height.
        #expect(entries.map(\.memo) == ["check the mic level", "", "line one\nline two"])
    }

    @Test func whitespaceOnlyMemoAddsNoSecondLine() {
        let entries = ChapterNavigationList.entries(
            markers: [TimelineMarker(id: "a", frame: 0, label: "  \n \n ", chapterTitle: "Intro")],
            fps: fps
        )
        #expect(entries[0].memo == "")
    }

    @Test func aTitleDerivedFromTheMemoIsNeverPrintedTwice() {
        // No chapter title: the title line already IS this memo, so the row
        // must not repeat it underneath.
        let marker = TimelineMarker(id: "a", frame: 0, label: "Memo line one\nline two")
        let entries = ChapterNavigationList.entries(markers: [marker], fps: fps)
        #expect(entries[0].title == "Memo line one line two")
        #expect(entries[0].memo == "")
        #expect(ChapterNavigationList.memoLine(marker: marker, title: entries[0].title) == "")
    }

    @Test func aTitleDerivedFromTheMemoShowsOnlyWhatTheLengthCapDropped() {
        // The one case where a title-from-memo row still has something to add:
        // the title cap truncated the memo, so the remainder is new text.
        let head = String(repeating: "a", count: TaptionChapterTextCodec.maximumTitleLength)
        let tail = " and the part the title had to drop"
        let marker = TimelineMarker(id: "a", frame: 0, label: head + tail)
        let entries = ChapterNavigationList.entries(markers: [marker], fps: fps)
        #expect(entries[0].title == head)
        #expect(entries[0].memo == tail.trimmingCharacters(in: .whitespaces))
        // The numbered fallback title consumed nothing, so an empty memo stays
        // empty rather than borrowing the fallback's characters.
        #expect(
            ChapterNavigationList.memoLine(
                marker: TimelineMarker(id: "b", frame: 0),
                title: "Chapter 1"
            ) == ""
        )
    }

    @Test func memoLineNeverLeaksTheChapterTitleItself() {
        // Guards the field choice: the second line reads TimelineMarker.label,
        // never chapterTitle. A chapter-only marker adds no line.
        let chapterOnly = TimelineMarker(id: "a", frame: 0, chapterTitle: "Sponsor break")
        #expect(ChapterNavigationList.memoLine(marker: chapterOnly, title: "Sponsor break") == "")

        let both = TimelineMarker(id: "b", frame: 0, label: "re-record", chapterTitle: "Sponsor break")
        #expect(ChapterNavigationList.memoLine(marker: both, title: "Sponsor break") == "re-record")
    }

    @Test func copyTextStaysTimestampAndTitleOnly() {
        // The memo is a display-only second line; the clipboard block (and the
        // YouTube export behind it) must not gain a memo column.
        let entries = ChapterNavigationList.entries(
            markers: [
                TimelineMarker(id: "a", frame: 900, label: "private note", chapterTitle: "Intro"),
                TimelineMarker(id: "b", frame: 3_690, chapterTitle: "Topic")
            ],
            fps: fps
        )
        #expect(ChapterNavigationList.copyText(entries: entries) == "0:30 Intro\n2:03 Topic")
    }

    @Test func exportTitleFlatteningIsUnchangedByTheMemoLine() {
        // memoLine reuses the export's flattening helper; the export's own
        // output must be byte-identical to before the split.
        #expect(TaptionChapterTextCodec.singleLineText("one\n\n two \r three") == "one two three")
        #expect(TaptionChapterTextCodec.singleLineText("   ") == "")
        #expect(
            TaptionChapterTextCodec.chapterTitle("one\n\n two \r three", index: 0)
                == "one two three"
        )
        #expect(TaptionChapterTextCodec.chapterTitle("   ", index: 4) == "Chapter 5")
    }

    @Test func chapterRowRendersTheMemoAsAGraySecondaryLine() throws {
        let panel = try Self.sourceText("Taption/UI/Release/ChapterNavigationListPanelView.swift")
        let row = try Self.sourceSlice(
            in: panel,
            from: "private func row(for entry: ChapterNavigationEntry)",
            to: "HStack(spacing: 4) {"
        )
        // Under the title, gray via the palette's secondary text role, smaller
        // than the title, two lines then tail truncation.
        let title = try #require(row.range(of: "Text(entry.title)"))
        let memo = try #require(row.range(of: "Text(entry.memo)"))
        #expect(title.lowerBound < memo.lowerBound)
        #expect(row.contains("if !entry.memo.isEmpty {"))
        #expect(row.contains("editorInterfaceSettings.palette.secondaryText"))
        #expect(row.contains("size: TaptionTypographyMetrics.metadataFontSize"))
        #expect(
            TaptionTypographyMetrics.metadataFontSize < TaptionTypographyMetrics.bodyFontSize,
            "the memo line must stay smaller than the chapter title"
        )
        #expect(row.contains(".truncationMode(.tail)"))
        #expect(row.contains("label.chapter.memo.\\(entry.index)"))
        // Theme-aware role only: no hardcoded gray survives white/dark/split.
        #expect(!row.contains("Color.gray"))
        #expect(!row.contains("Color(white:"))
        #expect(!row.contains("Color(red:"))
        #expect(!row.contains("#colorLiteral"))
        // VoiceOver hears the memo too, but only when there is one.
        #expect(row.contains(".accessibilityLabel("))
        #expect(row.contains("\"\\(entry.timestamp) \\(entry.title), \\(entry.memo)\""))
    }

    private static func sourceSlice(
        in source: String,
        from startNeedle: String,
        to endNeedle: String
    ) throws -> Substring {
        let start = try #require(source.range(of: startNeedle), Comment(rawValue: startNeedle))
        let end = try #require(
            source.range(of: endNeedle, range: start.upperBound..<source.endIndex),
            Comment(rawValue: endNeedle)
        )
        return source[start.upperBound..<end.lowerBound]
    }

    private static func sourceText(_ path: String) throws -> String {
        let url = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()  // Core
            .deletingLastPathComponent()  // TaptionTests
            .deletingLastPathComponent()  // ios
            .appendingPathComponent(path)
        return try String(contentsOf: url, encoding: .utf8)
    }
}
