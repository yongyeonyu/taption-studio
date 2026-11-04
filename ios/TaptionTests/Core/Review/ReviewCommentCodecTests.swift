import Foundation
import Testing
@testable import Taption

/// `REVPKG1104`: the reviewer's file is untrusted. Wrong project, malformed or
/// oversized files are refused whole; bad records are rejected and counted;
/// reconciliation reports changed and vanished captions and edits nothing.
struct ReviewCommentCodecTests {
    static let fps = 30_000.0 / 1_001.0
    static let projectID = UUID()

    static func segments() -> [SubtitleSegment] {
        [
            SubtitleSegment(index: 1, start: FrameClockSync.time(for: 10, fps: fps), end: FrameClockSync.time(for: 50, fps: fps), text: "First"),
            SubtitleSegment(index: 2, start: FrameClockSync.time(for: 60, fps: fps), end: FrameClockSync.time(for: 90, fps: fps), text: "Second")
        ]
    }

    static func anchored(_ segment: SubtitleSegment, text: String = "Fix this", id: UUID = UUID()) -> [String: Any] {
        let range = ReviewPackageIdentity.frameRange(for: segment, fps: fps)
        return [
            "id": id.uuidString,
            "segment_id": segment.id.uuidString,
            "start_frame": range.start,
            "end_frame": range.end,
            "text_hash": ReviewPackageIdentity.textHash(projectID: projectID, segmentID: segment.id, text: segment.text),
            "text": text
        ]
    }

    static func file(projectID: UUID = projectID, version: Int = 1, schema: String = ReviewCommentCodec.schema,
                     comments: [Any]) throws -> Data {
        try JSONSerialization.data(withJSONObject: [
            "schema": schema, "version": version, "project_id": projectID.uuidString,
            "package_id": UUID().uuidString, "exported_at": "2026-11-04T00:00:00Z",
            "saved_at": "2026-11-04T01:00:00Z", "reviewer": "  Dana  ", "comments": comments
        ] as [String: Any])
    }

    // MARK: Decode

    @Test func roundTripAcceptsAnchoredAndGeneralComments() throws {
        let segments = Self.segments()
        let data = try Self.file(comments: [
            Self.anchored(segments[0]),
            ["id": UUID().uuidString, "segment_id": NSNull(), "text": "Overall fine"],
            ["id": UUID().uuidString, "text": "No segment key at all"]
        ])
        let decoded = try ReviewCommentCodec.decode(data, expectedProjectID: Self.projectID)
        #expect(decoded.comments.count == 3)
        #expect(decoded.rejectedCount == 0)
        #expect(decoded.reviewer == "Dana")
        #expect(decoded.comments[0].segmentID == segments[0].id)
        #expect(decoded.comments[0].startFrame == 10 && decoded.comments[0].endFrame == 50)
        #expect(decoded.comments[1].isAnchored == false)
        // The stored codable shape survives its own encode/decode.
        let encoder = JSONEncoder(), decoder = JSONDecoder()
        let again = try decoder.decode([ReviewComment].self, from: encoder.encode(decoded.comments))
        #expect(again == decoded.comments)
    }

    @Test func wrongProjectIsRefusedWhole() throws {
        let data = try Self.file(projectID: UUID(), comments: [Self.anchored(Self.segments()[0])])
        #expect(throws: ReviewCommentDecodeError.self) {
            try ReviewCommentCodec.decode(data, expectedProjectID: Self.projectID)
        }
        do {
            _ = try ReviewCommentCodec.decode(data, expectedProjectID: Self.projectID)
        } catch let error as ReviewCommentDecodeError {
            guard case .wrongProject(let found) = error else { Issue.record("expected wrongProject, got \(error)"); return }
            #expect(found != nil && found != Self.projectID)
        }
        let noProject = try JSONSerialization.data(withJSONObject: ["schema": ReviewCommentCodec.schema, "version": 1, "comments": []])
        #expect(throws: ReviewCommentDecodeError.wrongProject(found: nil)) {
            try ReviewCommentCodec.decode(noProject, expectedProjectID: Self.projectID)
        }
    }

    @Test func malformedForeignNewerAndOversizedAreRefused() throws {
        #expect(throws: ReviewCommentDecodeError.malformed("json")) {
            try ReviewCommentCodec.decode(Data("not json".utf8), expectedProjectID: Self.projectID)
        }
        #expect(throws: ReviewCommentDecodeError.malformed("root")) {
            try ReviewCommentCodec.decode(Data("[1,2]".utf8), expectedProjectID: Self.projectID)
        }
        #expect(throws: ReviewCommentDecodeError.foreignFormat) {
            try ReviewCommentCodec.decode(try Self.file(schema: "finalier.style-presets", comments: []), expectedProjectID: Self.projectID)
        }
        #expect(throws: ReviewCommentDecodeError.newerVersion(2)) {
            try ReviewCommentCodec.decode(try Self.file(version: 2, comments: []), expectedProjectID: Self.projectID)
        }
        #expect(throws: ReviewCommentDecodeError.malformed("comments")) {
            try ReviewCommentCodec.decode(try JSONSerialization.data(withJSONObject: [
                "schema": ReviewCommentCodec.schema, "version": 1, "project_id": Self.projectID.uuidString, "comments": "nope"
            ]), expectedProjectID: Self.projectID)
        }
        let oversized = Data(repeating: 0x20, count: ReviewCommentCodec.maximumBytes + 1)
        #expect(throws: ReviewCommentDecodeError.tooLarge(ReviewCommentCodec.maximumBytes + 1)) {
            try ReviewCommentCodec.decode(oversized, expectedProjectID: Self.projectID)
        }
        let tooMany = try Self.file(comments: Array(repeating: ["id": UUID().uuidString, "text": "x"], count: ReviewCommentCodec.maximumComments + 1))
        #expect(throws: ReviewCommentDecodeError.malformed("count")) {
            try ReviewCommentCodec.decode(tooMany, expectedProjectID: Self.projectID)
        }
    }

    @Test func badRecordsAreRejectedAndCountedNotRepaired() throws {
        let segment = Self.segments()[0]
        var good = Self.anchored(segment)
        let duplicate = good
        var badHash = Self.anchored(segment); badHash["text_hash"] = "zz"
        var inverted = Self.anchored(segment); inverted["end_frame"] = 10
        var negative = Self.anchored(segment); negative["start_frame"] = -1
        var fractional = Self.anchored(segment); fractional["start_frame"] = 10.5
        var noID = Self.anchored(segment); noID.removeValue(forKey: "id")
        var blank = Self.anchored(segment); blank["text"] = "   "
        var tooLong = Self.anchored(segment); tooLong["text"] = String(repeating: "a", count: ReviewCommentCodec.maximumTextLength + 1)
        var halfGeneral: [String: Any] = ["id": UUID().uuidString, "text": "x", "start_frame": 3]
        let notADict: Any = "string"
        good["text"] = "  keep me  "
        halfGeneral["segment_id"] = NSNull()
        let data = try Self.file(comments: [
            good, duplicate, badHash, inverted, negative, fractional, noID, blank, tooLong, halfGeneral, notADict,
            ["id": UUID().uuidString, "segment_id": "not-a-uuid", "start_frame": 1, "end_frame": 2, "text_hash": good["text_hash"]!, "text": "x"]
        ])
        let decoded = try ReviewCommentCodec.decode(data, expectedProjectID: Self.projectID)
        #expect(decoded.comments.count == 1)
        #expect(decoded.comments[0].text == "keep me")
        #expect(decoded.rejectedCount == 11)
    }

    // MARK: Reconciliation

    @Test func reconciliationReportsCurrentChangedVanishedAndGeneral() throws {
        let segments = Self.segments()
        let data = try Self.file(comments: [
            Self.anchored(segments[0], text: "current"),
            Self.anchored(segments[1], text: "will change"),
            ["id": UUID().uuidString, "segment_id": UUID().uuidString, "start_frame": 1, "end_frame": 2,
             "text_hash": String(repeating: "0", count: 64), "text": "orphan"],
            ["id": UUID().uuidString, "text": "general"]
        ])
        let decoded = try ReviewCommentCodec.decode(data, expectedProjectID: Self.projectID)
        // The owner edited the second caption's text after the export.
        let live = [segments[0], segments[1].updatingText("Second, edited")]
        let records = ReviewCommentReconciler.records(
            comments: decoded.comments, reviewer: decoded.reviewer, importedAt: Date(),
            projectID: Self.projectID, segments: live, fps: Self.fps
        )
        #expect(records.map(\.status) == [.current, .changed, .vanished, .general])
        #expect(records[0].cue == 1 && records[0].liveStartFrame == 10 && records[0].liveEndFrame == 50)
        #expect(records[1].cue == 2)
        #expect(records[2].cue == nil && records[2].displayStartFrame == 1)
        // A timing change alone is a conflict too.
        let retimed = [segments[0], SubtitleSegment(
            id: segments[1].id, index: 2, start: FrameClockSync.time(for: 61, fps: Self.fps),
            end: FrameClockSync.time(for: 90, fps: Self.fps), text: "Second"
        )]
        let retimedRecords = ReviewCommentReconciler.records(
            comments: decoded.comments, reviewer: "", importedAt: Date(),
            projectID: Self.projectID, segments: retimed, fps: Self.fps
        )
        #expect(retimedRecords[1].status == .changed)
        #expect(retimedRecords[1].liveStartFrame == 61 && retimedRecords[1].comment.startFrame == 60)
    }

    @Test func reimportLeavesTheSubtitlesByteIdentical() throws {
        let segments = Self.segments()
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        let before = try encoder.encode(segments)
        let data = try Self.file(comments: [Self.anchored(segments[0]), Self.anchored(segments[1], text: "second")])
        let decoded = try ReviewCommentCodec.decode(data, expectedProjectID: Self.projectID)
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("review-store-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = ReviewCommentStore(baseDirectoryURL: directory)
        try store.append(ReviewCommentImport(
            id: UUID(), importedAt: Date(), packageID: decoded.packageID, reviewer: decoded.reviewer,
            rejectedCount: decoded.rejectedCount, comments: decoded.comments
        ), projectID: Self.projectID)
        _ = ReviewCommentReconciler.records(
            comments: store.load(projectID: Self.projectID).allComments, reviewer: "", importedAt: Date(),
            projectID: Self.projectID, segments: segments, fps: Self.fps
        )
        #expect(try encoder.encode(segments) == before)
        #expect(segments.map(\.text) == ["First", "Second"])
    }
}
