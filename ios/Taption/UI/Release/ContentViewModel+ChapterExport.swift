import Foundation
import UIKit

extension ContentViewModel {
    /// The YouTube-description chapter block built from the current timeline
    /// markers (memo = chapter title, first marker pinned to 0:00), or `nil`
    /// when there are no markers to export.
    func youTubeChaptersExportText() -> String? {
        YouTubeChapterExport.chapterText(
            markers: timelineMarkers.markers,
            fps: nleTimelinePrimaryFPS
        )
    }

    /// Whether there is at least one marker to export as a chapter.
    var canExportYouTubeChapters: Bool {
        !timelineMarkers.isEmpty
    }

    /// Copies the chapter block to the clipboard and presents the share sheet.
    /// No-op (returns false) when there are no markers.
    @discardableResult
    func exportYouTubeChapters() -> Bool {
        guard let text = youTubeChaptersExportText() else {
            logAutomation("youtube_chapters_export_skipped", fields: ["reason": .string("no_markers")])
            return false
        }
        UIPasteboard.general.string = text
        pendingChapterExportShare = ChapterExportShareItem(text: text)
        logAutomation(
            "youtube_chapters_exported",
            fields: ["marker_count": .int(timelineMarkers.count)]
        )
        return true
    }
}
