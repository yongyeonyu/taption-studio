import CryptoKit
import Foundation

/// Owner instruction (2026-07-25): 화자인식한 내용과 학습한 내용은 프로젝트 폴더
/// 안에 저장 — speaker recognition results and learned voice data live inside
/// the `.taptionproj` bundle, so reopening a project restores them without
/// re-running recognition and without reaching into app-global state.
///
/// Two responsibilities:
///
/// 1. **Recognition sidecar** — `speaker-recognition.json` +
///    `speaker-recognition.manifest.json` in `<project>.assets/`, following the
///    project sidecar contract (`AISSProjectTimelineFrameSidecarStore`):
///    temp-staged writes with readback, payload committed FIRST and manifest
///    LAST, monotonic save generation, and a fail-closed restore that verifies
///    schema, project identity, byte size and SHA-256 before trusting a byte.
///    Each record pairs one diarization assignment to a subtitle by **UUID plus
///    half-open timeline frame range plus text SHA-256**, so hydration can
///    re-attach speakers by identity when UUIDs survived (project bundle) or by
///    frame-range + text when they did not (plain SRT re-parse), and a record
///    that matches neither simply does not pair — timing, text and row count
///    are never touched (the same contract as the assembler).
///
/// 2. **Project-scoped voice profiles** — the existing
///    `SpeakerVoiceProfileStore` (atomic JSON, schema/feature-layout versioned)
///    pointed inside the project assets directory: `<project>.assets/Speakers/
///    voice-profiles.json`. Project profiles outrank the app-global library;
///    the global library is copied in once when a project has no profiles yet.
nonisolated enum SpeakerDiarizationProjectAssetStore {
    static let sidecarFilename = "speaker-recognition.json"
    static let manifestFilename = "speaker-recognition.manifest.json"
    /// v2 adds the run's confidence grade and the measured co-speaker set.
    /// Owner decision (2026-08-05): no backward compatibility is required — a
    /// project written by an older build simply has no diarization section, and
    /// `restore` already fails closed on a schema it does not recognize.
    static let schema = "taption.project.speaker_recognition.v2"
    static let voiceProfileDirectoryName = "Speakers"

    /// Bounds decode allocation for a corrupt payload. Far above any real
    /// subtitle document.
    static let maximumRecordCount = 200_000

    // MARK: - Records

    /// One diarization assignment, bound to its subtitle three ways so restore
    /// pairing is exact-or-nothing.
    struct AssignmentRecord: Codable, Equatable, Sendable {
        let subtitleID: String
        let speakerID: String
        let startFrame: Int
        let endFrame: Int
        let textSHA256: String
        /// Per-line attribution for a caption already written as a two-line
        /// dialogue; `nil` for plain rows.
        let speakerLineAssignments: [String?]?

        enum CodingKeys: String, CodingKey {
            case subtitleID = "subtitle_id"
            case speakerID = "speaker_id"
            case startFrame = "start_frame"
            case endFrame = "end_frame"
            case textSHA256 = "text_sha256"
            case speakerLineAssignments = "speaker_line_assignments"
        }
    }

    struct Sidecar: Codable, Equatable, Sendable {
        let schema: String
        let projectIdentity: String
        let saveGeneration: Int
        let engine: String
        let featureLayoutVersion: Int
        let fpsNumerator: Int
        let fpsDenominator: Int
        let speakerCount: Int
        let clusterScore: Double
        let clusterScoreByCount: [String: Double]
        let analyzedSegmentCount: Int
        let analyzedWindowCount: Int
        let speechWindowCount: Int
        let reidentifiedSpeakerCount: Int
        /// `confident` / `provisional` / `indeterminate` for the run that wrote
        /// these records, so reopening a project can tell a graded result from a
        /// guess without re-deriving it from the score.
        let separationConfidence: String
        let selectedClusterCount: Int
        let minorityWindowShare: Double
        /// Whole-second epoch so encode → readback → decode equality is exact.
        let createdAtEpochSeconds: Int
        let records: [AssignmentRecord]

        /// Rows this run attributed. A later run treats them as *machine*
        /// attribution: it overwrites them and refuses to let them anchor its
        /// own slot numbering, which is what makes a re-run a replacement
        /// instead of a merge.
        var assignedSubtitleIDs: Set<UUID> {
            Set(records.compactMap { UUID(uuidString: $0.subtitleID) })
        }

        enum CodingKeys: String, CodingKey {
            case schema
            case projectIdentity = "project_identity"
            case saveGeneration = "save_generation"
            case engine
            case featureLayoutVersion = "feature_layout_version"
            case fpsNumerator = "fps_numerator"
            case fpsDenominator = "fps_denominator"
            case speakerCount = "speaker_count"
            case clusterScore = "cluster_score"
            case clusterScoreByCount = "cluster_score_by_count"
            case analyzedSegmentCount = "analyzed_segment_count"
            case analyzedWindowCount = "analyzed_window_count"
            case speechWindowCount = "speech_window_count"
            case reidentifiedSpeakerCount = "reidentified_speaker_count"
            case separationConfidence = "separation_confidence"
            case selectedClusterCount = "selected_cluster_count"
            case minorityWindowShare = "minority_window_share"
            case createdAtEpochSeconds = "created_at_epoch_seconds"
            case records
        }
    }

    /// Committed LAST: a reader validating manifest → payload can never trust
    /// a manifest that outruns its payload bytes.
    struct Manifest: Codable, Equatable, Sendable {
        let schema: String
        let projectIdentity: String
        let saveGeneration: Int
        let sidecarSHA256: String
        let sidecarByteSize: Int
        let recordCount: Int

        enum CodingKeys: String, CodingKey {
            case schema
            case projectIdentity = "project_identity"
            case saveGeneration = "save_generation"
            case sidecarSHA256 = "sidecar_sha256"
            case sidecarByteSize = "sidecar_byte_size"
            case recordCount = "record_count"
        }
    }

    enum RestoreOutcome: Equatable, Sendable {
        case restored(Sidecar)
        case miss(reason: String)
    }

    // MARK: - URLs

    static func assetsDirectoryURL(projectURL: URL) -> URL {
        TaptionFCPXMLProjectWriter.assetsDirectoryURL(for: projectURL)
    }

    static func sidecarURL(projectURL: URL) -> URL {
        assetsDirectoryURL(projectURL: projectURL).appendingPathComponent(sidecarFilename)
    }

    static func manifestURL(projectURL: URL) -> URL {
        assetsDirectoryURL(projectURL: projectURL).appendingPathComponent(manifestFilename)
    }

    /// Project-scoped remembered voices: `<project>.assets/Speakers/`.
    static func voiceProfileStore(projectURL: URL) -> SpeakerVoiceProfileStore {
        SpeakerVoiceProfileStore(
            baseDirectoryURL: assetsDirectoryURL(projectURL: projectURL)
                .appendingPathComponent(voiceProfileDirectoryName, isDirectory: true)
        )
    }

    // MARK: - Monotonic save generation

    static func nextSaveGeneration(projectURL: URL) -> Int {
        guard let data = try? Data(contentsOf: manifestURL(projectURL: projectURL)),
              let manifest = try? JSONDecoder().decode(Manifest.self, from: data),
              manifest.saveGeneration >= 0 else {
            return 1
        }
        return manifest.saveGeneration + 1
    }

    // MARK: - Save

    /// Stages, verifies (readback + size + SHA-256 + decode equality) and
    /// commits payload-then-manifest. A pre-commit failure leaves the previous
    /// generation fully intact; a torn commit removes the manifest so restore
    /// fails closed.
    @discardableResult
    static func save(
        sidecar: Sidecar,
        projectURL: URL,
        fileManager: FileManager = .default
    ) -> Bool {
        guard sidecar.schema == schema,
              !sidecar.projectIdentity.isEmpty,
              sidecar.saveGeneration >= 1,
              sidecar.records.count <= maximumRecordCount,
              validate(records: sidecar.records) else {
            return false
        }
        guard let sidecarData = try? sortedJSONEncoder.encode(sidecar) else {
            return false
        }
        let manifest = Manifest(
            schema: schema,
            projectIdentity: sidecar.projectIdentity,
            saveGeneration: sidecar.saveGeneration,
            sidecarSHA256: hexDigest(sidecarData),
            sidecarByteSize: sidecarData.count,
            recordCount: sidecar.records.count
        )
        guard let manifestData = try? sortedJSONEncoder.encode(manifest) else {
            return false
        }

        let sidecarURL = sidecarURL(projectURL: projectURL)
        let manifestURL = manifestURL(projectURL: projectURL)
        let directory = sidecarURL.deletingLastPathComponent()
        let token = UUID().uuidString
        let sidecarTempURL = directory.appendingPathComponent("\(sidecarFilename).tmp-\(token)")
        let manifestTempURL = directory.appendingPathComponent("\(manifestFilename).tmp-\(token)")

        do {
            try fileManager.createDirectory(at: directory, withIntermediateDirectories: true)
            try stageAndVerify(
                data: sidecarData,
                to: sidecarTempURL,
                expectedSHA: manifest.sidecarSHA256,
                fileManager: fileManager
            ) { readback in
                (try? sidecarJSONDecoder.decode(Sidecar.self, from: readback)) == sidecar
            }
            try stageAndVerify(
                data: manifestData,
                to: manifestTempURL,
                expectedSHA: hexDigest(manifestData),
                fileManager: fileManager
            ) { readback in
                (try? JSONDecoder().decode(Manifest.self, from: readback)) == manifest
            }
            try atomicallyReplace(at: sidecarURL, with: sidecarTempURL, fileManager: fileManager)
            do {
                try atomicallyReplace(at: manifestURL, with: manifestTempURL, fileManager: fileManager)
            } catch {
                try? fileManager.removeItem(at: manifestURL)
                try? fileManager.removeItem(at: manifestTempURL)
                return false
            }
            return true
        } catch {
            try? fileManager.removeItem(at: sidecarTempURL)
            try? fileManager.removeItem(at: manifestTempURL)
            return false
        }
    }

    // MARK: - Restore

    static func restore(
        projectURL: URL,
        expectedProjectIdentity: String,
        fileManager: FileManager = .default
    ) -> RestoreOutcome {
        guard let manifestData = try? Data(contentsOf: manifestURL(projectURL: projectURL)) else {
            return .miss(reason: "manifest_missing")
        }
        guard let manifest = try? JSONDecoder().decode(Manifest.self, from: manifestData) else {
            return .miss(reason: "manifest_corrupt")
        }
        guard manifest.schema == schema else {
            return .miss(reason: "schema_mismatch")
        }
        guard !expectedProjectIdentity.isEmpty,
              manifest.projectIdentity == expectedProjectIdentity else {
            return .miss(reason: "project_identity_mismatch")
        }
        guard let sidecarData = try? Data(contentsOf: sidecarURL(projectURL: projectURL)) else {
            return .miss(reason: "payload_missing")
        }
        guard sidecarData.count == manifest.sidecarByteSize,
              hexDigest(sidecarData) == manifest.sidecarSHA256 else {
            return .miss(reason: "payload_hash_mismatch")
        }
        guard let sidecar = try? sidecarJSONDecoder.decode(Sidecar.self, from: sidecarData) else {
            return .miss(reason: "payload_corrupt")
        }
        guard sidecar.schema == schema,
              sidecar.projectIdentity == manifest.projectIdentity,
              sidecar.saveGeneration == manifest.saveGeneration,
              sidecar.records.count == manifest.recordCount else {
            return .miss(reason: "cross_generation")
        }
        guard validate(records: sidecar.records) else {
            return .miss(reason: "semantic_invalid")
        }
        return .restored(sidecar)
    }

    // MARK: - Building records

    static func textDigest(_ text: String) -> String {
        hexDigest(Data(text.utf8))
    }

    /// Assignment records for one completed run, bound to the rows the
    /// assembler actually attributed. Rows without an assignment (gap rows,
    /// rows the run never analyzed) produce no record.
    static func assignmentRecords(
        subtitles: [SubtitleSegment],
        fps: Double
    ) -> [AssignmentRecord] {
        let normalizedFPS = FrameClockSync.normalizeFPS(fps)
        return subtitles.compactMap { segment in
            guard !segment.isGap else { return nil }
            let lineAssignments = segment.speakerLineAssignments
            guard let speaker = SpeakerPresentation.normalizedID(segment.speaker)
                ?? lineAssignments?.compactMap({ SpeakerPresentation.normalizedID($0) }).first
            else {
                return nil
            }
            // `segmentFrameRange` already returns the end boundary frame with a
            // minimum one-frame width, so `upperBound` IS the half-open end.
            let range = FrameClockSync.segmentFrameRange(for: segment, fps: normalizedFPS)
            return AssignmentRecord(
                subtitleID: segment.id.uuidString,
                speakerID: speaker,
                startFrame: range.lowerBound,
                endFrame: range.upperBound,
                textSHA256: textDigest(segment.text),
                speakerLineAssignments: lineAssignments
            )
        }
    }

    // MARK: - Validation

    static func validate(records: [AssignmentRecord]) -> Bool {
        guard records.count <= maximumRecordCount else { return false }
        var seenIDs = Set<String>()
        seenIDs.reserveCapacity(records.count)
        for record in records {
            guard !record.subtitleID.isEmpty,
                  SpeakerPresentation.normalizedID(record.speakerID) == record.speakerID,
                  record.startFrame >= 0,
                  record.endFrame > record.startFrame,
                  !record.textSHA256.isEmpty,
                  seenIDs.insert(record.subtitleID).inserted else {
                return false
            }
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

    private static var sidecarJSONDecoder: JSONDecoder {
        JSONDecoder()
    }
}
