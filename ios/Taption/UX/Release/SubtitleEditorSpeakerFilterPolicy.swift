import Foundation

/// View-local speaker filtering for the subtitle editor.  It deliberately
/// returns a projected list only: document order, selection, playhead state,
/// editing session and timeline segments remain owned by their existing
/// models and are never rewritten when the filter changes.
nonisolated enum SubtitleEditorSpeakerFilterPolicy {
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
}
