import CoreGraphics
import Foundation
import TaptionCoreEngine
import FinalierProjectFormatKit
import TaptionSubtitlePolicy
import Testing
@testable import Taption

/// Q8: a deleted clip is kept in the project instead of being dropped, so a delete is
/// reversible and the two apps can show the same film — the gap is closed over with
/// `FinalierTimelineMapping`, not by removing the clip.
///
/// The flag has to survive five places and every one of them fails *silently* on its own:
/// the JSON key, the persisted record, the mapped clip, the record builder, and a real
/// save/open. The fifth thing pinned here is the v1 reader, which is what makes writing v2
/// safe while BOKKI still writes v1.
struct FinalierDeletedClipModelTests {
    private typealias Store = AISSProjectTimelineFrameSidecarStore
    private typealias Record = Store.ClipFrameRecord
    private static let rate = 30_000.0 / 1_001.0

    // MARK: - The persisted record

    private static func record(isDeleted: Bool) -> Record {
        Record(
            id: "clip-1",
            trackID: "video_track_0",
            trackType: "video",
            trackOrder: 0,
            order: 0,
            kind: "video",
            sourceInstanceID: "instance-1",
            sourceRef: "file:///media/movie.mov",
            displayName: "Clip",
            timelineStartFrame: 0,
            timelineEndFrame: 120,
            sourceStartFrame: 0,
            sourceEndFrame: 120,
            sourceMediaFrameCount: 1_200,
            sourceFPS: Store.RationalRate(numerator: 30_000, denominator: 1_001),
            sourceWidth: 1_920,
            sourceHeight: 1_080,
            isDeleted: isDeleted
        )
    }

    private static func json(_ record: Record) throws -> [String: Any] {
        try #require(JSONSerialization.jsonObject(with: JSONEncoder().encode(record)) as? [String: Any])
    }

    @Test func theRecordWritesTheSnakeCaseKey() throws {
        #expect(try Self.json(Self.record(isDeleted: true))["is_deleted"] as? Bool == true)
        #expect(try Self.json(Self.record(isDeleted: false))["is_deleted"] as? Bool == false)
    }

    /// Exactly what a `finalier.timeline.v1` file contains: no key at all. Reading it as
    /// "not deleted" is the whole of the v1 reader for this field.
    @Test func aRecordWithoutTheKeyReadsAsNotDeleted() throws {
        var object = try Self.json(Self.record(isDeleted: true))
        object.removeValue(forKey: "is_deleted")
        let decoded = try JSONDecoder().decode(
            Record.self,
            from: JSONSerialization.data(withJSONObject: object)
        )
        #expect(decoded.isDeleted == false)
        #expect(decoded.id == "clip-1")
        #expect(decoded.timelineEndFrame == 120)
        #expect(decoded.sourceFPS == Store.RationalRate(numerator: 30_000, denominator: 1_001))
    }

    @Test func aDeletedClipRoundTrips() throws {
        let original = Self.record(isDeleted: true)
        let decoded = try JSONDecoder().decode(Record.self, from: JSONEncoder().encode(original))
        #expect(decoded == original)
    }

    // MARK: - The mapped clip

    private static func mappedClip(isDeleted: Bool) -> AISSProjectMappedClip {
        AISSProjectMappedClip(
            id: "clip-1", order: 0, kind: .video,
            sourceURL: URL(fileURLWithPath: "/tmp/movie.mov"), displayName: "Clip",
            timelineStartFrame: 0, timelineEndFrame: 120,
            timelineStart: 0, timelineEnd: 4,
            sourceFrameCount: 120, sourceDuration: 4,
            fps: rate, sourceSize: CGSize(width: 1_920, height: 1_080),
            sourceInstanceID: "instance-1", isDeleted: isDeleted
        )
    }

    @Test func theMappedClipRoundTripsTheFlag() throws {
        let original = Self.mappedClip(isDeleted: true)
        let decoded = try JSONDecoder().decode(
            AISSProjectMappedClip.self, from: JSONEncoder().encode(original)
        )
        #expect(decoded.isDeleted)
        #expect(decoded == original)
    }

    /// A project saved before the field existed must not come back with every clip deleted.
    @Test func aMappedClipSavedBeforeTheFlagExistedIsNotDeleted() throws {
        var object = try #require(
            JSONSerialization.jsonObject(with: JSONEncoder().encode(Self.mappedClip(isDeleted: true)))
                as? [String: Any]
        )
        object.removeValue(forKey: "isDeleted")
        let decoded = try JSONDecoder().decode(
            AISSProjectMappedClip.self,
            from: JSONSerialization.data(withJSONObject: object)
        )
        #expect(decoded.isDeleted == false)
    }

    // MARK: - The write path

    @Test func theRecordBuilderCopiesTheFlag() {
        let records = FinalierTimelineRecordBuilder.clipRecords(
            from: [Self.mappedClip(isDeleted: false), Self.mappedClip(isDeleted: true)]
        ) { _ in nil }
        #expect(records.map(\.isDeleted) == [false, true])
    }

    // MARK: - A real package

    /// Save then open: the deleted clip comes back as deleted, in its place, with its frames
    /// intact — and the file it was written to says `v2`.
    @Test func aPublishedProjectKeepsADeletedClip() throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("FinalierDeleted-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let packageURL = root.appendingPathComponent("Deleted.finalier", isDirectory: true)
        defer {
            FinalierProjectPaths.removeWorkingSet(
                forProjectID: FinalierProjectPaths.projectID(for: packageURL),
                packageURL: packageURL
            )
            try? FileManager.default.removeItem(at: root)
        }
        let source = root.appendingPathComponent("movie.mov")
        try Data(repeating: 7, count: 4_096).write(to: source)

        func clip(_ id: String, order: Int, start: Int, end: Int, deleted: Bool) -> AISSProjectMappedClip {
            let length = end - start
            return AISSProjectMappedClip(
                id: id, order: order, kind: .video, sourceURL: source, displayName: id,
                timelineStartFrame: start, timelineEndFrame: end,
                timelineStart: FrameClockSync.time(for: start, fps: Self.rate),
                timelineEnd: FrameClockSync.time(for: end, fps: Self.rate),
                sourceFrameCount: length,
                sourceDuration: FrameClockSync.time(for: length, fps: Self.rate),
                sourceStartFrame: 0, sourceEndFrame: length,
                sourceMediaFrameCount: 1_200, fps: Self.rate,
                sourceSize: CGSize(width: 1_920, height: 1_080),
                sourceInstanceID: "instance-\(id)", isDeleted: deleted
            )
        }

        let snapshot = TaptionFinalierSaveSnapshot(
            destinationURL: packageURL,
            subtitles: [],
            clips: [
                clip("clip-a", order: 0, start: 0, end: 60, deleted: false),
                // deleted, and still holding 60..120: the frames stay, only the picture hides
                clip("clip-b", order: 1, start: 60, end: 120, deleted: true),
            ],
            fps: Self.rate,
            totalFrames: 120,
            environment: TaptionEditEnvironment(
                editor: TaptionEditEnvironment.EditorState(lastPlayheadFrame: 0),
                media: TaptionEditEnvironment.MediaIdentity(mediaSource: "file")
            ),
            styleSettings: .desktopDefault
        )
        _ = try FinalierProjectStore.publish(snapshot: snapshot)

        let opened = try FinalierProjectStore.open(url: packageURL)
        #expect(opened.decoded.timeline.schema == FinalierTimelineDocument.schema)
        let records = opened.decoded.timeline.clips
        #expect(records.map(\.id) == ["clip-a", "clip-b"])
        #expect(records.map(\.isDeleted) == [false, true])
        #expect(records.map(\.timelineStartFrame) == [0, 60])
        #expect(records.map(\.timelineEndFrame) == [60, 120])
    }
}
