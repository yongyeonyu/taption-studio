import Foundation

nonisolated struct SubtitleEditorSpeakerFilterProjectionKey: Equatable, Sendable {
    static let all = SubtitleEditorSpeakerFilterProjectionKey(
        normalizedSpeakerID: nil,
        normalizedQuery: ""
    )

    let normalizedSpeakerID: String?
    let normalizedQuery: String

    init(speakerID: String?, query: String) {
        normalizedSpeakerID = SpeakerPresentation.normalizedID(speakerID)
        normalizedQuery = query
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
    }

    private init(normalizedSpeakerID: String?, normalizedQuery: String) {
        self.normalizedSpeakerID = normalizedSpeakerID
        self.normalizedQuery = normalizedQuery
    }
}

/// View-local speaker filtering for the subtitle editor.  It deliberately
/// returns a projected list only: document order, selection, playhead state,
/// editing session and timeline segments remain owned by their existing
/// models and are never rewritten when the filter changes.
nonisolated enum SubtitleEditorSpeakerFilterPolicy {
    static func projectionKey(
        speakerID: String?,
        query: String
    ) -> SubtitleEditorSpeakerFilterProjectionKey {
        SubtitleEditorSpeakerFilterProjectionKey(
            speakerID: speakerID,
            query: query
        )
    }

    static func includes(_ segment: SubtitleSegment, speakerID: String?) -> Bool {
        guard let speakerID else { return true }
        let normalizedTarget = SpeakerPresentation.normalizedID(speakerID)
        guard let normalizedTarget else { return true }
        let candidates = [segment.speaker] + (segment.speakerLineAssignments ?? [])
        return candidates.contains {
            SpeakerPresentation.normalizedID($0) == normalizedTarget
        }
    }

    static func filtered(
        subtitles: [SubtitleSegment],
        speakerID: String?
    ) -> [SubtitleSegment] {
        guard speakerID != nil else { return subtitles }
        return subtitles.filter { includes($0, speakerID: speakerID) }
    }

    /// Whole-project count for the filter menu. Text search never changes these
    /// totals, and a multi-speaker row contributes to every matching speaker.
    static func count(
        subtitles: [SubtitleSegment],
        speakerID: String?
    ) -> Int {
        guard speakerID != nil else { return subtitles.count }
        return subtitles.lazy.filter { includes($0, speakerID: speakerID) }.count
    }

    /// The editor's speaker and text filters are a single, presentation-only
    /// projection. Keeping the composition here prevents the visible list,
    /// the menu count, and search results from disagreeing while preserving
    /// the original document array and its stable identities.
    static func filtered(
        subtitles: [SubtitleSegment],
        speakerID: String?,
        query: String
    ) -> [SubtitleSegment] {
        let speakerFiltered = filtered(subtitles: subtitles, speakerID: speakerID)
        let trimmedQuery = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedQuery.isEmpty else { return speakerFiltered }

        return speakerFiltered.filter { segment in
            guard !segment.isGap else { return false }
            guard !segment.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                return false
            }
            return segment.text.range(
                of: trimmedQuery,
                options: .caseInsensitive
            ) != nil
        }
    }
}
