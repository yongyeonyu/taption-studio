import Foundation
import FinalierProjectFormatKit
import UIKit

extension ContentViewModel {
    /// The YouTube-description chapter block built from the current
    /// chapter-kind markers (memo = chapter title, first marker pinned to
    /// 0:00), or `nil` when no marker is marked as a YouTube chapter. Plain
    /// memo markers never leave the editor.
    func youTubeChaptersExportText(
        titlePrefix: String = TaptionChapterTextCodec.defaultTitlePrefix
    ) -> String? {
        YouTubeChapterExport.chapterText(
            markers: YouTubeChapterExport.chapterMarkers(timelineMarkers.markers),
            fps: nleTimelinePrimaryFPS,
            titlePrefix: titlePrefix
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

    /// Navigable marker/chapter rows for the bottom flag list panel.
    /// Includes all timeline markers (plain, memo-only, and chapter); clipboard
    /// and YouTube exports still filter strictly to chapter-titled markers.
    func chapterNavigationEntries(
        titlePrefix: String = TaptionChapterTextCodec.defaultTitlePrefix
    ) -> [ChapterNavigationEntry] {
        ChapterNavigationList.entries(
            markers: timelineMarkers.markers,
            fps: nleTimelinePrimaryFPS,
            titlePrefix: titlePrefix
        )
    }

    /// Opens the marker/chapter list panel.
    ///
    /// Owner 07-29: this no longer refuses to open on an empty project. The
    /// empty panel is the guidance surface — it says what a chapter is and
    /// offers the "add one here" action — so refusing to open was exactly the
    /// dead end that made the feature undiscoverable.
    @discardableResult
    func presentChapterNavigationList() -> Bool {
        let markerCount = timelineMarkers.markers.count
        let chapterCount = YouTubeChapterExport.chapterMarkers(timelineMarkers.markers).count
        isChapterNavigationListPresented = true
        logAutomation(
            "chapter_list_opened",
            fields: [
                "marker_count": .int(markerCount),
                "chapter_count": .int(chapterCount),
                "is_empty_state": .bool(markerCount == 0)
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
                "chapter_title": .string(DiagnosticsUserContentMask.text(title))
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

    /// Owner 07-30: the single YouTube copy-out. It used to be a bottom-menu
    /// row that opened a popup with its own Copy button — two affordances and
    /// two surfaces for one action, which the owner called out as duplicate.
    /// Now the chapter list's `복사` button is the only entry point, and it
    /// writes straight to the clipboard.
    ///
    /// The format still comes from `YouTubeChapterExport` — deliberately not
    /// re-implemented here, so there is only ever one definition of the
    /// `0:00 Title` block.
    @discardableResult
    func copyYouTubeChaptersToClipboard(
        titlePrefix: String = TaptionChapterTextCodec.defaultTitlePrefix
    ) -> Bool {
        guard let text = youTubeChaptersExportText(titlePrefix: titlePrefix) else {
            // Reachable only if the button is tapped while disabled; the empty
            // panel already shows the "add a chapter here" action, so this
            // stays quiet rather than nagging.
            logAutomation("youtube_chapters_copy_skipped", fields: ["reason": .string("no_chapter_markers")])
            return false
        }
        UIPasteboard.general.string = text
        let chapterCount = YouTubeChapterExport.chapterMarkers(timelineMarkers.markers).count
        // Bottom-centre status log: the app's existing "that worked" channel.
        // A clipboard write is otherwise invisible.
        statusMessage = AppUIStrings.chapterCopiedForYouTubeMessage
        logAutomation(
            "youtube_chapters_copied",
            fields: ["marker_count": .int(chapterCount)]
        )
        return true
    }

    /// The chapter navigation panel is a project-navigation surface, not an
    /// external YouTube export.  Keep its first marker at the exact project
    /// timestamp while the dedicated export path above retains its zero-origin
    /// contract.
    @discardableResult
    func copyChapterNavigationListToClipboard(
        titlePrefix: String = TaptionChapterTextCodec.defaultTitlePrefix
    ) -> Bool {
        let chapterEntries = ChapterNavigationList.entries(
            markers: YouTubeChapterExport.chapterMarkers(timelineMarkers.markers),
            fps: nleTimelinePrimaryFPS,
            titlePrefix: titlePrefix
        )
        guard let text = ChapterNavigationList.copyText(entries: chapterEntries) else {
            logAutomation(
                "chapter_navigation_list_copy_skipped",
                fields: ["reason": .string("no_chapter_markers")]
            )
            return false
        }
        UIPasteboard.general.string = text
        statusMessage = AppUIStrings.chapterNavigationListCopiedMessage
        logAutomation(
            "chapter_navigation_list_copied",
            fields: [
                "marker_count": .int(chapterEntries.count),
                "first_frame": .int(chapterEntries.first?.frame ?? -1),
                "first_timestamp": .string(chapterEntries.first?.timestamp ?? "")
            ]
        )
        return true
    }
}
