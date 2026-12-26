import Foundation
import FinalierProjectFormatKit

/// One navigable row in the chapter list panel.
///
/// `id` is the backing `TimelineMarker.id`, so a row hands straight back to the
/// existing `jumpToMarker(id:)` seek path — the list never builds a seek of its
/// own.
nonisolated struct ChapterNavigationEntry: Equatable, Sendable, Identifiable {
    /// The backing marker id (the seek key).
    let id: String
    /// Zero-based position in the chapter order; drives both the
    /// `"Chapter N"` fallback title and the `row.chapter.N` accessibility id.
    let index: Int
    /// The marker's real timeline frame — the seek target.
    let frame: Int
    /// `m:ss` / `h:mm:ss` rendering of `frame`.
    let timestamp: String
    /// Resolved title (marker chapter title, else memo, else `"Chapter N"`).
    let title: String
    /// The marker memo rendered as the row's gray secondary line, or `""` when
    /// the row has nothing to add under its title.  See
    /// `ChapterNavigationList.memoLine(marker:title:)` for the exact rule.
    let memo: String
    /// Semantic marker state used for row badge/color and copy-out filtering.
    let contentKind: TimelineMarkerContentKind

    nonisolated init(
        id: String,
        index: Int,
        frame: Int,
        timestamp: String,
        title: String,
        memo: String,
        contentKind: TimelineMarkerContentKind = .chapter
    ) {
        self.id = id
        self.index = index
        self.frame = frame
        self.timestamp = timestamp
        self.title = title
        self.memo = memo
        self.contentKind = contentKind
    }

    nonisolated var isChapter: Bool {
        contentKind == .chapter || contentKind == .chapterAndMemo
    }
}

/// Builds the marker/chapter *navigation* list reusing `YouTubeChapterExport`
/// title/timestamp formatting. The navigation panel displays every timeline
/// marker (unannotated, memo-only, and chapter), while clipboard and YouTube
/// export keep only chapter-titled markers (`YouTubeChapterExport.chapterMarkers`).
///
/// One deliberate difference from the export: the export pins the first line to
/// `0:00` because YouTube requires it, whereas every navigation row shows the
/// marker's real timeline position — a row's label must match where tapping it
/// actually lands. The export path is untouched by this type.
nonisolated enum ChapterNavigationList {
    /// Rows in chronological order.
    static func entries(
        markers: [TimelineMarker],
        fps: Double,
        titlePrefix: String = TaptionChapterTextCodec.defaultTitlePrefix
    ) -> [ChapterNavigationEntry] {
        guard !markers.isEmpty else { return [] }
        let normalizedFPS = FrameClockSync.normalizeFPS(fps)
        let sorted = markers.sorted { $0.frame < $1.frame }
        return sorted.enumerated().map { index, marker in
            let seconds = FrameClockSync.time(for: marker.frame, fps: normalizedFPS)
            let title = TaptionChapterTextCodec.chapterTitle(
                marker.hasChapterTitle ? marker.chapterTitle : marker.label,
                index: index,
                titlePrefix: titlePrefix
            )
            return ChapterNavigationEntry(
                id: marker.id,
                index: index,
                frame: marker.frame,
                timestamp: TaptionChapterTextCodec.timestamp(forSeconds: seconds),
                title: title,
                memo: memoLine(marker: marker, title: title),
                contentKind: marker.contentKind
            )
        }
    }

    /// The row's gray secondary line: the marker's MEMO, never its title.
    ///
    /// Owner 2026-08-05 ("챕터 목록에 하단에 메모내용도 표시. 회색으로").  A marker
    /// persists two independent fields — `TimelineMarker.label` is the private
    /// memo and `TimelineMarker.chapterTitle` is the YouTube chapter title — so
    /// "memo content" is always `label`.  Two readings exist and this is the
    /// split:
    ///
    /// - The marker HAS a chapter title.  Every row the panel actually shows is
    ///   in this state (`YouTubeChapterExport.chapterMarkers` is its only
    ///   source), the title line came from `chapterTitle`, and the whole memo is
    ///   new information: return the trimmed memo verbatim.
    /// - The marker has NO chapter title, so the title line was derived from
    ///   this very memo.  Reprinting it would render the same sentence twice, so
    ///   only the part the title could not show is returned — the tail past
    ///   `TaptionChapterTextCodec.maximumTitleLength` — and `""` when the title
    ///   already shows all of it.  Adding information, never duplicating it.
    static func memoLine(marker: TimelineMarker, title: String) -> String {
        let memo = marker.label.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !memo.isEmpty else { return "" }
        guard !marker.hasChapterTitle else { return memo }

        // Title-from-memo: the title is the flattened memo capped at
        // `maximumTitleLength`, so the remainder is what the cap dropped.
        let flattened = TaptionChapterTextCodec.singleLineText(marker.label)
        guard flattened.hasPrefix(title) else { return memo }
        return String(flattened.dropFirst(title.count))
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Copy text for the in-app chapter panel.  This is intentionally distinct
    /// from `YouTubeChapterExport.chapterLines`: the panel represents real
    /// project locations, so its first row must retain the marker timestamp
    /// rather than being rewritten to YouTube's required `0:00` origin.
    static func copyText(entries: [ChapterNavigationEntry]) -> String? {
        guard !entries.isEmpty else { return nil }
        return entries
            .map { "\($0.timestamp) \($0.title)" }
            .joined(separator: "\n")
    }

    /// Index of the chapter the playhead currently sits in, or `nil` when there
    /// are no chapters.
    ///
    /// The first chapter owns everything before it (matching the export's
    /// "first chapter starts at 0:00" semantic), so there is no unhighlighted
    /// dead zone at the head of the timeline.
    static func currentIndex(entries: [ChapterNavigationEntry], frame: Int) -> Int? {
        guard !entries.isEmpty else { return nil }
        var current = 0
        for entry in entries where entry.frame <= frame {
            current = entry.index
        }
        return current
    }

    /// Convenience id form of `currentIndex(entries:frame:)`.
    static func currentEntryID(entries: [ChapterNavigationEntry], frame: Int) -> String? {
        guard let index = currentIndex(entries: entries, frame: frame),
              entries.indices.contains(index) else { return nil }
        return entries[index].id
    }
}
