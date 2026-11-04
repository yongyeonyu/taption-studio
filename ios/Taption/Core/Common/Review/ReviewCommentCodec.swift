import Foundation

/// One reviewer comment as the comments file carries it (`REVPKG1104`). A
/// segment-anchored comment names the caption it was written on by stable id,
/// the frame range and the salted text hash the reviewer saw; a general
/// comment has none of those.
nonisolated struct ReviewComment: Equatable, Sendable, Identifiable, Codable {
    let id: UUID
    let segmentID: UUID?
    let startFrame: Int?
    let endFrame: Int?
    let textHash: String?
    let text: String

    enum CodingKeys: String, CodingKey {
        case id
        case segmentID = "segment_id"
        case startFrame = "start_frame"
        case endFrame = "end_frame"
        case textHash = "text_hash"
        case text
    }

    var isAnchored: Bool { segmentID != nil }
}

/// A validated comments file.
nonisolated struct ReviewCommentFile: Equatable, Sendable {
    let projectID: UUID
    let packageID: UUID?
    let exportedAt: String?
    let savedAt: String?
    let reviewer: String
    let comments: [ReviewComment]
    /// Records that failed validation. They are never repaired or kept.
    let rejectedCount: Int
}

nonisolated enum ReviewCommentDecodeError: Error, Equatable {
    case tooLarge(Int)
    case malformed(String)
    case foreignFormat
    case newerVersion(Int)
    case wrongProject(found: UUID?)
}

/// Strict, bounded reader of the reviewer's file. Untrusted input: the file
/// came from a browser download the owner picked in Files.
nonisolated enum ReviewCommentCodec {
    static let schema = "finalier.review.comments"
    static let currentVersion = 1
    static let maximumBytes = 2_097_152
    static let maximumComments = 2_000
    static let maximumTextLength = 4_000
    static let maximumReviewerLength = 120
    static let maximumFrame = 100_000_000

    static func decode(_ data: Data, expectedProjectID: UUID) throws -> ReviewCommentFile {
        guard data.count <= maximumBytes else { throw ReviewCommentDecodeError.tooLarge(data.count) }
        let object: Any
        do {
            object = try JSONSerialization.jsonObject(with: data, options: [])
        } catch {
            throw ReviewCommentDecodeError.malformed("json")
        }
        guard let root = object as? [String: Any] else { throw ReviewCommentDecodeError.malformed("root") }
        guard let schema = root["schema"] as? String, schema == Self.schema else {
            throw ReviewCommentDecodeError.foreignFormat
        }
        guard let version = integer(root["version"]) else { throw ReviewCommentDecodeError.malformed("version") }
        guard version <= currentVersion else { throw ReviewCommentDecodeError.newerVersion(version) }
        let projectID = uuid(root["project_id"])
        guard projectID == expectedProjectID else {
            throw ReviewCommentDecodeError.wrongProject(found: projectID)
        }
        guard let rawComments = root["comments"] as? [Any] else { throw ReviewCommentDecodeError.malformed("comments") }
        guard rawComments.count <= maximumComments else { throw ReviewCommentDecodeError.malformed("count") }
        var accepted: [ReviewComment] = []
        var seen = Set<UUID>()
        var rejected = 0
        for raw in rawComments {
            guard let comment = comment(from: raw), !seen.contains(comment.id) else {
                rejected += 1
                continue
            }
            seen.insert(comment.id)
            accepted.append(comment)
        }
        var reviewer = (root["reviewer"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        if reviewer.count > maximumReviewerLength { reviewer = String(reviewer.prefix(maximumReviewerLength)) }
        return ReviewCommentFile(
            projectID: expectedProjectID,
            packageID: uuid(root["package_id"]),
            exportedAt: boundedString(root["exported_at"], 64),
            savedAt: boundedString(root["saved_at"], 64),
            reviewer: reviewer,
            comments: accepted,
            rejectedCount: rejected
        )
    }

    /// Nil for anything that is not exactly an anchored or a general comment.
    static func comment(from raw: Any) -> ReviewComment? {
        guard let dict = raw as? [String: Any],
              let id = uuid(dict["id"]),
              let text = dict["text"] as? String
        else { return nil }
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, trimmed.count <= maximumTextLength else { return nil }
        let segmentRaw = dict["segment_id"]
        let isGeneral = segmentRaw == nil || segmentRaw is NSNull
        if isGeneral {
            guard isAbsent(dict["start_frame"]), isAbsent(dict["end_frame"]), isAbsent(dict["text_hash"]) else {
                return nil
            }
            return ReviewComment(id: id, segmentID: nil, startFrame: nil, endFrame: nil, textHash: nil, text: trimmed)
        }
        guard let segmentID = uuid(segmentRaw),
              let start = integer(dict["start_frame"]), let end = integer(dict["end_frame"]),
              start >= 0, end > start, end <= maximumFrame,
              let hash = dict["text_hash"] as? String, isHexDigest(hash)
        else { return nil }
        return ReviewComment(
            id: id, segmentID: segmentID, startFrame: start, endFrame: end, textHash: hash.lowercased(), text: trimmed
        )
    }

    static func isHexDigest(_ value: String) -> Bool {
        value.count == 64 && value.unicodeScalars.allSatisfy { ("0"..."9").contains($0) || ("a"..."f").contains($0) || ("A"..."F").contains($0) }
    }

    private static func isAbsent(_ value: Any?) -> Bool { value == nil || value is NSNull }

    private static func uuid(_ value: Any?) -> UUID? {
        guard let string = value as? String else { return nil }
        return UUID(uuidString: string)
    }

    private static func integer(_ value: Any?) -> Int? {
        // A JSON `true` bridges to NSNumber as well; only a real number counts.
        guard let number = value as? NSNumber, CFGetTypeID(number) != CFBooleanGetTypeID() else { return nil }
        let double = number.doubleValue
        guard double.isFinite, double == double.rounded(), abs(double) < 1e12 else { return nil }
        return number.intValue
    }

    private static func boundedString(_ value: Any?, _ limit: Int) -> String? {
        guard let string = value as? String else { return nil }
        return string.count <= limit ? string : String(string.prefix(limit))
    }
}

// MARK: - Reconciliation

/// What the live document says about a comment's anchor.
nonisolated enum ReviewCommentStatus: String, Equatable, Sendable {
    /// The caption still has the text and frames the reviewer saw.
    case current
    /// Same caption id, but its text or frames changed since the export.
    case changed
    /// No caption with this id exists any more.
    case vanished
    /// Not anchored to a caption.
    case general
}

nonisolated struct ReviewCommentRecord: Equatable, Sendable, Identifiable {
    let comment: ReviewComment
    let status: ReviewCommentStatus
    /// Live cue number when the caption still exists.
    let cue: Int?
    /// Live frame range when the caption still exists; the reviewer's own
    /// frames are on the comment.
    let liveStartFrame: Int?
    let liveEndFrame: Int?
    let reviewer: String
    let importedAt: Date

    var id: UUID { comment.id }

    /// Frame to show, and to seek to: the live caption when it exists, else the
    /// range the reviewer saw.
    var displayStartFrame: Int? { liveStartFrame ?? comment.startFrame }
    var displayEndFrame: Int? { liveEndFrame ?? comment.endFrame }
}

/// Pure comparison of imported comments against the live segments. Reports;
/// never edits.
nonisolated enum ReviewCommentReconciler {
    static func records(
        comments: [ReviewComment],
        reviewer: String,
        importedAt: Date,
        projectID: UUID,
        segments: [SubtitleSegment],
        fps: Double
    ) -> [ReviewCommentRecord] {
        let cueIndexByID = SubtitleSegmentIndexing.exportCueIndexByID(for: segments, shouldInclude: SRTFormatter.shouldFormat)
        var byID: [UUID: SubtitleSegment] = [:]
        for segment in segments { byID[segment.id] = segment }
        return comments.map { comment in
            guard let segmentID = comment.segmentID else {
                return ReviewCommentRecord(
                    comment: comment, status: .general, cue: nil, liveStartFrame: nil, liveEndFrame: nil,
                    reviewer: reviewer, importedAt: importedAt
                )
            }
            guard let segment = byID[segmentID] else {
                return ReviewCommentRecord(
                    comment: comment, status: .vanished, cue: nil, liveStartFrame: nil, liveEndFrame: nil,
                    reviewer: reviewer, importedAt: importedAt
                )
            }
            let range = ReviewPackageIdentity.frameRange(for: segment, fps: fps)
            let hash = ReviewPackageIdentity.textHash(projectID: projectID, segmentID: segmentID, text: segment.text)
            let unchanged = hash == comment.textHash && range.start == comment.startFrame && range.end == comment.endFrame
            return ReviewCommentRecord(
                comment: comment,
                status: unchanged ? .current : .changed,
                cue: cueIndexByID[segmentID],
                liveStartFrame: range.start,
                liveEndFrame: range.end,
                reviewer: reviewer,
                importedAt: importedAt
            )
        }
    }
}
