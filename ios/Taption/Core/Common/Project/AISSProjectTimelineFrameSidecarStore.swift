import CryptoKit
import Foundation

/// rev430 atomic E: persists the timeline subtitle and clip **frame** geometry as
/// two project sidecars so a valid reopen can hydrate the frame arrays and prewarm
/// the existing in-memory indexes (`FrameClockSegmentIndex`,
/// `NLEMulticlipTimelinePlanner.SyncedClipIndex`, `ContentViewModel.TimelineCache`)
/// immediately, without re-projecting every segment/clip.
///
/// The canonical FCPXML spine and assets SRT remain the interoperable authority.
/// The v2 subtitle sidecar additionally preserves Taption-native signed frame
/// timing that those zero-based formats cannot encode. Every sidecar is manifest
/// bound to the exact canonical FCPXML + SRT bytes (SHA-256 + byte size), so any
/// external edit / partial write / stale asset fails the fast path and the caller
/// re-parses the canonical documents (then rewrites the sidecar on explicit Save).
///
/// Structure never stores one entry per frame: a 30-minute 59.94 fps project is
/// ~107,892 frames but only ~1,000 subtitles + ~314 clips, so each sidecar is a
/// sorted array of records with half-open `[startFrame, endFrame)` ranges keyed by
/// a stable id, and the id→record dictionary is rebuilt in memory on load.
///
/// Layout inside `<project>.assets/`:
/// - `timeline-subtitles.frames.json` — sorted subtitle frame records.
/// - `timeline-clips.frames.json` — sorted clip frame records.
/// - `timeline-frames.manifest.json` — schema, project identity, monotonic save
///   generation, rational fps/timebase, total frames, the canonical FCPXML/SRT
///   SHA-256 + byte size, and each sidecar's SHA-256 + byte size + record count.
///   Committed LAST so a reader validating manifest → payload never trusts a
///   manifest that outruns its payloads.
nonisolated enum AISSProjectTimelineFrameSidecarStore {
    static let subtitleSidecarFilename = "timeline-subtitles.frames.json"
    static let clipSidecarFilename = "timeline-clips.frames.json"
    static let manifestFilename = "timeline-frames.manifest.json"
    static let schema = "taption.project.timeline_frames.v2"
    static let legacySchema = "taption.project.timeline_frames.v1"
    static let subtitleRole = "timeline_subtitle_frames"
    static let clipRole = "timeline_clip_frames"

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
        }
    }

    // MARK: - Sidecar payloads

    struct SubtitleSidecar: Codable, Equatable, Sendable {
        let schema: String
        let role: String
        let projectIdentity: String
        let saveGeneration: Int
        let fps: RationalRate
        let totalFrames: Int
        let records: [SubtitleFrameRecord]

        enum CodingKeys: String, CodingKey {
            case schema
            case role
            case projectIdentity = "project_identity"
            case saveGeneration = "save_generation"
            case fps
            case totalFrames = "total_frames"
            case records
        }
    }

    struct ClipSidecar: Codable, Equatable, Sendable {
        let schema: String
        let role: String
        let projectIdentity: String
        let saveGeneration: Int
        let fps: RationalRate
        let totalFrames: Int
        let records: [ClipFrameRecord]

        enum CodingKeys: String, CodingKey {
            case schema
            case role
            case projectIdentity = "project_identity"
            case saveGeneration = "save_generation"
            case fps
            case totalFrames = "total_frames"
            case records
        }
    }

    // MARK: - Manifest (committed last)

    struct Manifest: Codable, Equatable, Sendable {
        let schema: String
        let subtitleRole: String
        let clipRole: String
        let projectIdentity: String
        let saveGeneration: Int
        let fps: RationalRate
        let totalFrames: Int
        let canonicalFCPXMLSHA256: String
        let canonicalFCPXMLByteSize: Int
        let canonicalSRTSHA256: String
        let canonicalSRTByteSize: Int
        let subtitleSidecarSHA256: String
        let subtitleSidecarByteSize: Int
        let subtitleRecordCount: Int
        let clipSidecarSHA256: String
        let clipSidecarByteSize: Int
        let clipRecordCount: Int
        let timelineFillerState: TaptionTimelineFillerState?

        enum CodingKeys: String, CodingKey {
            case schema
            case subtitleRole = "subtitle_role"
            case clipRole = "clip_role"
            case projectIdentity = "project_identity"
            case saveGeneration = "save_generation"
            case fps
            case totalFrames = "total_frames"
            case canonicalFCPXMLSHA256 = "canonical_fcpxml_sha256"
            case canonicalFCPXMLByteSize = "canonical_fcpxml_byte_size"
            case canonicalSRTSHA256 = "canonical_srt_sha256"
            case canonicalSRTByteSize = "canonical_srt_byte_size"
            case subtitleSidecarSHA256 = "subtitle_sidecar_sha256"
            case subtitleSidecarByteSize = "subtitle_sidecar_byte_size"
            case subtitleRecordCount = "subtitle_record_count"
            case clipSidecarSHA256 = "clip_sidecar_sha256"
            case clipSidecarByteSize = "clip_sidecar_byte_size"
            case clipRecordCount = "clip_record_count"
            case timelineFillerState = "timeline_filler_state"
        }
    }

    /// The validated payload returned on a fast-path restore.
    struct Hydrated: Equatable, Sendable {
        let manifest: Manifest
        let subtitles: [SubtitleFrameRecord]
        let clips: [ClipFrameRecord]
    }

    enum RestoreOutcome: Equatable, Sendable {
        case restored(Hydrated)
        case miss(reason: String)
    }

    // MARK: - URLs

    static func assetsDirectoryURL(projectURL: URL) -> URL {
        TaptionFCPXMLProjectWriter.assetsDirectoryURL(for: projectURL)
    }

    static func subtitleSidecarURL(projectURL: URL) -> URL {
        assetsDirectoryURL(projectURL: projectURL).appendingPathComponent(subtitleSidecarFilename)
    }

    static func clipSidecarURL(projectURL: URL) -> URL {
        assetsDirectoryURL(projectURL: projectURL).appendingPathComponent(clipSidecarFilename)
    }

    static func manifestURL(projectURL: URL) -> URL {
        assetsDirectoryURL(projectURL: projectURL).appendingPathComponent(manifestFilename)
    }

    // MARK: - Monotonic save generation

    /// The next monotonic save generation: the previously committed manifest's
    /// generation + 1, or 1 when no valid manifest exists yet. Reading the last
    /// committed manifest keeps the counter monotonic across reopens.
    static func nextSaveGeneration(
        projectURL: URL,
        fileManager: FileManager = .default
    ) -> Int {
        guard let data = try? Data(contentsOf: manifestURL(projectURL: projectURL)),
              let manifest = try? JSONDecoder().decode(Manifest.self, from: data),
              manifest.saveGeneration >= 0 else {
            return 1
        }
        return manifest.saveGeneration + 1
    }

    // MARK: - Save

    /// Persists both frame sidecars and the binding manifest at a single
    /// generation. Sorts and semantically validates the records, temp-stages each
    /// file with a readback + size + SHA-256 + decode + re-validation, then commits
    /// the two payloads and (last) the manifest, rolling back on any failure.
    /// Returns `false` — writing nothing durable — when the records are malformed,
    /// the identity is empty, or a staged file fails readback. A pre-commit failure
    /// leaves the previous good generation fully intact.
    @discardableResult
    static func save(
        subtitleRecords: [SubtitleFrameRecord],
        clipRecords: [ClipFrameRecord],
        timelineFillerState: TaptionTimelineFillerState = .empty,
        fps: RationalRate,
        totalFrames: Int,
        canonicalFCPXMLData: Data,
        canonicalSRTData: Data,
        saveGeneration: Int,
        projectIdentity: String,
        projectURL: URL,
        fileManager: FileManager = .default
    ) -> Bool {
        guard !projectIdentity.isEmpty,
              saveGeneration >= 1,
              totalFrames >= 0,
              fps.numerator > 0, fps.denominator > 0,
              subtitleRecords.count <= maximumRecordCount,
              clipRecords.count <= maximumRecordCount else {
            return false
        }

        let resolvedTotalFrames = max(totalFrames, timelineFillerState.totalFrames)
        let sortedSubtitles = subtitleRecords.sorted(by: subtitleOrder)
        let sortedClips = clipRecords.sorted(by: clipOrder)
        guard validate(subtitleRecords: sortedSubtitles),
              validate(clipRecords: sortedClips) else {
            return false
        }

        let subtitleSidecar = SubtitleSidecar(
            schema: schema,
            role: subtitleRole,
            projectIdentity: projectIdentity,
            saveGeneration: saveGeneration,
            fps: fps,
            totalFrames: resolvedTotalFrames,
            records: sortedSubtitles
        )
        let clipSidecar = ClipSidecar(
            schema: schema,
            role: clipRole,
            projectIdentity: projectIdentity,
            saveGeneration: saveGeneration,
            fps: fps,
            totalFrames: resolvedTotalFrames,
            records: sortedClips
        )
        guard let subtitleData = try? sortedJSONEncoder.encode(subtitleSidecar),
              let clipData = try? sortedJSONEncoder.encode(clipSidecar) else {
            return false
        }

        let manifest = Manifest(
            schema: schema,
            subtitleRole: subtitleRole,
            clipRole: clipRole,
            projectIdentity: projectIdentity,
            saveGeneration: saveGeneration,
            fps: fps,
            totalFrames: resolvedTotalFrames,
            canonicalFCPXMLSHA256: hexDigest(canonicalFCPXMLData),
            canonicalFCPXMLByteSize: canonicalFCPXMLData.count,
            canonicalSRTSHA256: hexDigest(canonicalSRTData),
            canonicalSRTByteSize: canonicalSRTData.count,
            subtitleSidecarSHA256: hexDigest(subtitleData),
            subtitleSidecarByteSize: subtitleData.count,
            subtitleRecordCount: sortedSubtitles.count,
            clipSidecarSHA256: hexDigest(clipData),
            clipSidecarByteSize: clipData.count,
            clipRecordCount: sortedClips.count,
            timelineFillerState: timelineFillerState.isEmpty
                ? nil
                : timelineFillerState
        )
        guard let manifestData = try? sortedJSONEncoder.encode(manifest) else {
            return false
        }

        let subtitleURL = subtitleSidecarURL(projectURL: projectURL)
        let clipURL = clipSidecarURL(projectURL: projectURL)
        let manifestURL = manifestURL(projectURL: projectURL)
        let directory = subtitleURL.deletingLastPathComponent()
        let token = UUID().uuidString
        let subtitleTempURL = directory.appendingPathComponent("\(subtitleSidecarFilename).tmp-\(token)")
        let clipTempURL = directory.appendingPathComponent("\(clipSidecarFilename).tmp-\(token)")
        let manifestTempURL = directory.appendingPathComponent("\(manifestFilename).tmp-\(token)")

        do {
            try fileManager.createDirectory(at: directory, withIntermediateDirectories: true)

            // Stage + readback + size + hash + decode + re-validate EVERY file
            // before the live assets are touched. A pre-commit failure here leaves
            // the previous good generation completely intact.
            try stageAndVerify(
                data: subtitleData,
                to: subtitleTempURL,
                expectedSHA: manifest.subtitleSidecarSHA256,
                fileManager: fileManager
            ) { readback in
                guard let decoded = try? JSONDecoder().decode(SubtitleSidecar.self, from: readback) else {
                    return false
                }
                return decoded == subtitleSidecar && validate(subtitleRecords: decoded.records)
            }
            try stageAndVerify(
                data: clipData,
                to: clipTempURL,
                expectedSHA: manifest.clipSidecarSHA256,
                fileManager: fileManager
            ) { readback in
                guard let decoded = try? JSONDecoder().decode(ClipSidecar.self, from: readback) else {
                    return false
                }
                return decoded == clipSidecar && validate(clipRecords: decoded.records)
            }
            try stageAndVerify(
                data: manifestData,
                to: manifestTempURL,
                expectedSHA: hexDigest(manifestData),
                fileManager: fileManager
            ) { readback in
                (try? JSONDecoder().decode(Manifest.self, from: readback)) == manifest
            }

            // Commit the two payloads first, then the manifest LAST.
            try atomicallyReplace(at: subtitleURL, with: subtitleTempURL, fileManager: fileManager)
            do {
                try atomicallyReplace(at: clipURL, with: clipTempURL, fileManager: fileManager)
                try atomicallyReplace(at: manifestURL, with: manifestTempURL, fileManager: fileManager)
            } catch {
                // A torn commit must never leave a manifest that outruns its
                // payloads. Drop the manifest so restore fails closed (miss) and
                // the next explicit Save regenerates a consistent triple.
                try? fileManager.removeItem(at: manifestURL)
                try? fileManager.removeItem(at: clipTempURL)
                try? fileManager.removeItem(at: manifestTempURL)
                return false
            }
            return true
        } catch {
            try? fileManager.removeItem(at: subtitleTempURL)
            try? fileManager.removeItem(at: clipTempURL)
            try? fileManager.removeItem(at: manifestTempURL)
            return false
        }
    }

    // MARK: - Restore

    /// Reads the bundled frame sidecars, failing closed on any missing / corrupt /
    /// cross-generation / hash / project-identity mismatch, or on a canonical
    /// FCPXML/SRT that changed since the save (the canonical documents remain the
    /// authority). `expectedProjectIdentity` is the current project filename;
    /// `canonicalFCPXMLData` / `canonicalSRTData` are the current canonical bytes.
    static func restore(
        projectURL: URL,
        expectedProjectIdentity: String,
        canonicalFCPXMLData: Data,
        canonicalSRTData: Data,
        fileManager: FileManager = .default
    ) -> RestoreOutcome {
        let manifestURL = manifestURL(projectURL: projectURL)
        guard let manifestData = try? Data(contentsOf: manifestURL) else {
            return .miss(reason: "manifest_missing")
        }
        guard let manifest = try? JSONDecoder().decode(Manifest.self, from: manifestData) else {
            return .miss(reason: "manifest_corrupt")
        }
        guard [schema, legacySchema].contains(manifest.schema),
              manifest.subtitleRole == subtitleRole,
              manifest.clipRole == clipRole else {
            return .miss(reason: "schema_mismatch")
        }
        guard !expectedProjectIdentity.isEmpty,
              manifest.projectIdentity == expectedProjectIdentity else {
            return .miss(reason: "project_identity_mismatch")
        }
        // Canonical authority gate: the sidecars are only trusted while the exact
        // canonical FCPXML + SRT they were derived from are still on disk.
        guard manifest.canonicalFCPXMLByteSize == canonicalFCPXMLData.count,
              manifest.canonicalFCPXMLSHA256 == hexDigest(canonicalFCPXMLData) else {
            return .miss(reason: "canonical_fcpxml_mismatch")
        }
        guard manifest.canonicalSRTByteSize == canonicalSRTData.count,
              manifest.canonicalSRTSHA256 == hexDigest(canonicalSRTData) else {
            return .miss(reason: "canonical_srt_mismatch")
        }

        guard let subtitleData = try? Data(contentsOf: subtitleSidecarURL(projectURL: projectURL)) else {
            return .miss(reason: "subtitle_payload_missing")
        }
        guard subtitleData.count == manifest.subtitleSidecarByteSize,
              hexDigest(subtitleData) == manifest.subtitleSidecarSHA256 else {
            return .miss(reason: "subtitle_hash_mismatch")
        }
        guard let subtitleSidecar = try? JSONDecoder().decode(SubtitleSidecar.self, from: subtitleData) else {
            return .miss(reason: "subtitle_payload_corrupt")
        }
        guard let clipData = try? Data(contentsOf: clipSidecarURL(projectURL: projectURL)) else {
            return .miss(reason: "clip_payload_missing")
        }
        guard clipData.count == manifest.clipSidecarByteSize,
              hexDigest(clipData) == manifest.clipSidecarSHA256 else {
            return .miss(reason: "clip_hash_mismatch")
        }
        guard let clipSidecar = try? JSONDecoder().decode(ClipSidecar.self, from: clipData) else {
            return .miss(reason: "clip_payload_corrupt")
        }

        // Both sidecars must belong to the SAME save as the manifest — a partial
        // write that refreshed one payload but not the other fails closed.
        guard subtitleSidecar.schema == manifest.schema,
              subtitleSidecar.role == subtitleRole,
              subtitleSidecar.projectIdentity == manifest.projectIdentity,
              subtitleSidecar.saveGeneration == manifest.saveGeneration,
              subtitleSidecar.records.count == manifest.subtitleRecordCount,
              clipSidecar.schema == manifest.schema,
              clipSidecar.role == clipRole,
              clipSidecar.projectIdentity == manifest.projectIdentity,
              clipSidecar.saveGeneration == manifest.saveGeneration,
              clipSidecar.records.count == manifest.clipRecordCount else {
            return .miss(reason: "cross_generation")
        }
        guard validate(
            subtitleRecords: subtitleSidecar.records,
            allowsNegativeStart: manifest.schema == schema
        ) else {
            return .miss(reason: "subtitle_semantic_invalid")
        }
        guard validate(clipRecords: clipSidecar.records) else {
            return .miss(reason: "clip_semantic_invalid")
        }

        return .restored(
            Hydrated(
                manifest: manifest,
                subtitles: subtitleSidecar.records,
                clips: clipSidecar.records
            )
        )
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

    // MARK: - Primitives

    private static func stageAndVerify(
        data: Data,
        to stagedURL: URL,
        expectedSHA: String,
        fileManager: FileManager,
        semanticCheck: (Data) -> Bool
    ) throws {
        try data.write(to: stagedURL)
        let readback = try Data(contentsOf: stagedURL)
        guard readback.count == data.count,
              hexDigest(readback) == expectedSHA,
              semanticCheck(readback) else {
            try? fileManager.removeItem(at: stagedURL)
            throw CocoaError(.fileWriteUnknown)
        }
    }

    private static func atomicallyReplace(
        at destinationURL: URL,
        with stagedURL: URL,
        fileManager: FileManager
    ) throws {
        if fileManager.fileExists(atPath: destinationURL.path) {
            _ = try fileManager.replaceItemAt(destinationURL, withItemAt: stagedURL)
        } else {
            try fileManager.moveItem(at: stagedURL, to: destinationURL)
        }
    }

    private static func hexDigest(_ data: Data) -> String {
        SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }

    private static var sortedJSONEncoder: JSONEncoder {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        return encoder
    }
}
