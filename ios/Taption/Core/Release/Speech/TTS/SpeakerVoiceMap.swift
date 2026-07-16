import Foundation

/// N7 — assigns a distinct synthesis voice per speaker (integrates with the
/// speaker-separation feature, group J). Keys are normalized speaker IDs
/// (`SpeakerPresentation.normalizedID`), so lookups agree with how segments store
/// their speaker. Portable/serializable so an assignment survives project saves.
public nonisolated struct SpeakerVoiceMap: Codable, Equatable, Sendable {
    /// normalized speaker ID → voice identifier.
    public private(set) var assignments: [String: String]

    public init(assignments: [String: String] = [:]) {
        self.assignments = assignments
    }

    /// The voice assigned to `speaker`, if any. Unknown / nil speakers return nil
    /// so the caller falls back to the document's default voice.
    public func voiceID(for speaker: String?) -> String? {
        guard let key = SpeakerPresentation.normalizedID(speaker) else { return nil }
        return assignments[key]
    }

    /// Returns a copy with `speaker` assigned to `voiceID` (clears when nil).
    public func assigning(speaker: String?, to voiceID: String?) -> SpeakerVoiceMap {
        guard let key = SpeakerPresentation.normalizedID(speaker) else { return self }
        var copy = self
        if let voiceID, !voiceID.isEmpty {
            copy.assignments[key] = voiceID
        } else {
            copy.assignments.removeValue(forKey: key)
        }
        return copy
    }

    public func hasAssignment(for speaker: String?) -> Bool {
        voiceID(for: speaker) != nil
    }
}

/// Auto-assigns voices to speakers by rotating through the available voices,
/// preserving any assignments the user already made.
public nonisolated enum SpeakerVoiceAssigner {
    /// Give every speaker in `speakers` (in first-seen order) a voice, reusing
    /// `existing` where present and otherwise rotating through `voices` so
    /// adjacent speakers differ. Speakers beyond the voice count wrap around.
    public static func autoAssign(
        speakers: [String?],
        voices: [TTSVoiceDescriptor],
        existing: SpeakerVoiceMap = SpeakerVoiceMap()
    ) -> SpeakerVoiceMap {
        guard !voices.isEmpty else { return existing }

        // Distinct normalized speakers in first-seen order.
        var orderedKeys: [String] = []
        var seen = Set<String>()
        for speaker in speakers {
            guard let key = SpeakerPresentation.normalizedID(speaker), !seen.contains(key) else { continue }
            seen.insert(key)
            orderedKeys.append(key)
        }

        // Voices already claimed by preserved assignments shouldn't be handed out
        // again until we run out of fresh ones.
        var used = Set(orderedKeys.compactMap { existing.assignments[$0] })
        var result = existing
        var rotation = 0
        for key in orderedKeys where result.assignments[key] == nil {
            let voice = nextVoice(voices, startingAt: &rotation, avoiding: used)
            result = result.assigning(speaker: key, to: voice.id)
            used.insert(voice.id)
        }
        return result
    }

    private static func nextVoice(
        _ voices: [TTSVoiceDescriptor],
        startingAt rotation: inout Int,
        avoiding used: Set<String>
    ) -> TTSVoiceDescriptor {
        // Prefer an unused voice; once all are used, wrap around deterministically.
        for _ in 0..<voices.count {
            let voice = voices[rotation % voices.count]
            rotation += 1
            if !used.contains(voice.id) { return voice }
        }
        let voice = voices[rotation % voices.count]
        rotation += 1
        return voice
    }
}
