import Foundation
import TaptionSubtitlePolicy

/// JAM1125A01: which caption lines show the jamo typing effect, and how fast.
///
/// Presentation only. Caption text, timing and ids never change; the effect
/// is keyed by the stable subtitle id, so it survives text and timing edits
/// and disappears with a line that is deleted, split or merged.
nonisolated struct SubtitleTypingEffectSettings: Codable, Equatable, Sendable {
    static let empty = SubtitleTypingEffectSettings(lineIDs: [], speed: 1)
    static let speedRange: ClosedRange<Double> = 0.5...3

    /// Sorted so that equal sets encode to equal bytes.
    let lineIDs: [UUID]
    let speed: Double

    init(lineIDs: some Sequence<UUID>, speed: Double) {
        self.lineIDs = Array(Set(lineIDs)).sorted { $0.uuidString < $1.uuidString }
        self.speed = speed.isFinite
            ? min(max(speed, Self.speedRange.lowerBound), Self.speedRange.upperBound)
            : 1
    }

    enum CodingKeys: String, CodingKey {
        case lineIDs = "line_ids"
        case speed
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            lineIDs: try container.decodeIfPresent([UUID].self, forKey: .lineIDs) ?? [],
            speed: try container.decodeIfPresent(Double.self, forKey: .speed) ?? 1
        )
    }

    var isEmpty: Bool { lineIDs.isEmpty }

    func contains(_ id: UUID) -> Bool {
        lineIDs.contains(id)
    }

    func setting(_ id: UUID, enabled: Bool) -> SubtitleTypingEffectSettings {
        var ids = Set(lineIDs)
        if enabled { ids.insert(id) } else { ids.remove(id) }
        return SubtitleTypingEffectSettings(lineIDs: ids, speed: speed)
    }

    func withSpeed(_ speed: Double) -> SubtitleTypingEffectSettings {
        SubtitleTypingEffectSettings(lineIDs: lineIDs, speed: speed)
    }

    /// Drops ids of lines that no longer exist, so a saved project never
    /// carries stale ids.
    func pruned(to subtitles: [SubtitleSegment]) -> SubtitleTypingEffectSettings {
        guard !isEmpty else { return self }
        let live = Set(subtitles.lazy.filter { !$0.isGap }.map(\.id))
        return SubtitleTypingEffectSettings(lineIDs: lineIDs.filter(live.contains), speed: speed)
    }

    /// Split and merge create lines with new ids. Each new line that overlaps
    /// a line that had the effect keeps it, so the effect stays until the user
    /// turns it off (owner 2026-11-27). `before` and `after` may be the
    /// edited ranges only.
    func inheriting(
        from before: some Collection<SubtitleSegment>,
        into after: some Collection<SubtitleSegment>
    ) -> SubtitleTypingEffectSettings {
        guard !isEmpty else { return self }
        let typed = before.filter { !$0.isGap && contains($0.id) }
        guard !typed.isEmpty else { return self }
        let beforeIDs = Set(before.map(\.id))
        let afterIDs = Set(after.map(\.id))
        var ids = Set(lineIDs)
        for line in after where !line.isGap && !ids.contains(line.id) {
            // A new line (a split half), or a line that absorbed a typed line
            // whose id is gone (a merge that kept the other id).
            let isNew = !beforeIDs.contains(line.id)
            if typed.contains(where: {
                $0.start < line.end && line.start < $0.end && (isNew || !afterIDs.contains($0.id))
            }) {
                ids.insert(line.id)
            }
        }
        guard ids.count != lineIDs.count else { return self }
        return SubtitleTypingEffectSettings(lineIDs: ids, speed: speed)
    }

    var rhythm: JamoTypingRhythm {
        JamoTypingRhythm(speed: speed)
    }
}

/// JAM1125A01: the speeds the editor offers. The speed is one value for the
/// whole project, shared by every line with the effect.
nonisolated enum SubtitleTypingEffectSpeedPreset: String, CaseIterable, Equatable, Sendable {
    case slow
    case normal
    case fast
    case veryFast

    var speed: Double {
        switch self {
        case .slow: 0.75
        case .normal: 1
        case .fast: 1.5
        case .veryFast: 2
        }
    }

    /// The preset whose speed equals `speed`, or nil for any other speed.
    static func matching(_ speed: Double) -> SubtitleTypingEffectSpeedPreset? {
        allCases.first { abs($0.speed - speed) < 0.0001 }
    }
}

/// Applies the typing effect to subtitle values. UI-free and deterministic,
/// so preview, burn-in and SRT use the same states and frames.
nonisolated enum SubtitleTypingEffectPresentation {
    /// The text the line shows at `time`, or the original text when the line
    /// has no effect or `time` is outside it.
    static func displayedText(
        for segment: SubtitleSegment,
        at time: TimeInterval,
        fps: Double,
        settings: SubtitleTypingEffectSettings
    ) -> String {
        guard settings.contains(segment.id), !segment.isGap, fps > 0 else { return segment.text }
        let frame = Int((time * fps).rounded(.down))
        let cues = cues(for: segment, fps: fps, settings: settings)
        return cues.last(where: { $0.startFrame <= frame })?.text ?? segment.text
    }

    /// The player overlay's text at `frame`. `text` is what the overlay
    /// would show without the effect (it can be a translation), so the
    /// typing runs over that text on the segment's own time range.
    static func displayedText(
        _ text: String,
        of segment: SubtitleSegment?,
        atFrame frame: Int,
        fps: Double,
        settings: SubtitleTypingEffectSettings
    ) -> String {
        guard let segment, settings.contains(segment.id), !segment.isGap, fps > 0 else { return text }
        let cues = cues(for: segment.updatingText(text), fps: fps, settings: settings)
        return cues.last(where: { $0.startFrame <= frame })?.text ?? text
    }

    /// The line's cumulative cues on its own frame grid.
    static func cues(
        for segment: SubtitleSegment,
        fps: Double,
        settings: SubtitleTypingEffectSettings
    ) -> [JamoTypingCue] {
        let startFrame = Int((segment.start * fps).rounded())
        let endFrame = Int((segment.end * fps).rounded())
        return JamoTypingCuePlanner.cues(
            text: segment.text,
            startFrame: startFrame,
            endFrame: endFrame,
            fps: fps,
            rhythm: settings.rhythm
        )
    }

    /// Cumulative SRT rows: each line with the effect becomes one row per
    /// typing state, with the same speaker and source. Other rows are
    /// returned unchanged. Ids of the generated rows are derived from the
    /// line id, so the same project exports the same file.
    static func expandedForExport(
        _ subtitles: [SubtitleSegment],
        fps: Double,
        settings: SubtitleTypingEffectSettings
    ) -> [SubtitleSegment] {
        guard !settings.isEmpty, fps > 0 else { return subtitles }
        var result: [SubtitleSegment] = []
        result.reserveCapacity(subtitles.count)
        for segment in subtitles {
            guard settings.contains(segment.id), !segment.isGap else {
                result.append(segment)
                continue
            }
            let cues = cues(for: segment, fps: fps, settings: settings)
            guard cues.count > 1 else {
                result.append(segment)
                continue
            }
            for (offset, cue) in cues.enumerated() {
                let isLast = offset == cues.count - 1
                result.append(
                    SubtitleSegment(
                        id: isLast ? segment.id : derivedID(segment.id, offset: offset),
                        index: segment.index,
                        start: offset == 0 ? segment.start : Double(cue.startFrame) / fps,
                        end: isLast ? segment.end : Double(cue.endFrame) / fps,
                        text: cue.text,
                        speaker: segment.speaker,
                        speakerLineAssignments: segment.speakerLineAssignments,
                        speakerAvatarLinePerformances: segment.speakerAvatarLinePerformances,
                        isGap: false,
                        source: segment.source
                    )
                )
            }
        }
        return result
    }

    private static func derivedID(_ id: UUID, offset: Int) -> UUID {
        var bytes = id.uuid
        // Fold the offset into the last four bytes; deterministic per line.
        let value = UInt32(truncatingIfNeeded: offset &+ 1)
        bytes.12 ^= UInt8(truncatingIfNeeded: value >> 24)
        bytes.13 ^= UInt8(truncatingIfNeeded: value >> 16)
        bytes.14 ^= UInt8(truncatingIfNeeded: value >> 8)
        bytes.15 ^= UInt8(truncatingIfNeeded: value)
        return UUID(uuid: bytes)
    }
}
