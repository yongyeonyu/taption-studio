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
public nonisolated enum BetaDeviceTestRunStore {
    public static let schemaVersion = 1
    public static let manifestFilename = "run.json"
    /// Default cache run-directory name used when no RUN_ID was provided
    /// (see `BetaDeviceTestConfiguration.testDirectory`). Runs landing there
    /// get a timestamp-suffixed run_id so repeated default runs never
    /// overwrite each other in the Documents store.
    public static let genericRunDirectoryName = "test"
    /// Files above this size are recorded as skipped instead of mirrored so
    /// staged input videos or large transcode outputs cannot bloat the
    /// user-domain Documents store. Skips are always listed in the manifest.
    public static let maximumMirroredFileBytes = 64 * 1024 * 1024

    /// Build/session identity stamped into every manifest (DEX-154 #7):
    /// `commitSHA`/`buildTag` come from `BuildInfo`, and
    /// `automationSessionID` reuses `AutomationLogger.automationSessionID` —
    /// the per-process session UUID already stamped on every Automation JSONL
    /// and proof-log row — so a pulled manifest can be joined to its rows.
    public struct RunIdentity: Equatable, Sendable {
        public let appVersion: String
        public let appBuild: String
        public let commitSHA: String
        public let buildTag: String
        public let automationSessionID: String

        public init(
            appVersion: String,
            appBuild: String,
            commitSHA: String,
            buildTag: String,
            automationSessionID: String
        ) {
            self.appVersion = appVersion
            self.appBuild = appBuild
            self.commitSHA = commitSHA
            self.buildTag = buildTag
            self.automationSessionID = automationSessionID
        }
    }

    /// Lifecycle outcome of a run, derived from the proof log's terminal
    /// events. This deliberately reports the run *lifecycle* — whether the
    /// runner reached a terminal event — not the analyzer's PASS/FAIL
    /// verdict; assertion rows with `status: failed` do not change it.
    public struct Outcome: Codable, Equatable, Sendable {
        public let status: Status
        public let reason: String?

        public enum Status: String, Codable, Equatable, Sendable {
            case completed
            case failed
            case aborted
        }

        public init(status: Status, reason: String?) {
            self.status = status
            self.reason = reason
        }
    }

    public struct FileEntry: Codable, Equatable, Sendable {
        /// Path relative to the run directory.
        public let path: String
        public let bytes: Int
        /// md5 hex digest of the mirrored file's bytes (KPD-149 compatible).
        public let md5: String

        public init(path: String, bytes: Int, md5: String) {
            self.path = path
            self.bytes = bytes
            self.md5 = md5
        }
    }

    public struct SkippedFileEntry: Codable, Equatable, Sendable {
        public let path: String
        public let bytes: Int
        /// snake_case token: `input_media_excluded`, `over_mirror_size_cap`,
        /// or `copy_failed`.
        public let reason: String

        public init(path: String, bytes: Int, reason: String) {
            self.path = path
            self.bytes = bytes
            self.reason = reason
        }
    }

    public struct Manifest: Codable, Equatable, Sendable {
        public let schemaVersion: Int
        public let runID: String
        public let plan: String
        public let startedAt: String
        public let endedAt: String?
        public let appVersion: String
        public let appBuild: String
        public let commitSHA: String
        public let buildTag: String
        public let automationSessionID: String
        public let outcome: Outcome
        public let files: [FileEntry]
        public let skippedFiles: [SkippedFileEntry]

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
    public struct IndexEntry: Codable, Equatable, Sendable {
        public let runID: String
        public let plan: String
        public let startedAt: String
        public let endedAt: String
        public let outcome: String
        public let artifactCount: Int

        enum CodingKeys: String, CodingKey {
            case runID = "run_id"
            case plan
            case startedAt = "started_at"
            case endedAt = "ended_at"
            case outcome
            case artifactCount = "artifact_count"
        }
    }

    public struct CandidateFile: Equatable, Sendable {
        /// Path relative to the source run directory.
        public let relativePath: String
        public let bytes: Int

        public init(relativePath: String, bytes: Int) {
            self.relativePath = relativePath
            self.bytes = bytes
        }
    }

    public struct MirrorPlan: Equatable, Sendable {
        public let copies: [CandidateFile]
        public let skipped: [SkippedFileEntry]
    }

    // MARK: - md5

    /// md5 hex digest matching `hashlib.md5(data).hexdigest()` in
    /// `Scripts/analyze_beta_device_test.py` (KPD-149 integrity gate).
    public static func md5Hex(of data: Data) -> String {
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
    public static func runID(testDirectoryName: String, startedAt: Date) -> String {
        let trimmed = testDirectoryName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, trimmed != genericRunDirectoryName else {
            return "\(genericRunDirectoryName)-\(compactUTCTimestamp(from: startedAt))"
        }
        return trimmed
    }

    // MARK: - Timestamps

    /// Compact UTC stamp matching the `RUN_ID` default in
    /// `Scripts/run_beta_device_test.sh` (`date -u +%Y%m%dT%H%M%SZ`).
    public static func compactUTCTimestamp(from date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(secondsFromGMT: 0)
        formatter.dateFormat = "yyyyMMdd'T'HHmmss'Z'"
        return formatter.string(from: date)
    }

    /// ISO8601 with fractional seconds, matching
    /// `AutomationLogger.timestampString(from:)`.
    public static func iso8601Timestamp(from date: Date) -> String {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return formatter.string(from: date)
    }

    // MARK: - Outcome mapping

    /// Terminal `status` field marking an intentional needs-asset skip (e.g. an
    /// AV1 plan when no real AV1 binary is bundled). Treated as non-failing by
    /// `outcome(fromProofLogData:)` so the owner-free `=all` aggregate is not
    /// falsely red on an asset that cannot be produced on-device.
    public static let intentionalSkipStatus = "skipped"

    /// Derives the lifecycle outcome from the proof log's JSONL bytes.
    ///
    /// Malformed lines are ignored. Any `beta_device_test_failed` event wins
    /// over `beta_device_test_completed`; neither present means the run never
    /// reached a terminal event (crash, kill, relaunch plan) → `aborted`.
    ///
    /// DEX-175 defense in depth: a failure can also be encoded *inside* a
    /// `beta_device_test_completed` (or any `beta_device_test_<stage>_completed`)
    /// row via its `status` FIELD being `failed`, an `anomaly_count` > 0, or a
    /// workflow-completed row whose `status` != `ok`. The Mac analyzer
    /// (`Scripts/analyze_beta_device_test.py`) fails such runs with
    /// `completed_status_failed` / `workflow_failure_count_N`; the run.json
    /// outcome MUST agree, so it is NEVER `completed` when the proof terminal
    /// says failed. Reason tokens mirror the analyzer's exact semantics.
    public static func outcome(fromProofLogData data: Data?) -> Outcome {
        guard let data, !data.isEmpty else {
            return Outcome(status: .aborted, reason: "proof_log_missing_or_empty")
        }
        var sawCompleted = false
        var sawFailed = false
        var lastFailedStage: String?
        // Terminal `beta_device_test_completed` status field ("ok" when the run
        // genuinely passed; "failed" or missing when it did not). Last one wins.
        var terminalCompletedStatus: String?
        var terminalCompletedReason: String?
        // Count of workflow `beta_device_test_<stage>_completed` rows (the
        // terminal `beta_device_test_completed` included, matching the analyzer's
        // `workflow_completed` set) whose `status` is present and != "ok".
        var workflowFailureCount = 0
        var maxAnomalyCount = 0
        let text = String(decoding: data, as: UTF8.self)
        for line in text.split(separator: "\n", omittingEmptySubsequences: true) {
            guard let object = try? JSONSerialization.jsonObject(with: Data(line.utf8)),
                  let record = object as? [String: Any],
                  let event = record["event"] as? String else {
                continue
            }
            let status = record["status"] as? String
            // An intentional `skipped` terminal (e.g. AV1 needs_bundled_av1_asset:
            // the asset cannot be produced on-device) is NOT a workflow failure —
            // it is a blocked-on-missing-asset state that must not turn the sweep
            // red. Any other non-"ok" completed status remains a failure.
            if isWorkflowCompletedEvent(event), let status, status != "ok",
               status != Self.intentionalSkipStatus {
                workflowFailureCount += 1
            }
            if let anomaly = intField(record["anomaly_count"]), anomaly > maxAnomalyCount {
                maxAnomalyCount = anomaly
            }
            switch event {
            case "beta_device_test_completed":
                sawCompleted = true
                terminalCompletedStatus = status
                terminalCompletedReason = record["reason"] as? String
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
            // An intentional needs-asset skip is terminal-but-not-failed: there is
            // no `.skipped` lifecycle state, so it is reported as `.completed` with
            // a distinct reason (so it does not count toward the aggregate's fail
            // tally yet stays honest in the run.json). The AV1 plans
            // (needs_bundled_av1_asset) and the STT real-recognition plans
            // (needs_installed_whisper_model / needs_bundled_speech_sample) emit it.
            if terminalCompletedStatus == Self.intentionalSkipStatus {
                let reason = terminalCompletedReason?.trimmingCharacters(
                    in: .whitespacesAndNewlines
                )
                let outcomeReason: String
                if let reason, !reason.isEmpty {
                    outcomeReason = "skipped_\(reason)"
                } else {
                    outcomeReason = "skipped"
                }
                return Outcome(
                    status: .completed,
                    reason: outcomeReason
                )
            }
            // A terminal `completed` event whose status is not "ok" is a FAILED
            // workflow reported under a "completed" event name — the DEX-175 bug.
            if terminalCompletedStatus != "ok" {
                return Outcome(
                    status: .failed,
                    reason: "completed_status_\(terminalCompletedStatus ?? "missing")"
                )
            }
            if workflowFailureCount > 0 {
                return Outcome(
                    status: .failed,
                    reason: "workflow_failure_count_\(workflowFailureCount)"
                )
            }
            if maxAnomalyCount > 0 {
                return Outcome(status: .failed, reason: "anomaly_count_\(maxAnomalyCount)")
            }
            return Outcome(status: .completed, reason: nil)
        }
        return Outcome(status: .aborted, reason: "no_terminal_event")
    }

    /// True for a workflow `beta_device_test_<stage>_completed` event, matching
    /// the Mac analyzer's `workflow_completed` set (which INCLUDES the terminal
    /// `beta_device_test_completed`).
    private static func isWorkflowCompletedEvent(_ event: String) -> Bool {
        event.hasPrefix("beta_device_test_") && event.hasSuffix("_completed")
    }

    /// Best-effort non-boolean integer from a decoded JSON value.
    private static func intField(_ value: Any?) -> Int? {
        if let number = value as? NSNumber {
            // Exclude JSON booleans, which bridge to NSNumber.
            if CFGetTypeID(number) == CFBooleanGetTypeID() { return nil }
            return number.intValue
        }
        return nil
    }

    // MARK: - Mirror plan

    /// Decides which source files get mirrored into the Documents store. The
    /// staged input media (pushed by the Mac script, preserved across runs)
    /// and oversized files are skipped — with the skip recorded — so the
    /// store holds evidence, not gigabytes of input video. Output is sorted
    /// by relative path for deterministic manifests.
    public static func mirrorPlan(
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
    public static func startManifest(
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

    public static func finalManifest(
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

    public static func encodeManifest(_ manifest: Manifest) throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .prettyPrinted]
        return try encoder.encode(manifest)
    }

    // MARK: - Index line

    public static func indexEntry(for manifest: Manifest) -> IndexEntry {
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
    public static func indexLineData(for manifest: Manifest) throws -> Data {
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
public nonisolated struct BetaDeviceTestRunStoreIO {
    public struct StartReport: Equatable, Sendable {
        public let manifestURL: URL
        /// nil on success.
        public let errorDetail: String?
    }

    public struct FinalizeReport: Equatable, Sendable {
        public let runID: String
        public let runDirectoryURL: URL
        public let outcome: BetaDeviceTestRunStore.Outcome
        public let copiedFileCount: Int
        public let skippedFileCount: Int
        public let manifestWritten: Bool
        public let indexAppended: Bool
        public let errorDetails: [String]

        public var succeeded: Bool {
            manifestWritten && indexAppended && errorDetails.isEmpty
        }
    }

    let fileManager: FileManager
    let documentsDirectory: URL

    public init(fileManager: FileManager = .default, documentsDirectory: URL? = nil) {
        self.fileManager = fileManager
        self.documentsDirectory = documentsDirectory
            ?? fileManager.urls(for: .documentDirectory, in: .userDomainMask).first
            ?? fileManager.temporaryDirectory
    }

    public var taptionTestsDirectoryURL: URL {
        documentsDirectory.appendingPathComponent("TaptionTests", isDirectory: true)
    }

    public var runsDirectoryURL: URL {
        taptionTestsDirectoryURL.appendingPathComponent("Runs", isDirectory: true)
    }

    public var indexFileURL: URL {
        taptionTestsDirectoryURL.appendingPathComponent("index.jsonl", isDirectory: false)
    }

    public func runDirectoryURL(runID: String) -> URL {
        runsDirectoryURL.appendingPathComponent(runID, isDirectory: true)
    }

    public func manifestURL(runID: String) -> URL {
        runDirectoryURL(runID: runID).appendingPathComponent(
            BetaDeviceTestRunStore.manifestFilename,
            isDirectory: false
        )
    }

    /// Writes the run-start manifest, replacing any leftover run directory
    /// with the same run_id so stale artifacts from an earlier run can never
    /// masquerade as this run's evidence.
    public func writeStartManifest(_ manifest: BetaDeviceTestRunStore.Manifest) -> StartReport {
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
    public func finalizeRun(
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
    public func candidateFiles(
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
