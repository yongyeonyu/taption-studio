import Foundation
import UIKit
import Testing
@testable import Taption

/// Behaviour half of the chapter-menu recovery (the source/placement half lives
/// in `ChapterMenuDiscoverabilityTests`). The menu is always mounted, so every
/// action behind it has to behave on an empty project instead of no-op'ing.
@Suite(.serialized)
@MainActor
struct ContentViewModelChapterMenuTests {
    init() {
        if let bundleID = Bundle.main.bundleIdentifier {
            UserDefaults.standard.removePersistentDomain(forName: bundleID)
        }
    }

    @Test func menuVisibilityNeverConsultsMarkers() {
        let model = ContentViewModel(previewMode: false)
        #expect(model.showsChapterMenu == true)
        #expect(model.canExportYouTubeChapters == false)

        model.timelineMarkers = TimelineMarkerStore(
            markers: [TimelineMarker(id: "a", frame: 30, chapterTitle: "Intro")]
        )
        #expect(model.showsChapterMenu == true)
        #expect(model.canExportYouTubeChapters == true)
    }

    @Test func chapterListOpensOnAnEmptyProject() {
        // The old guard returned false and logged `chapter_list_open_skipped`,
        // which is what made the feature unreachable.
        let model = ContentViewModel(previewMode: false)
        #expect(model.canExportYouTubeChapters == false)
        #expect(model.presentChapterNavigationList() == true)
        #expect(model.isChapterNavigationListPresented == true)
        #expect(model.chapterNavigationEntries().isEmpty)
    }

    @Test func copyingWithNoChaptersDoesNothingAndSaysNothing() {
        // The button is disabled in this state; if it is ever reached anyway it
        // must not claim a copy happened.
        let model = ContentViewModel(previewMode: false)
        let before = model.statusMessage
        #expect(model.copyYouTubeChaptersToClipboard() == false)
        #expect(model.statusMessage == before)
    }

    @Test func emptyStateActionCreatesAnExportableChapter() throws {
        let model = ContentViewModel(previewMode: false)
        let marker = try #require(model.createChapterMarkerAtPlayhead(titlePrefix: "챕터"))
        #expect(marker.chapterTitle == "챕터 1")
        #expect(marker.hasChapterTitle == true)

        // The panel it was created from now has a row: the empty state resolves
        // itself rather than sending the user somewhere else.
        #expect(model.canExportYouTubeChapters == true)
        #expect(model.chapterNavigationEntries().count == 1)
        #expect(model.chapterNavigationEntries().first?.title == "챕터 1")

        // A repeat tap on the same playhead neither duplicates the marker nor
        // renames the chapter that is already there.
        let again = try #require(model.createChapterMarkerAtPlayhead(titlePrefix: "챕터"))
        #expect(again.id == marker.id)
        #expect(again.chapterTitle == "챕터 1")
        #expect(model.timelineMarkers.markers.filter(\.hasChapterTitle).count == 1)
    }

    @Test func populatedChapterBehaviourIsUnchanged() throws {
        // Regression guard: making the menu unconditional must not alter the
        // list or the YouTube copy-out when chapters do exist.
        let model = ContentViewModel(previewMode: false)
        model.timelineMarkers = TimelineMarkerStore(
            markers: [
                TimelineMarker(id: "a", frame: 900, chapterTitle: "Intro"),
                TimelineMarker(id: "b", frame: 3_690, chapterTitle: "Topic")
            ]
        )

        #expect(model.presentChapterNavigationList() == true)
        #expect(model.isChapterNavigationListPresented == true)
        #expect(model.chapterNavigationEntries().map(\.title) == ["Intro", "Topic"])

        // The single copy-out: clipboard gets the YouTubeChapterExport block.
        #expect(model.copyYouTubeChaptersToClipboard() == true)
        let copied = try #require(UIPasteboard.general.string)
        // YouTube requires the first chapter at 0:00 — unchanged.
        #expect(copied.hasPrefix("0:00 Intro"))
        #expect(copied.contains("Topic"))
        // And the clipboard write is announced in the bottom status log.
        #expect(model.statusMessage == AppUIStrings.chapterCopiedForYouTubeMessage)
    }

    @Test func chapterListIncludesPlainAndMemoMarkersWhileCopyKeepsChaptersOnly() throws {
        let model = ContentViewModel(previewMode: false)
        model.timelineMarkers = TimelineMarkerStore(
            markers: [
                TimelineMarker(id: "plain", frame: 300),
                TimelineMarker(id: "memo", frame: 600, label: "Check audio"),
                TimelineMarker(id: "chapter", frame: 900, label: "Intro note", chapterTitle: "Intro")
            ]
        )

        let entries = model.chapterNavigationEntries()
        #expect(entries.count == 3)
        #expect(entries.map(\.id) == ["plain", "memo", "chapter"])
        #expect(entries.map(\.contentKind) == [.unannotated, .memo, .chapterAndMemo])
        #expect(entries.map(\.isChapter) == [false, false, true])

        #expect(model.copyChapterNavigationListToClipboard() == true)
        #expect(try #require(UIPasteboard.general.string) == "0:30 Intro")

        #expect(model.copyYouTubeChaptersToClipboard() == true)
        #expect(try #require(UIPasteboard.general.string) == "0:00 Intro")
    }

    @Test func plainOnlyMarkersAreVisibleInListButClipboardCopyRefusesAndDoesNotLeak() {
        let model = ContentViewModel(previewMode: false)
        model.timelineMarkers = TimelineMarkerStore(
            markers: [
                TimelineMarker(id: "m1", frame: 50_372),
                TimelineMarker(id: "m2", frame: 80_894)
            ]
        )

        #expect(model.presentChapterNavigationList() == true)
        #expect(model.isChapterNavigationListPresented == true)

        let entries = model.chapterNavigationEntries()
        #expect(entries.map(\.id) == ["m1", "m2"])
        #expect(entries.allSatisfy { !$0.isChapter })
        #expect(model.canExportYouTubeChapters == false)

        let statusBefore = model.statusMessage
        #expect(model.copyChapterNavigationListToClipboard() == false)
        #expect(model.copyYouTubeChaptersToClipboard() == false)
        #expect(model.statusMessage == statusBefore)
    }
}
