import Foundation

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
    nonisolated static let defaultTitlePrefix = "Chapter"
    nonisolated static let maximumTitleLength = 100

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
        titlePrefix: String = defaultTitlePrefix
    ) -> String? {
        let lines = chapterLines(markers: markers, fps: fps, titlePrefix: titlePrefix)
        guard !lines.isEmpty else { return nil }
        return lines.joined(separator: "\n")
    }

    /// The individual `timestamp title` lines (exposed for testing).
    static func chapterLines(
        markers: [TimelineMarker],
        fps: Double,
        titlePrefix: String = defaultTitlePrefix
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
            let title = chapterTitle(
                marker.hasChapterTitle ? marker.chapterTitle : marker.label,
                index: index,
                titlePrefix: titlePrefix
            )
            return "\(timestamp(forSeconds: seconds)) \(title)"
        }
    }

    /// `h:mm:ss` past an hour, otherwise `m:ss`. Minutes/hours are not
    /// zero-padded; seconds always are — matching YouTube's accepted forms.
    static func timestamp(forSeconds seconds: TimeInterval) -> String {
        let totalSeconds = max(0, Int(seconds.isFinite ? seconds : 0))
        let hours = totalSeconds / 3_600
        let minutes = (totalSeconds % 3_600) / 60
        let secondsWithinMinute = totalSeconds % 60
        if hours > 0 {
            return String(format: "%d:%02d:%02d", hours, minutes, secondsWithinMinute)
        }
        return String(format: "%d:%02d", minutes, secondsWithinMinute)
    }

    /// The single-line, *uncapped* form of a marker field: newlines collapse to
    /// spaces and blank lines disappear. `chapterTitle(_:index:)` is this value
    /// capped at `maximumTitleLength`; `ChapterNavigationList` needs the uncapped
    /// form so it can show exactly the remainder the cap dropped.
    static func singleLineText(_ label: String) -> String {
        label
            .split(whereSeparator: { $0 == "\n" || $0 == "\r" })
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
            .joined(separator: " ")
    }

    /// Single-line, length-capped chapter title. Falls back to
    /// `"<prefix> <n>"` when the marker has no memo so every line has a title.
    static func chapterTitle(_ label: String, index: Int, titlePrefix: String = defaultTitlePrefix) -> String {
        let singleLine = singleLineText(label)
        guard !singleLine.isEmpty else {
            let prefix = titlePrefix.trimmingCharacters(in: .whitespacesAndNewlines)
            let resolvedPrefix = prefix.isEmpty ? defaultTitlePrefix : prefix
            return "\(resolvedPrefix) \(index + 1)"
        }
        return String(singleLine.prefix(maximumTitleLength))
    }
}
