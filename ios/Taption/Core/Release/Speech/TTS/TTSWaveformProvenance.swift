import Foundation

/// N9 — where the audio under a subtitle row came from, so the editor can color
/// the waveform to distinguish the user's own recording from synthesized speech
/// and offer a tap-to-re-record affordance on synthesized regions.
public nonisolated enum TTSWaveformProvenance: String, Codable, Sendable {
    case human      // user-recorded voice (육성)
    case synthetic  // TTS-generated (합성)
}

/// A contiguous stretch of the timeline with a single provenance, anchored to the
/// subtitle row that produced it (so a tap resolves back to a row to re-record).
public nonisolated struct TTSWaveformRegion: Equatable, Sendable, Identifiable {
    public var id: UUID { segmentID }
    public let segmentID: UUID
    public let start: TimeInterval
    public let end: TimeInterval
    public let provenance: TTSWaveformProvenance

    public init(segmentID: UUID, start: TimeInterval, end: TimeInterval, provenance: TTSWaveformProvenance) {
        self.segmentID = segmentID
        self.start = min(start, end)
        self.end = max(start, end)
        self.provenance = provenance
    }

    public func contains(_ time: TimeInterval) -> Bool {
        time >= start && time < end
    }
}

/// Pure classifier that tags subtitle rows as human vs synthetic and answers
/// hit-tests for the "tap a synthesized region to re-record" gesture (N9).
public nonisolated enum TTSWaveformProvenanceClassifier {
    /// Build provenance regions from the track. Gap spacers carry no speech and
    /// are omitted. A row is `synthetic` when its id is in `syntheticSegmentIDs`
    /// (e.g. produced by the dub builder), otherwise `human`.
    public static func regions(
        segments: [SubtitleSegment],
        syntheticSegmentIDs: Set<UUID>
    ) -> [TTSWaveformRegion] {
        segments.compactMap { segment in
            guard !segment.isGap else { return nil }
            return TTSWaveformRegion(
                segmentID: segment.id,
                start: segment.start,
                end: segment.end,
                provenance: syntheticSegmentIDs.contains(segment.id) ? .synthetic : .human
            )
        }
    }

    /// The region under `time`, if any (last-match wins on overlap so a later,
    /// freshly synthesized region shadows an older one).
    public static func region(at time: TimeInterval, in regions: [TTSWaveformRegion]) -> TTSWaveformRegion? {
        regions.last { $0.contains(time) }
    }

    /// A synthesized region under `time` — the tap-to-re-record target.
    public static func reRecordTarget(at time: TimeInterval, in regions: [TTSWaveformRegion]) -> TTSWaveformRegion? {
        guard let region = region(at: time, in: regions), region.provenance == .synthetic else { return nil }
        return region
    }
}
