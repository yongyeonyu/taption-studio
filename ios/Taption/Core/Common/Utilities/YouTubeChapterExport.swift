import Foundation
import FinalierProjectFormatKit

/// Builds a YouTube-description "chapters" block from the project's timeline
/// markers. Each marker becomes a `m:ss Title` line (the marker's memo/`label`
/// is the title). YouTube requires the first chapter to start at `0:00`, so the
/// earliest marker is anchored there regardless of its real frame. Pure and
/// `nonisolated` so the formatting is unit-testable without a view model.
///
/// Owner (07-17): memos are split into plain notes and YouTube-chapter titles —
/// only `.youtubeChapter` markers feed this export (`chapterMarkers`); plain
/// memos stay private to the editor.
nonisolated enum YouTubeChapterExport {
    /// The subset of markers that participate in the chapter export —
    /// owner 07-18 round 2: any marker whose chapter field is filled.
    static func chapterMarkers(_ markers: [TimelineMarker]) -> [TimelineMarker] {
        markers.filter { $0.hasChapterTitle }
    }

    /// The chapter block, one `timestamp title` line per marker in chronological
    /// order, or `nil` when there are no markers. Timestamps are `m:ss` (or
    /// `h:mm:ss` past an hour); the first line is always `0:00`.
    static func chapterText(
        markers: [TimelineMarker],
        fps: Double,
        titlePrefix: String = TaptionChapterTextCodec.defaultTitlePrefix
    ) -> String? {
        let lines = chapterLines(markers: markers, fps: fps, titlePrefix: titlePrefix)
        guard !lines.isEmpty else { return nil }
        return lines.joined(separator: "\n")
    }

    /// The individual `timestamp title` lines (exposed for testing).
    static func chapterLines(
        markers: [TimelineMarker],
        fps: Double,
        titlePrefix: String = TaptionChapterTextCodec.defaultTitlePrefix
    ) -> [String] {
        guard !markers.isEmpty else { return [] }
        let normalizedFPS = FrameClockSync.normalizeFPS(fps)
        let sorted = markers.sorted { $0.frame < $1.frame }
        return sorted.enumerated().map { index, marker in
            // First chapter is pinned to 0:00 (YouTube requirement); the rest use
            // the marker's real timeline position.
            let seconds = index == 0
                ? 0
                : FrameClockSync.time(for: marker.frame, fps: normalizedFPS)
            let title = TaptionChapterTextCodec.chapterTitle(
                marker.hasChapterTitle ? marker.chapterTitle : marker.label,
                index: index,
                titlePrefix: titlePrefix
            )
            return "\(TaptionChapterTextCodec.timestamp(forSeconds: seconds)) \(title)"
        }
    }
}
