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
        timelineMarkers.markers.contains { $0.kind == .youtubeChapter }
    }

    /// Copies the chapter block to the clipboard and presents the share sheet.
    /// No-op (returns false) when there are no chapter-kind markers.
    @discardableResult
    func exportYouTubeChapters() -> Bool {
        guard let text = youTubeChaptersExportText() else {
            logAutomation("youtube_chapters_export_skipped", fields: ["reason": .string("no_chapter_markers")])
            return false
        }
        UIPasteboard.general.string = text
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
