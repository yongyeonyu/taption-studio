import CryptoKit
import Foundation

#if DEBUG

/// Unified run store for beta device test artifacts (KPD-151 slice 2).
///
/// Every beta device test run keeps writing to its cache-domain directory
/// (`Library/Caches/TaptionBetaDeviceTest/<RUN_ID>/`) exactly as before — the
/// Mac-side scripts consume that layout unchanged. In addition, the runner
/// mirrors the run's artifacts into a stable, user-domain, pull-friendly
/// store so logs can be retrieved without owner intervention:
///
///   Documents/TaptionTests/Runs/<run_id>/            mirrored artifacts
///   Documents/TaptionTests/Runs/<run_id>/run.json    manifest (see `Manifest`)
///   Documents/TaptionTests/index.jsonl               one line per run
///
/// A minimal `run.json` is written at run start (outcome `aborted`, reason
/// `run_did_not_finish`) and overwritten at run end, so a crashed or killed
/// run still leaves an honest manifest behind. Manifest file entries carry an
/// md5 hex digest of the mirrored bytes, computed exactly like the KPD-149
/// integrity gate in `Scripts/analyze_beta_device_test.py`
/// (`hashlib.md5(file_bytes).hexdigest()`), so a puller can verify artifact
/// integrity against the manifest.
///
/// This type is the pure core: manifest construction, md5, outcome mapping,
/// mirror planning, and index-line encoding all take injected inputs and never
/// touch `FileManager`. `BetaDeviceTestRunStoreIO` below does the filesystem
/// work and reports failures instead of throwing or crashing.
nonisolated enum BetaDeviceTestRunStore {
    static let schemaVersion = 1
    static let manifestFilename = "run.json"
    /// Default cache run-directory name used when no RUN_ID was provided
    /// (see `BetaDeviceTestConfiguration.testDirectory`). Runs landing there
    /// get a timestamp-suffixed run_id so repeated default runs never
    /// overwrite each other in the Documents store.
    static let genericRunDirectoryName = "test"
    /// Files above this size are recorded as skipped instead of mirrored so
    /// staged input videos or large transcode outputs cannot bloat the
    /// user-domain Documents store. Skips are always listed in the manifest.
    static let maximumMirroredFileBytes = 64 * 1024 * 1024

    /// Build/session identity stamped into every manifest (DEX-154 #7):
    /// `commitSHA`/`buildTag` come from `BuildInfo`, and
    /// `automationSessionID` reuses `AutomationLogger.automationSessionID` —
    /// the per-process session UUID already stamped on every Automation JSONL
    /// and proof-log row — so a pulled manifest can be joined to its rows.
    struct RunIdentity: Equatable, Sendable {
        let appVersion: String
        let appBuild: String
        let commitSHA: String
        let buildTag: String
        let automationSessionID: String
    }

    /// Lifecycle outcome of a run, derived from the proof log's terminal
    /// events. This deliberately reports the run *lifecycle* — whether the
    /// runner reached a terminal event — not the analyzer's PASS/FAIL
    /// verdict; assertion rows with `status: failed` do not change it.
    struct Outcome: Codable, Equatable, Sendable {
        let status: Status
        let reason: String?

        enum Status: String, Codable, Equatable, Sendable {
            case completed
            case failed
            case aborted
        }
    }

    struct FileEntry: Codable, Equatable, Sendable {
        /// Path relative to the run directory.
        let path: String
        let bytes: Int
        /// md5 hex digest of the mirrored file's bytes (KPD-149 compatible).
        let md5: String
    }

    struct SkippedFileEntry: Codable, Equatable, Sendable {
        let path: String
        let bytes: Int
        /// snake_case token: `input_media_excluded`, `over_mirror_size_cap`,
        /// or `copy_failed`.
        let reason: String
    }

    struct Manifest: Codable, Equatable, Sendable {
        let schemaVersion: Int
        let runID: String
        let plan: String
        let startedAt: String
        let endedAt: String?
        let appVersion: String
        let appBuild: String
        let commitSHA: String
        let buildTag: String
        let automationSessionID: String
        let outcome: Outcome
        let files: [FileEntry]
        let skippedFiles: [SkippedFileEntry]

        enum CodingKeys: String, CodingKey {
            case schemaVersion = "schema_version"
            case runID = "run_id"
            case plan
            case startedAt = "started_at"
            case endedAt = "ended_at"
            case appVersion = "app_version"
            case appBuild = "app_build"
            case commitSHA = "commit_sha"
            case buildTag = "build_tag"
            case automationSessionID = "automation_session_id"
            case outcome
            case files
            case skippedFiles = "skipped_files"
        }
    }

    /// One `index.jsonl` line — enough for a puller to list runs without
    /// walking `Runs/`.
    struct IndexEntry: Codable, Equatable, Sendable {
        let runID: String
        let plan: String
        let startedAt: String
        let endedAt: String
        let outcome: String
        let artifactCount: Int

        enum CodingKeys: String, CodingKey {
            case runID = "run_id"
            case plan
            case startedAt = "started_at"
            case endedAt = "ended_at"
            case outcome
            case artifactCount = "artifact_count"
        }
    }

    struct CandidateFile: Equatable, Sendable {
        /// Path relative to the source run directory.
        let relativePath: String
        let bytes: Int
    }

    struct MirrorPlan: Equatable, Sendable {
        let copies: [CandidateFile]
        let skipped: [SkippedFileEntry]
    }

    // MARK: - md5

    /// md5 hex digest matching `hashlib.md5(data).hexdigest()` in
    /// `Scripts/analyze_beta_device_test.py` (KPD-149 integrity gate).
    static func md5Hex(of data: Data) -> String {
        Insecure.MD5.hash(data: data)
            .map { String(format: "%02x", $0) }
            .joined()
    }

    // MARK: - Run ID

    /// The Documents-store run_id for a run whose cache directory is named
    /// `testDirectoryName`. Script and file-channel runs already embed a
    /// unique RUN_ID in the directory name and keep it verbatim; the generic
    /// default directory (`test`) gets a UTC timestamp suffix so repeated
    /// default runs never collide in the store.
    static func runID(testDirectoryName: String, startedAt: Date) -> String {
        let trimmed = testDirectoryName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, trimmed != genericRunDirectoryName else {
            return "\(genericRunDirectoryName)-\(compactUTCTimestamp(from: startedAt))"
        }
        return trimmed
    }

    // MARK: - Timestamps

    /// Compact UTC stamp matching the `RUN_ID` default in
    /// `Scripts/run_beta_device_test.sh` (`date -u +%Y%m%dT%H%M%SZ`).
    static func compactUTCTimestamp(from date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(secondsFromGMT: 0)
        formatter.dateFormat = "yyyyMMdd'T'HHmmss'Z'"
        return formatter.string(from: date)
    }

    /// ISO8601 with fractional seconds, matching
    /// `AutomationLogger.timestampString(from:)`.
    static func iso8601Timestamp(from date: Date) -> String {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return formatter.string(from: date)
    }

    // MARK: - Outcome mapping

    /// Derives the lifecycle outcome from the proof log's JSONL bytes.
    /// Malformed lines are ignored; any `beta_device_test_failed` event wins
    /// over `beta_device_test_completed`; neither present means the run never
    /// reached a terminal event (crash, kill, relaunch plan) → `aborted`.
    static func outcome(fromProofLogData data: Data?) -> Outcome {
        guard let data, !data.isEmpty else {
            return Outcome(status: .aborted, reason: "proof_log_missing_or_empty")
        }
        var sawCompleted = false
        var sawFailed = false
        var lastFailedStage: String?
        let text = String(decoding: data, as: UTF8.self)
        for line in text.split(separator: "\n", omittingEmptySubsequences: true) {
            guard let object = try? JSONSerialization.jsonObject(with: Data(line.utf8)),
                  let record = object as? [String: Any],
                  let event = record["event"] as? String else {
                continue
            }
            switch event {
            case "beta_device_test_completed":
                sawCompleted = true
            case "beta_device_test_failed":
                sawFailed = true
                if let stage = record["stage"] as? String, !stage.isEmpty {
                    lastFailedStage = stage
                }
            default:
                break
            }
        }
        if sawFailed {
            let reason = lastFailedStage.map { "failed_stage_\($0)" }
                ?? "beta_device_test_failed_event"
            return Outcome(status: .failed, reason: reason)
        }
        if sawCompleted {
            return Outcome(status: .completed, reason: nil)
        }
        return Outcome(status: .aborted, reason: "no_terminal_event")
    }

    // MARK: - Mirror plan

    /// Decides which source files get mirrored into the Documents store. The
    /// staged input media (pushed by the Mac script, preserved across runs)
    /// and oversized files are skipped — with the skip recorded — so the
    /// store holds evidence, not gigabytes of input video. Output is sorted
    /// by relative path for deterministic manifests.
    static func mirrorPlan(
        candidates: [CandidateFile],
        inputMediaFilename: String?,
        maximumFileBytes: Int = maximumMirroredFileBytes
    ) -> MirrorPlan {
        var copies: [CandidateFile] = []
        var skipped: [SkippedFileEntry] = []
        for candidate in candidates.sorted(by: { $0.relativePath < $1.relativePath }) {
            let filename = (candidate.relativePath as NSString).lastPathComponent
            if let inputMediaFilename, filename == inputMediaFilename {
                skipped.append(SkippedFileEntry(
                    path: candidate.relativePath,
                    bytes: candidate.bytes,
                    reason: "input_media_excluded"
                ))
            } else if candidate.bytes > maximumFileBytes {
                skipped.append(SkippedFileEntry(
                    path: candidate.relativePath,
                    bytes: candidate.bytes,
                    reason: "over_mirror_size_cap"
                ))
            } else {
                copies.append(candidate)
            }
        }
        return MirrorPlan(copies: copies, skipped: skipped)
    }

    // MARK: - Manifests

    /// Minimal manifest written at run start and overwritten at run end. If
    /// the app dies mid-run this is what a puller finds: outcome `aborted`,
    /// reason `run_did_not_finish`, no `ended_at`, no files.
    static func startManifest(
        runID: String,
        plan: String,
        startedAt: Date,
        identity: RunIdentity
    ) -> Manifest {
        Manifest(
            schemaVersion: schemaVersion,
            runID: runID,
            plan: plan,
            startedAt: iso8601Timestamp(from: startedAt),
            endedAt: nil,
            appVersion: identity.appVersion,
            appBuild: identity.appBuild,
            commitSHA: identity.commitSHA,
            buildTag: identity.buildTag,
            automationSessionID: identity.automationSessionID,
            outcome: Outcome(status: .aborted, reason: "run_did_not_finish"),
            files: [],
            skippedFiles: []
        )
    }

    static func finalManifest(
        runID: String,
        plan: String,
        startedAt: Date,
        endedAt: Date,
        identity: RunIdentity,
        outcome: Outcome,
        files: [FileEntry],
        skippedFiles: [SkippedFileEntry]
    ) -> Manifest {
        Manifest(
            schemaVersion: schemaVersion,
            runID: runID,
            plan: plan,
            startedAt: iso8601Timestamp(from: startedAt),
            endedAt: iso8601Timestamp(from: endedAt),
            appVersion: identity.appVersion,
            appBuild: identity.appBuild,
            commitSHA: identity.commitSHA,
            buildTag: identity.buildTag,
            automationSessionID: identity.automationSessionID,
            outcome: outcome,
            files: files,
            skippedFiles: skippedFiles
        )
    }

    static func encodeManifest(_ manifest: Manifest) throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .prettyPrinted]
        return try encoder.encode(manifest)
    }

    // MARK: - Index line

    static func indexEntry(for manifest: Manifest) -> IndexEntry {
        IndexEntry(
            runID: manifest.runID,
            plan: manifest.plan,
            startedAt: manifest.startedAt,
            endedAt: manifest.endedAt ?? "",
            outcome: manifest.outcome.status.rawValue,
            artifactCount: manifest.files.count
        )
    }

    /// One newline-terminated JSONL line for `Documents/TaptionTests/index.jsonl`.
    static func indexLineData(for manifest: Manifest) throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        var data = try encoder.encode(indexEntry(for: manifest))
        data.append(0x0A)
        return data
    }
}

/// Thin FileManager wrapper around the unified run store. All decision logic
/// lives in `BetaDeviceTestRunStore`; this type lists, copies, hashes, and
/// appends. Nothing here throws outward or crashes: every operation reports
/// its failures in the returned report so the runner can log an honest
/// diagnostics row (a full disk must never take the app or the cache-domain
/// evidence down with it).
nonisolated struct BetaDeviceTestRunStoreIO {
    struct StartReport: Equatable, Sendable {
        let manifestURL: URL
        /// nil on success.
        let errorDetail: String?
    }

    struct FinalizeReport: Equatable, Sendable {
        let runID: String
        let runDirectoryURL: URL
        let outcome: BetaDeviceTestRunStore.Outcome
        let copiedFileCount: Int
        let skippedFileCount: Int
        let manifestWritten: Bool
        let indexAppended: Bool
        let errorDetails: [String]

        var succeeded: Bool {
            manifestWritten && indexAppended && errorDetails.isEmpty
        }
    }

    let fileManager: FileManager
    let documentsDirectory: URL

    init(fileManager: FileManager = .default, documentsDirectory: URL? = nil) {
        self.fileManager = fileManager
        self.documentsDirectory = documentsDirectory
            ?? fileManager.urls(for: .documentDirectory, in: .userDomainMask).first
            ?? fileManager.temporaryDirectory
    }

    var taptionTestsDirectoryURL: URL {
        documentsDirectory.appendingPathComponent("TaptionTests", isDirectory: true)
    }

    var runsDirectoryURL: URL {
        taptionTestsDirectoryURL.appendingPathComponent("Runs", isDirectory: true)
    }

    var indexFileURL: URL {
        taptionTestsDirectoryURL.appendingPathComponent("index.jsonl", isDirectory: false)
    }

    func runDirectoryURL(runID: String) -> URL {
        runsDirectoryURL.appendingPathComponent(runID, isDirectory: true)
    }

    func manifestURL(runID: String) -> URL {
        runDirectoryURL(runID: runID).appendingPathComponent(
            BetaDeviceTestRunStore.manifestFilename,
            isDirectory: false
        )
    }

    /// Writes the run-start manifest, replacing any leftover run directory
    /// with the same run_id so stale artifacts from an earlier run can never
    /// masquerade as this run's evidence.
    func writeStartManifest(_ manifest: BetaDeviceTestRunStore.Manifest) -> StartReport {
        let runDirectory = runDirectoryURL(runID: manifest.runID)
        let manifestURL = manifestURL(runID: manifest.runID)
        do {
            if fileManager.fileExists(atPath: runDirectory.path) {
                try fileManager.removeItem(at: runDirectory)
            }
            try fileManager.createDirectory(at: runDirectory, withIntermediateDirectories: true)
            let data = try BetaDeviceTestRunStore.encodeManifest(manifest)
            try data.write(to: manifestURL, options: .atomic)
            return StartReport(manifestURL: manifestURL, errorDetail: nil)
        } catch {
            return StartReport(manifestURL: manifestURL, errorDetail: error.localizedDescription)
        }
    }

    /// Mirrors the cache run directory into the Documents store, writes the
    /// final manifest, and appends the index line. The cache directory is
    /// only read — the Mac-side scripts keep consuming it unchanged. md5 and
    /// byte counts are computed from the *mirrored* bytes, i.e. exactly what
    /// a puller will fetch and what the KPD-149 gate will hash.
    func finalizeRun(
        runID: String,
        plan: String,
        startedAt: Date,
        endedAt: Date,
        identity: BetaDeviceTestRunStore.RunIdentity,
        sourceDirectory: URL,
        proofLogFilename: String,
        inputMediaFilename: String?,
        maximumMirroredFileBytes: Int = BetaDeviceTestRunStore.maximumMirroredFileBytes
    ) -> FinalizeReport {
        var errorDetails: [String] = []
        let runDirectory = runDirectoryURL(runID: runID)

        let proofLogData = try? Data(
            contentsOf: sourceDirectory.appendingPathComponent(proofLogFilename, isDirectory: false)
        )
        let outcome = BetaDeviceTestRunStore.outcome(fromProofLogData: proofLogData)

        let listing = candidateFiles(in: sourceDirectory)
        errorDetails.append(contentsOf: listing.errors)
        let mirrorPlan = BetaDeviceTestRunStore.mirrorPlan(
            candidates: listing.candidates,
            inputMediaFilename: inputMediaFilename,
            maximumFileBytes: maximumMirroredFileBytes
        )

        do {
            try fileManager.createDirectory(at: runDirectory, withIntermediateDirectories: true)
        } catch {
            errorDetails.append("run_directory_create_failed: \(error.localizedDescription)")
        }

        var fileEntries: [BetaDeviceTestRunStore.FileEntry] = []
        var skippedFiles = mirrorPlan.skipped
        for copy in mirrorPlan.copies {
            let sourceURL = sourceDirectory.appendingPathComponent(copy.relativePath, isDirectory: false)
            let destinationURL = runDirectory.appendingPathComponent(copy.relativePath, isDirectory: false)
            do {
                try fileManager.createDirectory(
                    at: destinationURL.deletingLastPathComponent(),
                    withIntermediateDirectories: true
                )
                if fileManager.fileExists(atPath: destinationURL.path) {
                    try fileManager.removeItem(at: destinationURL)
                }
                try fileManager.copyItem(at: sourceURL, to: destinationURL)
                let data = try Data(contentsOf: destinationURL)
                fileEntries.append(BetaDeviceTestRunStore.FileEntry(
                    path: copy.relativePath,
                    bytes: data.count,
                    md5: BetaDeviceTestRunStore.md5Hex(of: data)
                ))
            } catch {
                skippedFiles.append(BetaDeviceTestRunStore.SkippedFileEntry(
                    path: copy.relativePath,
                    bytes: copy.bytes,
                    reason: "copy_failed"
                ))
                errorDetails.append("copy_failed \(copy.relativePath): \(error.localizedDescription)")
            }
        }

        let manifest = BetaDeviceTestRunStore.finalManifest(
            runID: runID,
            plan: plan,
            startedAt: startedAt,
            endedAt: endedAt,
            identity: identity,
            outcome: outcome,
            files: fileEntries,
            skippedFiles: skippedFiles
        )
        var manifestWritten = false
        do {
            let data = try BetaDeviceTestRunStore.encodeManifest(manifest)
            try data.write(to: manifestURL(runID: runID), options: .atomic)
            manifestWritten = true
        } catch {
            errorDetails.append("manifest_write_failed: \(error.localizedDescription)")
        }

        var indexAppended = false
        do {
            let line = try BetaDeviceTestRunStore.indexLineData(for: manifest)
            try appendToIndex(line)
            indexAppended = true
        } catch {
            errorDetails.append("index_append_failed: \(error.localizedDescription)")
        }

        return FinalizeReport(
            runID: runID,
            runDirectoryURL: runDirectory,
            outcome: outcome,
            copiedFileCount: fileEntries.count,
            skippedFileCount: skippedFiles.count,
            manifestWritten: manifestWritten,
            indexAppended: indexAppended,
            errorDetails: errorDetails
        )
    }

    /// Recursively lists regular files under the source run directory as
    /// directory-relative candidates (lane subdirectories keep their paths).
    func candidateFiles(
        in sourceDirectory: URL
    ) -> (candidates: [BetaDeviceTestRunStore.CandidateFile], errors: [String]) {
        let sourcePath = sourceDirectory.standardizedFileURL.path
        var isDirectory: ObjCBool = false
        guard fileManager.fileExists(atPath: sourcePath, isDirectory: &isDirectory),
              isDirectory.boolValue else {
            return ([], ["source_directory_missing: \(sourcePath)"])
        }
        guard let enumerator = fileManager.enumerator(
            at: sourceDirectory,
            includingPropertiesForKeys: [.isRegularFileKey, .fileSizeKey]
        ) else {
            return ([], ["source_directory_unreadable: \(sourcePath)"])
        }
        var candidates: [BetaDeviceTestRunStore.CandidateFile] = []
        for case let url as URL in enumerator {
            guard let values = try? url.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey]),
                  values.isRegularFile == true else {
                continue
            }
            let filePath = url.standardizedFileURL.path
            guard filePath.hasPrefix(sourcePath + "/") else { continue }
            candidates.append(BetaDeviceTestRunStore.CandidateFile(
                relativePath: String(filePath.dropFirst(sourcePath.count + 1)),
                bytes: values.fileSize ?? 0
            ))
        }
        return (candidates, [])
    }

    private func appendToIndex(_ line: Data) throws {
        try fileManager.createDirectory(
            at: indexFileURL.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        if fileManager.fileExists(atPath: indexFileURL.path) {
            let handle = try FileHandle(forWritingTo: indexFileURL)
            defer { try? handle.close() }
            try handle.seekToEnd()
            try handle.write(contentsOf: line)
        } else {
            try line.write(to: indexFileURL, options: .atomic)
        }
    }
}
#endif
