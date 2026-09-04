import Foundation
import Testing
@testable import TaptionEditorTestSupport

struct BetaDeviceTestRunStoreTests {
    private let identity = BetaDeviceTestRunStore.RunIdentity(
        appVersion: "01.01.05",
        appBuild: "137",
        commitSHA: "9c47f80",
        buildTag: "KPD-153 plan request channel",
        automationSessionID: "session-1234"
    )

    private let epoch = Date(timeIntervalSince1970: 0)

    // MARK: - md5

    @Test func md5HexMatchesKnownRFC1321Vectors() {
        // Reference digests from hashlib.md5(...).hexdigest(), the exact
        // computation the KPD-149 integrity gate uses.
        #expect(BetaDeviceTestRunStore.md5Hex(of: Data()) == "d41d8cd98f00b204e9800998ecf8427e")
        #expect(BetaDeviceTestRunStore.md5Hex(of: Data("abc".utf8)) == "900150983cd24fb0d6963f7d28e17f72")
    }

    // MARK: - Manifest schema

    @Test func manifestJSONUsesSnakeCaseKeysAndRoundTrips() throws {
        let manifest = BetaDeviceTestRunStore.finalManifest(
            runID: "20260711T045500Z",
            plan: "editor_workflow",
            startedAt: epoch,
            endedAt: Date(timeIntervalSince1970: 120),
            identity: identity,
            outcome: BetaDeviceTestRunStore.Outcome(status: .completed, reason: nil),
            files: [
                BetaDeviceTestRunStore.FileEntry(
                    path: "beta-device-test.jsonl",
                    bytes: 42,
                    md5: "900150983cd24fb0d6963f7d28e17f72"
                )
            ],
            skippedFiles: [
                BetaDeviceTestRunStore.SkippedFileEntry(
                    path: "movie.mp4",
                    bytes: 1_000,
                    reason: "input_media_excluded"
                )
            ]
        )

        let data = try BetaDeviceTestRunStore.encodeManifest(manifest)
        let json = String(decoding: data, as: UTF8.self)
        for expectedKey in [
            "schema_version", "run_id", "started_at", "ended_at", "app_version",
            "app_build", "commit_sha", "build_tag", "automation_session_id",
            "outcome", "files", "skipped_files"
        ] {
            #expect(json.contains("\"\(expectedKey)\""), "missing key \(expectedKey)")
        }

        let decoded = try JSONDecoder().decode(BetaDeviceTestRunStore.Manifest.self, from: data)
        #expect(decoded == manifest)
        #expect(decoded.startedAt == "1970-01-01T00:00:00.000Z")
        #expect(decoded.endedAt == "1970-01-01T00:02:00.000Z")
    }

    @Test func startManifestRecordsAbortedOutcomeWithoutEndTimestamp() {
        let manifest = BetaDeviceTestRunStore.startManifest(
            runID: "kpd151-demo.01",
            plan: "nle_playback",
            startedAt: epoch,
            identity: identity
        )

        #expect(manifest.schemaVersion == BetaDeviceTestRunStore.schemaVersion)
        #expect(manifest.endedAt == nil)
        #expect(manifest.outcome.status == .aborted)
        #expect(manifest.outcome.reason == "run_did_not_finish")
        #expect(manifest.files.isEmpty)
        #expect(manifest.skippedFiles.isEmpty)
        // DEX-154 #7 identity fields.
        #expect(manifest.commitSHA == "9c47f80")
        #expect(manifest.buildTag == "KPD-153 plan request channel")
        #expect(manifest.automationSessionID == "session-1234")
    }

    // MARK: - Outcome mapping

    private func outcome(fromLines lines: [String]) -> BetaDeviceTestRunStore.Outcome {
        BetaDeviceTestRunStore.outcome(
            fromProofLogData: Data(lines.joined(separator: "\n").utf8)
        )
    }

    @Test func completedEventMapsToCompletedOutcome() {
        let outcome = outcome(fromLines: [
            #"{"event": "beta_device_test_requested", "status": "started"}"#,
            #"{"event": "beta_device_test_completed", "status": "ok"}"#
        ])

        #expect(outcome.status == .completed)
        #expect(outcome.reason == nil)
    }

    @Test func failedEventMapsToFailedOutcomeWithStageReason() {
        let outcome = outcome(fromLines: [
            #"{"event": "beta_device_test_failed", "stage": "current_opened_video_missing", "status": "failed"}"#
        ])

        #expect(outcome.status == .failed)
        #expect(outcome.reason == "failed_stage_current_opened_video_missing")
    }

    @Test func failedEventOutranksCompletedEvent() {
        let outcome = outcome(fromLines: [
            #"{"event": "beta_device_test_completed", "status": "ok"}"#,
            #"{"event": "beta_device_test_failed", "status": "failed"}"#
        ])

        #expect(outcome.status == .failed)
        #expect(outcome.reason == "beta_device_test_failed_event")
    }

    @Test func completedEventWithStatusFailedMapsToFailed() {
        // DEX-175: a FAILED workflow reported under a `beta_device_test_completed`
        // event name (status FIELD == "failed") must map outcome -> failed, never
        // completed — mirroring the Mac analyzer's `completed_status_failed`.
        let outcome = outcome(fromLines: [
            #"{"event": "beta_device_test_requested", "status": "started"}"#,
            #"{"event": "beta_device_test_basic_features_completed", "status": "failed", "anomaly_count": 16}"#,
            #"{"event": "beta_device_test_completed", "status": "failed", "anomaly_count": 16}"#
        ])

        #expect(outcome.status == .failed)
        #expect(outcome.reason == "completed_status_failed")
    }

    @Test func completedEventWithAnomalyCountMapsToFailed() {
        let outcome = outcome(fromLines: [
            #"{"event": "beta_device_test_completed", "status": "ok", "anomaly_count": 3}"#
        ])

        #expect(outcome.status == .failed)
        #expect(outcome.reason == "anomaly_count_3")
    }

    @Test func workflowCompletedFailureWithOkTerminalMapsToFailed() {
        // Terminal completed says ok, but an intermediate workflow row failed.
        let outcome = outcome(fromLines: [
            #"{"event": "beta_device_test_basic_features_completed", "status": "failed"}"#,
            #"{"event": "beta_device_test_completed", "status": "ok"}"#
        ])

        #expect(outcome.status == .failed)
        #expect(outcome.reason == "workflow_failure_count_1")
    }

    @Test func genuinelySuccessfulCompletedRowStaysCompleted() {
        let outcome = outcome(fromLines: [
            #"{"event": "beta_device_test_basic_features_completed", "status": "ok", "anomaly_count": 0}"#,
            #"{"event": "beta_device_test_completed", "status": "ok", "anomaly_count": 0}"#
        ])

        #expect(outcome.status == .completed)
        #expect(outcome.reason == nil)
    }

    @Test func intentionalSkipPreservesItsReason() {
        let outcome = outcome(fromLines: [
            #"{"event": "beta_device_test_completed", "status": "skipped", "reason": "needs_editor_front_surface"}"#
        ])

        #expect(outcome.status == .completed)
        #expect(outcome.reason == "skipped_needs_editor_front_surface")
    }

    @Test func missingTerminalEventMapsToAborted() {
        let outcome = outcome(fromLines: [
            #"{"event": "beta_device_test_requested", "status": "started"}"#
        ])

        #expect(outcome.status == .aborted)
        #expect(outcome.reason == "no_terminal_event")
    }

    @Test func missingOrEmptyProofLogMapsToAborted() {
        let missing = BetaDeviceTestRunStore.outcome(fromProofLogData: nil)
        let empty = BetaDeviceTestRunStore.outcome(fromProofLogData: Data())

        #expect(missing.status == .aborted)
        #expect(missing.reason == "proof_log_missing_or_empty")
        #expect(empty.status == .aborted)
        #expect(empty.reason == "proof_log_missing_or_empty")
    }

    @Test func malformedProofLogLinesAreIgnored() {
        let outcome = outcome(fromLines: [
            "this is not json",
            #"{"no_event_key": true}"#,
            #"{"event": "beta_device_test_completed", "status": "ok"}"#
        ])

        #expect(outcome.status == .completed)
    }

    @Test func failedAssertionRowsDoNotChangeLifecycleOutcome() {
        // The manifest reports the run lifecycle; the analyzer owns the
        // PASS/FAIL verdict over assertion rows.
        let outcome = outcome(fromLines: [
            #"{"event": "beta_device_test_assertion", "assertion": "background_cut_detection", "status": "failed"}"#,
            #"{"event": "beta_device_test_completed", "status": "ok"}"#
        ])

        #expect(outcome.status == .completed)
    }

    // MARK: - Run ID

    @Test func runIDKeepsExplicitRunDirectoryName() {
        #expect(
            BetaDeviceTestRunStore.runID(
                testDirectoryName: "20260711T045500Z",
                startedAt: epoch
            ) == "20260711T045500Z"
        )
    }

    @Test func genericTestDirectoryNameGetsTimestampSuffix() {
        #expect(
            BetaDeviceTestRunStore.runID(testDirectoryName: "test", startedAt: epoch)
                == "test-19700101T000000Z"
        )
        #expect(
            BetaDeviceTestRunStore.runID(testDirectoryName: "", startedAt: epoch)
                == "test-19700101T000000Z"
        )
    }

    // MARK: - Mirror plan

    @Test func mirrorPlanExcludesInputMediaByFilename() {
        let plan = BetaDeviceTestRunStore.mirrorPlan(
            candidates: [
                BetaDeviceTestRunStore.CandidateFile(relativePath: "movie.mp4", bytes: 500),
                BetaDeviceTestRunStore.CandidateFile(relativePath: "beta-device-test.jsonl", bytes: 42)
            ],
            inputMediaFilename: "movie.mp4"
        )

        #expect(plan.copies.map(\.relativePath) == ["beta-device-test.jsonl"])
        #expect(plan.skipped == [
            BetaDeviceTestRunStore.SkippedFileEntry(
                path: "movie.mp4",
                bytes: 500,
                reason: "input_media_excluded"
            )
        ])
    }

    @Test func mirrorPlanSkipsFilesOverSizeCap() {
        let plan = BetaDeviceTestRunStore.mirrorPlan(
            candidates: [
                BetaDeviceTestRunStore.CandidateFile(relativePath: "small.png", bytes: 5),
                BetaDeviceTestRunStore.CandidateFile(relativePath: "huge.mp4", bytes: 10)
            ],
            inputMediaFilename: nil,
            maximumFileBytes: 5
        )

        #expect(plan.copies.map(\.relativePath) == ["small.png"])
        #expect(plan.skipped == [
            BetaDeviceTestRunStore.SkippedFileEntry(
                path: "huge.mp4",
                bytes: 10,
                reason: "over_mirror_size_cap"
            )
        ])
    }

    @Test func mirrorPlanSortsCopiesAndPreservesNestedPaths() {
        let plan = BetaDeviceTestRunStore.mirrorPlan(
            candidates: [
                BetaDeviceTestRunStore.CandidateFile(relativePath: "lanes/pass/one.png", bytes: 1),
                BetaDeviceTestRunStore.CandidateFile(relativePath: "beta-device-test.jsonl", bytes: 1),
                BetaDeviceTestRunStore.CandidateFile(relativePath: "lanes/fail/one.png", bytes: 1)
            ],
            inputMediaFilename: nil
        )

        #expect(plan.copies.map(\.relativePath) == [
            "beta-device-test.jsonl",
            "lanes/fail/one.png",
            "lanes/pass/one.png"
        ])
        #expect(plan.skipped.isEmpty)
    }

    // MARK: - Index line

    @Test func indexLineIsSingleJSONLineWithExpectedFields() throws {
        let manifest = BetaDeviceTestRunStore.finalManifest(
            runID: "20260711T045500Z",
            plan: "editor_workflow",
            startedAt: epoch,
            endedAt: Date(timeIntervalSince1970: 120),
            identity: identity,
            outcome: BetaDeviceTestRunStore.Outcome(status: .completed, reason: nil),
            files: [
                BetaDeviceTestRunStore.FileEntry(path: "a.jsonl", bytes: 1, md5: "00"),
                BetaDeviceTestRunStore.FileEntry(path: "b.png", bytes: 2, md5: "11")
            ],
            skippedFiles: []
        )

        let line = try BetaDeviceTestRunStore.indexLineData(for: manifest)

        #expect(line.last == 0x0A)
        let body = line.dropLast()
        #expect(!body.contains(0x0A))
        let object = try #require(
            try JSONSerialization.jsonObject(with: body) as? [String: Any]
        )
        #expect(object["run_id"] as? String == "20260711T045500Z")
        #expect(object["plan"] as? String == "editor_workflow")
        #expect(object["started_at"] as? String == "1970-01-01T00:00:00.000Z")
        #expect(object["ended_at"] as? String == "1970-01-01T00:02:00.000Z")
        #expect(object["outcome"] as? String == "completed")
        #expect(object["artifact_count"] as? Int == 2)
    }
}

struct BetaDeviceTestRunStoreIOTests {
    private let identity = BetaDeviceTestRunStore.RunIdentity(
        appVersion: "01.01.05",
        appBuild: "137",
        commitSHA: "9c47f80",
        buildTag: "KPD-153 plan request channel",
        automationSessionID: "session-1234"
    )

    private func makeStore() throws -> BetaDeviceTestRunStoreIO {
        let documents = FileManager.default.temporaryDirectory
            .appendingPathComponent("run-store-documents-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: documents, withIntermediateDirectories: true)
        return BetaDeviceTestRunStoreIO(documentsDirectory: documents)
    }

    /// Builds a fake cache run directory: proof log with a completed event,
    /// one snapshot, one lane-nested snapshot, and the staged input media.
    private func makeSourceDirectory() throws -> URL {
        let source = FileManager.default.temporaryDirectory
            .appendingPathComponent("run-store-source-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(
            at: source.appendingPathComponent("lanes/pass", isDirectory: true),
            withIntermediateDirectories: true
        )
        let proofLines = [
            #"{"event": "beta_device_test_requested", "status": "started"}"#,
            #"{"event": "beta_device_test_completed", "status": "ok"}"#
        ].joined(separator: "\n")
        try Data(proofLines.utf8).write(
            to: source.appendingPathComponent("beta-device-test.jsonl")
        )
        try Data("PNGDATA".utf8).write(
            to: source.appendingPathComponent("beta-device-test-basic_video_loaded.png")
        )
        try Data("LANEPNG".utf8).write(
            to: source.appendingPathComponent("lanes/pass/one.png")
        )
        try Data("MOVIEBYTES".utf8).write(to: source.appendingPathComponent("movie.mp4"))
        return source
    }

    private func finalize(
        store: BetaDeviceTestRunStoreIO,
        source: URL,
        runID: String = "20260711T045500Z",
        maximumMirroredFileBytes: Int = BetaDeviceTestRunStore.maximumMirroredFileBytes
    ) -> BetaDeviceTestRunStoreIO.FinalizeReport {
        store.finalizeRun(
            runID: runID,
            plan: "editor_workflow",
            startedAt: Date(timeIntervalSince1970: 0),
            endedAt: Date(timeIntervalSince1970: 120),
            identity: identity,
            sourceDirectory: source,
            proofLogFilename: "beta-device-test.jsonl",
            inputMediaFilename: "movie.mp4",
            maximumMirroredFileBytes: maximumMirroredFileBytes
        )
    }

    private func readManifest(
        store: BetaDeviceTestRunStoreIO,
        runID: String
    ) throws -> BetaDeviceTestRunStore.Manifest {
        try JSONDecoder().decode(
            BetaDeviceTestRunStore.Manifest.self,
            from: Data(contentsOf: store.manifestURL(runID: runID))
        )
    }

    // MARK: - Start manifest

    @Test func writeStartManifestCreatesRunDirectoryAndManifest() throws {
        let store = try makeStore()
        defer { try? FileManager.default.removeItem(at: store.documentsDirectory) }
        let manifest = BetaDeviceTestRunStore.startManifest(
            runID: "run-1",
            plan: "nle_playback",
            startedAt: Date(timeIntervalSince1970: 0),
            identity: identity
        )

        let report = store.writeStartManifest(manifest)

        #expect(report.errorDetail == nil)
        let written = try readManifest(store: store, runID: "run-1")
        #expect(written == manifest)
        #expect(written.outcome.status == .aborted)
    }

    @Test func writeStartManifestReplacesExistingRunDirectory() throws {
        let store = try makeStore()
        defer { try? FileManager.default.removeItem(at: store.documentsDirectory) }
        let staleURL = store.runDirectoryURL(runID: "run-1")
            .appendingPathComponent("stale.png", isDirectory: false)
        try FileManager.default.createDirectory(
            at: store.runDirectoryURL(runID: "run-1"),
            withIntermediateDirectories: true
        )
        try Data("STALE".utf8).write(to: staleURL)

        let report = store.writeStartManifest(
            BetaDeviceTestRunStore.startManifest(
                runID: "run-1",
                plan: "nle_playback",
                startedAt: Date(timeIntervalSince1970: 0),
                identity: identity
            )
        )

        #expect(report.errorDetail == nil)
        #expect(!FileManager.default.fileExists(atPath: staleURL.path))
        #expect(FileManager.default.fileExists(atPath: store.manifestURL(runID: "run-1").path))
    }

    // MARK: - Finalize

    @Test func finalizeRunMirrorsArtifactsComputesMD5AndAppendsIndex() throws {
        let store = try makeStore()
        let source = try makeSourceDirectory()
        defer {
            try? FileManager.default.removeItem(at: store.documentsDirectory)
            try? FileManager.default.removeItem(at: source)
        }

        let report = finalize(store: store, source: source)

        #expect(report.succeeded)
        #expect(report.outcome.status == .completed)
        #expect(report.copiedFileCount == 3)

        let runDirectory = store.runDirectoryURL(runID: "20260711T045500Z")
        for mirrored in [
            "beta-device-test.jsonl",
            "beta-device-test-basic_video_loaded.png",
            "lanes/pass/one.png"
        ] {
            #expect(
                FileManager.default.fileExists(
                    atPath: runDirectory.appendingPathComponent(mirrored).path
                ),
                "missing mirrored file \(mirrored)"
            )
        }

        let manifest = try readManifest(store: store, runID: "20260711T045500Z")
        #expect(manifest.outcome.status == .completed)
        #expect(manifest.endedAt == "1970-01-01T00:02:00.000Z")
        #expect(manifest.automationSessionID == "session-1234")
        #expect(manifest.files.count == 3)
        let snapshotEntry = try #require(
            manifest.files.first { $0.path == "beta-device-test-basic_video_loaded.png" }
        )
        // hashlib.md5(b"PNGDATA").hexdigest()
        #expect(snapshotEntry.md5 == "0b75926ab9a9f9fe7d6008245c09352e")
        #expect(snapshotEntry.bytes == 7)

        let indexText = try String(
            contentsOf: store.indexFileURL,
            encoding: .utf8
        )
        let indexLines = indexText.split(separator: "\n", omittingEmptySubsequences: true)
        #expect(indexLines.count == 1)
        let entry = try #require(
            try JSONSerialization.jsonObject(with: Data(indexLines[0].utf8)) as? [String: Any]
        )
        #expect(entry["run_id"] as? String == "20260711T045500Z")
        #expect(entry["outcome"] as? String == "completed")
        #expect(entry["artifact_count"] as? Int == 3)
    }

    @Test func finalizeRunExcludesInputMediaAndRecordsSkip() throws {
        let store = try makeStore()
        let source = try makeSourceDirectory()
        defer {
            try? FileManager.default.removeItem(at: store.documentsDirectory)
            try? FileManager.default.removeItem(at: source)
        }

        _ = finalize(store: store, source: source)

        let mirroredMediaPath = store.runDirectoryURL(runID: "20260711T045500Z")
            .appendingPathComponent("movie.mp4").path
        #expect(!FileManager.default.fileExists(atPath: mirroredMediaPath))
        let manifest = try readManifest(store: store, runID: "20260711T045500Z")
        #expect(manifest.skippedFiles == [
            BetaDeviceTestRunStore.SkippedFileEntry(
                path: "movie.mp4",
                bytes: 10,
                reason: "input_media_excluded"
            )
        ])
    }

    @Test func finalizeRunHonorsMirrorSizeCap() throws {
        let store = try makeStore()
        let source = try makeSourceDirectory()
        defer {
            try? FileManager.default.removeItem(at: store.documentsDirectory)
            try? FileManager.default.removeItem(at: source)
        }

        // Cap below the 7-byte snapshots: everything but nothing-sized files
        // is skipped, and the skips are recorded honestly.
        let report = finalize(store: store, source: source, maximumMirroredFileBytes: 6)

        #expect(report.copiedFileCount == 0)
        let manifest = try readManifest(store: store, runID: "20260711T045500Z")
        #expect(manifest.files.isEmpty)
        #expect(
            manifest.skippedFiles.filter { $0.reason == "over_mirror_size_cap" }.count == 3
        )
    }

    @Test func finalizeRunAppendsOneIndexLinePerRun() throws {
        let store = try makeStore()
        let source = try makeSourceDirectory()
        defer {
            try? FileManager.default.removeItem(at: store.documentsDirectory)
            try? FileManager.default.removeItem(at: source)
        }

        _ = finalize(store: store, source: source, runID: "run-a")
        _ = finalize(store: store, source: source, runID: "run-b")

        let indexText = try String(contentsOf: store.indexFileURL, encoding: .utf8)
        let indexLines = indexText.split(separator: "\n", omittingEmptySubsequences: true)
        #expect(indexLines.count == 2)
        let runIDs = try indexLines.map { line -> String in
            let entry = try #require(
                try JSONSerialization.jsonObject(with: Data(line.utf8)) as? [String: Any]
            )
            return entry["run_id"] as? String ?? ""
        }
        #expect(runIDs == ["run-a", "run-b"])
    }

    @Test func finalizeRunOverwritesStartManifest() throws {
        let store = try makeStore()
        let source = try makeSourceDirectory()
        defer {
            try? FileManager.default.removeItem(at: store.documentsDirectory)
            try? FileManager.default.removeItem(at: source)
        }
        _ = store.writeStartManifest(
            BetaDeviceTestRunStore.startManifest(
                runID: "20260711T045500Z",
                plan: "editor_workflow",
                startedAt: Date(timeIntervalSince1970: 0),
                identity: identity
            )
        )

        _ = finalize(store: store, source: source)

        let manifest = try readManifest(store: store, runID: "20260711T045500Z")
        #expect(manifest.outcome.status == .completed)
        #expect(manifest.endedAt != nil)
        #expect(!manifest.files.isEmpty)
    }

    @Test func finalizeRunWithMissingSourceDirectoryReportsErrorWithoutCrashing() throws {
        let store = try makeStore()
        defer { try? FileManager.default.removeItem(at: store.documentsDirectory) }
        let missingSource = FileManager.default.temporaryDirectory
            .appendingPathComponent("run-store-missing-\(UUID().uuidString)", isDirectory: true)

        let report = finalize(store: store, source: missingSource)

        #expect(!report.succeeded)
        #expect(report.errorDetails.contains { $0.hasPrefix("source_directory_missing") })
        // The manifest is still written and stays honest: no proof log means
        // an aborted outcome, and no files are claimed.
        #expect(report.manifestWritten)
        #expect(report.indexAppended)
        let manifest = try readManifest(store: store, runID: "20260711T045500Z")
        #expect(manifest.outcome.status == .aborted)
        #expect(manifest.outcome.reason == "proof_log_missing_or_empty")
        #expect(manifest.files.isEmpty)
    }
}
