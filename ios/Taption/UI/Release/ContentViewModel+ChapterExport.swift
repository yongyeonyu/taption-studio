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

    /// Whether the bottom-menu chapter entry is shown.
    ///
    /// Owner 07-29: unconditional. This used to be `canExportYouTubeChapters`,
    /// which made the menu invisible until a chapter already existed — and the
    /// menu was the only place the feature was explained. "Show the entry
    /// point" and "there is something to export" are separate questions; see
    /// `ChapterMenuVisibilityContract`.
    var showsChapterMenu: Bool {
        ChapterMenuVisibilityContract.showsChapterMenu
    }

    /// Whether there is at least one chapter-kind marker to export. Gates the
    /// export payload only — never the menu.
    var canExportYouTubeChapters: Bool {
        ChapterMenuVisibilityContract.hasExportableChapters(timelineMarkers.markers)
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

    /// Opens the chapter list panel.
    ///
    /// Owner 07-29: this no longer refuses to open on an empty project. The
    /// empty panel is the guidance surface — it says what a chapter is and
    /// offers the "add one here" action — so refusing to open was exactly the
    /// dead end that made the feature undiscoverable.
    @discardableResult
    func presentChapterNavigationList() -> Bool {
        let chapterCount = YouTubeChapterExport.chapterMarkers(timelineMarkers.markers).count
        isChapterNavigationListPresented = true
        logAutomation(
            "chapter_list_opened",
            fields: [
                "chapter_count": .int(chapterCount),
                "is_empty_state": .bool(chapterCount == 0)
            ]
        )
        return true
    }

    /// Empty-state escape hatch: drops a marker at the playhead and gives it a
    /// numbered chapter title, so the chapter list stops being a dead end. The
    /// title is renameable from the marker memo popup, which the empty-state
    /// copy points at.
    @discardableResult
    func createChapterMarkerAtPlayhead(titlePrefix: String) -> TimelineMarker? {
        let frame = videoState.currentFrame
        let title = ChapterMenuVisibilityContract.nextDefaultChapterTitle(
            prefix: titlePrefix,
            existing: timelineMarkers.markers
        )
        guard let marker = createMarker(atFrame: frame, source: "chapter_list_empty_state") else {
            return nil
        }
        // `createMarker` hands back the marker already sitting on this frame.
        // If that one is already a chapter, leave its title alone — a repeat
        // tap must not silently rename the user's chapter.
        guard !marker.hasChapterTitle else { return marker }
        updateMarkerMemo(id: marker.id, memo: marker.label, chapterTitle: title)
        logAutomation(
            "chapter_marker_created_from_empty_state",
            fields: [
                "marker_id": .string(marker.id),
                "frame": .int(marker.frame),
                "chapter_title": .string(title)
            ]
        )
        return timelineMarkers.marker(withID: marker.id)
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
    /// Returns false when there are no chapter-kind markers — but never dead
    /// ends: with nothing to copy it opens the chapter list's empty state,
    /// which explains how to make a chapter instead of silently doing nothing.
    @discardableResult
    func exportYouTubeChapters() -> Bool {
        guard let text = youTubeChaptersExportText() else {
            logAutomation("youtube_chapters_export_skipped", fields: ["reason": .string("no_chapter_markers")])
            presentChapterNavigationList()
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
