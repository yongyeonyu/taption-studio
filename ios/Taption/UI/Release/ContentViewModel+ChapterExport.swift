import Foundation
import UIKit

extension ContentViewModel {
    /// The YouTube-description chapter block built from the current
    /// chapter-kind markers (memo = chapter title, first marker pinned to
    /// 0:00), or `nil` when no marker is marked as a YouTube chapter. Plain
    /// memo markers never leave the editor.
    func youTubeChaptersExportText() -> String? {
        YouTubeChapterExport.chapterText(
            markers: YouTubeChapterExport.chapterMarkers(timelineMarkers.markers),
            fps: nleTimelinePrimaryFPS
        )
    }

    /// Whether there is at least one chapter-kind marker to export.
    var canExportYouTubeChapters: Bool {
        timelineMarkers.markers.contains { $0.hasChapterTitle }
    }

    // MARK: - Owner P2 #2: chapter navigation list

    /// Navigable chapter rows for the chapter list panel. Same marker source as
    /// the export; only the formatting differs (real timeline positions instead
    /// of the export's pinned `0:00` first line).
    func chapterNavigationEntries() -> [ChapterNavigationEntry] {
        ChapterNavigationList.entries(
            markers: YouTubeChapterExport.chapterMarkers(timelineMarkers.markers),
            fps: nleTimelinePrimaryFPS
        )
    }

    /// Opens the chapter list panel. No-op when there is nothing to list.
    @discardableResult
    func presentChapterNavigationList() -> Bool {
        guard canExportYouTubeChapters else {
            logAutomation(
                "chapter_list_open_skipped",
                fields: ["reason": .string("no_chapter_markers")]
            )
            return false
        }
        isChapterNavigationListPresented = true
        logAutomation(
            "chapter_list_opened",
            fields: [
                "chapter_count": .int(YouTubeChapterExport.chapterMarkers(timelineMarkers.markers).count)
            ]
        )
        return true
    }

    /// Seeks to a chapter row. Routes through the existing marker jump so the
    /// frame-exact seek contract is shared with every other marker navigation.
    func jumpToChapter(_ entry: ChapterNavigationEntry) {
        logAutomation(
            "chapter_list_row_selected",
            fields: [
                "marker_id": .string(entry.id),
                "chapter_index": .int(entry.index),
                "target_frame": .int(entry.frame)
            ]
        )
        jumpToMarker(id: entry.id)
    }

    /// Copies the chapter block to the clipboard and presents the share sheet.
    /// No-op (returns false) when there are no chapter-kind markers.
    @discardableResult
    func exportYouTubeChapters() -> Bool {
        guard let text = youTubeChaptersExportText() else {
            logAutomation("youtube_chapters_export_skipped", fields: ["reason": .string("no_chapter_markers")])
            return false
        }
        pendingChapterExportShare = ChapterExportShareItem(text: text)
        logAutomation(
            "youtube_chapters_exported",
            fields: [
                "marker_count": .int(YouTubeChapterExport.chapterMarkers(timelineMarkers.markers).count)
            ]
        )
        return true
    }
}
