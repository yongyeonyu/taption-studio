import Foundation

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
}

/// Builds the chapter *navigation* list from the same markers that feed
/// `YouTubeChapterExport`, reusing its title/timestamp formatting.
///
/// One deliberate difference from the export: the export pins the first line to
/// `0:00` because YouTube requires it, whereas every navigation row shows the
/// marker's real timeline position — a row's label must match where tapping it
/// actually lands. The export path is untouched by this type.
nonisolated enum ChapterNavigationList {
    /// Rows in chronological order. `markers` is expected to be the
    /// `YouTubeChapterExport.chapterMarkers(_:)` subset — same contract as
    /// `YouTubeChapterExport.chapterLines(markers:fps:titlePrefix:)`.
    static func entries(
        markers: [TimelineMarker],
        fps: Double,
        titlePrefix: String = YouTubeChapterExport.defaultTitlePrefix
    ) -> [ChapterNavigationEntry] {
        guard !markers.isEmpty else { return [] }
        let normalizedFPS = FrameClockSync.normalizeFPS(fps)
        let sorted = markers.sorted { $0.frame < $1.frame }
        return sorted.enumerated().map { index, marker in
            let seconds = FrameClockSync.time(for: marker.frame, fps: normalizedFPS)
            return ChapterNavigationEntry(
                id: marker.id,
                index: index,
                frame: marker.frame,
                timestamp: YouTubeChapterExport.timestamp(forSeconds: seconds),
                title: YouTubeChapterExport.chapterTitle(
                    marker.hasChapterTitle ? marker.chapterTitle : marker.label,
                    index: index,
                    titlePrefix: titlePrefix
                )
            )
        }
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
