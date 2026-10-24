import Foundation

/// Frame-native timeline records of a `.finalier` generation.
///
/// `timeline.json` carries the clip records and `subtitles.json` the subtitle
/// records; both are sorted arrays of half-open `[startFrame, endFrame)` ranges
/// keyed by a stable id, never one entry per frame. The rational fps is stored
/// verbatim (59.94 -> 60000/1001), so reopening restores the exact frame clock.
/// This type keeps the record shapes, ordering and semantic validation; the
/// package owns persistence (`FinalierProjectStore`).
nonisolated enum AISSProjectTimelineFrameSidecarStore {
    /// Bounds the record arrays so a corrupt/huge payload can never allocate
    /// unbounded on decode. Well above any real project (thousands of rows/clips).
    static let maximumRecordCount = 2_000_000

    // MARK: - Rational timebase

    /// Rational fps/timebase persisted verbatim (59.94 → 60000/1001), so a reopen
    /// restores the exact frame clock instead of a lossy Double.
    struct RationalRate: Codable, Equatable, Sendable {
        let numerator: Int
        let denominator: Int

        var framesPerSecond: Double {
            denominator == 0 ? 0 : Double(numerator) / Double(denominator)
        }

        enum CodingKeys: String, CodingKey {
            case numerator
            case denominator
        }
    }

    // MARK: - Records

    /// One subtitle, `[startFrame, endFrame)` half-open. Never one entry per frame.
    struct SubtitleFrameRecord: Codable, Equatable, Sendable {
        /// The save-time stable UUID string. It keys the sidecar's own dictionary;
        /// the canonical SRT does not persist UUIDs, so reopen re-keys by order.
        let id: String
        let index: Int
        let startFrame: Int
        let endFrame: Int
        let text: String
        let speaker: String?
        let isGap: Bool
        let source: String?
        /// rev430 atomic E2: per-line speaker/color assignments, so the pre-parse
        /// fast path restores the exact styled subtitle the canonical SRT would
        /// parse. Optional + trailing so records written before E2 (and plain
        /// unstyled subtitles) still decode and construct with `nil`.
        let speakerLineAssignments: [String?]?
        let speakerAvatarLinePerformances: [SpeakerAvatarCuePerformance?]?

        init(
            id: String,
            index: Int,
            startFrame: Int,
            endFrame: Int,
            text: String,
            speaker: String?,
            isGap: Bool,
            source: String?,
            speakerLineAssignments: [String?]? = nil,
            speakerAvatarLinePerformances: [SpeakerAvatarCuePerformance?]? = nil
        ) {
            self.id = id
            self.index = index
            self.startFrame = startFrame
            self.endFrame = endFrame
            self.text = text
            self.speaker = speaker
            self.isGap = isGap
            self.source = source
            self.speakerLineAssignments = speakerLineAssignments
            self.speakerAvatarLinePerformances = speakerAvatarLinePerformances
        }

        enum CodingKeys: String, CodingKey {
            case id
            case index
            case startFrame = "start_frame"
            case endFrame = "end_frame"
            case text
            case speaker
            case isGap = "is_gap"
            case source
            case speakerLineAssignments = "speaker_line_assignments"
            case speakerAvatarLinePerformances = "speaker_avatar_line_performances"
        }
    }

    /// One clip, timeline and source both `[startFrame, endFrame)` half-open.
    struct ClipFrameRecord: Codable, Equatable, Sendable {
        let id: String
        let trackID: String
        let trackType: String
        let trackOrder: Int
        let order: Int
        let kind: String
        let sourceInstanceID: String
        let sourceRef: String?
        let displayName: String
        let timelineStartFrame: Int
        let timelineEndFrame: Int
        let sourceStartFrame: Int
        let sourceEndFrame: Int
        let sourceMediaFrameCount: Int
        let sourceFPS: RationalRate
        let sourceWidth: Int
        let sourceHeight: Int
        /// A clip the user deleted but the project keeps, so the delete can be
        /// undone and the sibling app shows the same film. The clip keeps its
        /// frames; `FinalierTimelineMapping` is what hides them.
        ///
        /// New in `finalier.timeline.v2`. A v1 file has no such key, and "no key"
        /// means nothing was deleted — see the decoder below.
        let isDeleted: Bool

        enum CodingKeys: String, CodingKey {
            case id
            case trackID = "track_id"
            case trackType = "track_type"
            case trackOrder = "track_order"
            case order
            case kind
            case sourceInstanceID = "source_instance_id"
            case sourceRef = "source_ref"
            case displayName = "display_name"
            case timelineStartFrame = "timeline_start_frame"
            case timelineEndFrame = "timeline_end_frame"
            case sourceStartFrame = "source_start_frame"
            case sourceEndFrame = "source_end_frame"
            case sourceMediaFrameCount = "source_media_frame_count"
            case sourceFPS = "source_fps"
            case sourceWidth = "source_width"
            case sourceHeight = "source_height"
            case isDeleted = "is_deleted"
        }
    }

    // MARK: - Ordering / validation

    /// Canonical subtitle order: (startFrame, endFrame, id) — sorted by frame so a
    /// reopen pairs record[i] with the i-th canonical subtitle deterministically.
    static let subtitleOrder: (SubtitleFrameRecord, SubtitleFrameRecord) -> Bool = { lhs, rhs in
        if lhs.startFrame != rhs.startFrame { return lhs.startFrame < rhs.startFrame }
        if lhs.endFrame != rhs.endFrame { return lhs.endFrame < rhs.endFrame }
        return lhs.id < rhs.id
    }

    /// Canonical clip order: (order, timelineStartFrame, id).
    static let clipOrder: (ClipFrameRecord, ClipFrameRecord) -> Bool = { lhs, rhs in
        if lhs.order != rhs.order { return lhs.order < rhs.order }
        if lhs.timelineStartFrame != rhs.timelineStartFrame {
            return lhs.timelineStartFrame < rhs.timelineStartFrame
        }
        return lhs.id < rhs.id
    }

    static func validate(
        subtitleRecords: [SubtitleFrameRecord],
        allowsNegativeStart: Bool = true
    ) -> Bool {
        guard subtitleRecords.count <= maximumRecordCount else { return false }
        var seenIDs = Set<String>()
        seenIDs.reserveCapacity(subtitleRecords.count)
        var previous: SubtitleFrameRecord?
        for record in subtitleRecords {
            guard !record.id.isEmpty,
                  (allowsNegativeStart || record.startFrame >= 0),
                  record.endFrame > record.startFrame,
                  seenIDs.insert(record.id).inserted else {
                return false
            }
            if let previous, subtitleOrder(record, previous) {
                return false
            }
            previous = record
        }
        return true
    }

    static func validate(clipRecords: [ClipFrameRecord]) -> Bool {
        guard clipRecords.count <= maximumRecordCount else { return false }
        var seenIDs = Set<String>()
        seenIDs.reserveCapacity(clipRecords.count)
        var previous: ClipFrameRecord?
        for record in clipRecords {
            guard !record.id.isEmpty,
                  record.timelineStartFrame >= 0,
                  record.timelineEndFrame > record.timelineStartFrame,
                  record.sourceStartFrame >= 0,
                  // Source span may be degenerate (0-frame placeholder); only a
                  // negative span is corrupt.
                  record.sourceEndFrame >= record.sourceStartFrame,
                  record.sourceFPS.numerator > 0,
                  record.sourceFPS.denominator > 0,
                  seenIDs.insert(record.id).inserted else {
                return false
            }
            if let previous, clipOrder(record, previous) {
                return false
            }
            previous = record
        }
        return true
    }
}

extension AISSProjectTimelineFrameSidecarStore.ClipFrameRecord {
    /// `is_deleted` arrived with `finalier.timeline.v2`. Reading it as optional is
    /// what keeps every v1 file openable: no key means nothing was deleted, which
    /// is exactly what a v1 project is.
    ///
    /// Declared here rather than in the struct body on purpose — an `init` inside
    /// the body would suppress the memberwise initializer the record builders use,
    /// and that initializer is the one thing keeping the 18-field record readable
    /// at its three construction sites.
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(String.self, forKey: .id)
        trackID = try container.decode(String.self, forKey: .trackID)
        trackType = try container.decode(String.self, forKey: .trackType)
        trackOrder = try container.decode(Int.self, forKey: .trackOrder)
        order = try container.decode(Int.self, forKey: .order)
        kind = try container.decode(String.self, forKey: .kind)
        sourceInstanceID = try container.decode(String.self, forKey: .sourceInstanceID)
        sourceRef = try container.decodeIfPresent(String.self, forKey: .sourceRef)
        displayName = try container.decode(String.self, forKey: .displayName)
        timelineStartFrame = try container.decode(Int.self, forKey: .timelineStartFrame)
        timelineEndFrame = try container.decode(Int.self, forKey: .timelineEndFrame)
        sourceStartFrame = try container.decode(Int.self, forKey: .sourceStartFrame)
        sourceEndFrame = try container.decode(Int.self, forKey: .sourceEndFrame)
        sourceMediaFrameCount = try container.decode(Int.self, forKey: .sourceMediaFrameCount)
        sourceFPS = try container.decode(
            AISSProjectTimelineFrameSidecarStore.RationalRate.self, forKey: .sourceFPS
        )
        sourceWidth = try container.decode(Int.self, forKey: .sourceWidth)
        sourceHeight = try container.decode(Int.self, forKey: .sourceHeight)
        isDeleted = try container.decodeIfPresent(Bool.self, forKey: .isDeleted) ?? false
    }
}
