import Foundation
import TaptionEditorTestSupport

#if DEBUG

/// Unified run store lifecycle hooks (KPD-151 slice 2).
///
/// `runBetaDeviceTestIfRequested` records the run in the Documents store as
/// soon as the proof log is ready (start manifest, outcome `aborted` until
/// proven otherwise), and finalizes the store — mirror, manifest, index line —
/// after `performBetaDeviceTest` returns. The cache-domain writes and the
/// Automation JSONL are untouched: the store is an additional, pull-friendly
/// copy, never a replacement. Store failures are logged and never crash or
/// abort the run itself.
extension ContentViewModel {
    static func betaDeviceTestRunStoreIdentity() -> BetaDeviceTestRunStore.RunIdentity {
        BetaDeviceTestRunStore.RunIdentity(
            appVersion: AppVersion.bundleShortVersion,
            appBuild: AppVersion.bundleBuildNumber,
            commitSHA: BuildInfo.commitSHA,
            buildTag: BuildInfo.buildTag,
            automationSessionID: AutomationLogger.automationSessionID
        )
    }

    /// Writes the run-start manifest so even a crashed or killed run leaves
    /// `Documents/TaptionTests/Runs/<run_id>/run.json` behind (outcome
    /// `aborted`, reason `run_did_not_finish`). Failures are logged via the
    /// Automation JSONL and otherwise ignored — the run proceeds regardless.
    func recordBetaDeviceTestRunStoreStart(
        runID: String,
        startedAt: Date,
        configuration: BetaDeviceTestConfiguration
    ) {
        let manifest = BetaDeviceTestRunStore.startManifest(
            runID: runID,
            plan: configuration.plan.rawValue,
            startedAt: startedAt,
            identity: Self.betaDeviceTestRunStoreIdentity()
        )
        let report = BetaDeviceTestRunStoreIO().writeStartManifest(manifest)
        var fields: [String: AutomationLogValue] = [
            "run_id": .string(runID),
            "test_plan": .string(configuration.plan.rawValue),
            "manifest_path": .string(report.manifestURL.path)
        ]
        if let errorDetail = report.errorDetail {
            fields["error"] = .string(errorDetail)
            fields["status"] = .string("failed")
        } else {
            fields["status"] = .string("ok")
        }
        logAutomation("beta_device_test_run_store_started", fields: fields)
    }

    /// Mirrors the cache run directory into the Documents store, overwrites
    /// the start manifest with the final one, and appends the index line.
    /// Runs off the main actor (copying and hashing artifacts), then logs an
    /// honest result row: `status: failed` with error details when any step
    /// could not complete (disk full etc.) — never a silent success.
    ///
    /// The proof-log row emitted here lands only in the cache copy: the
    /// mirrored proof log is snapshotted before this row is written, and the
    /// manifest's md5 describes the mirrored bytes.
    func finalizeBetaDeviceTestRunStore(
        runID: String,
        startedAt: Date,
        configuration: BetaDeviceTestConfiguration,
        proofLogger: BetaDeviceTestFileEventLogger
    ) async {
        let plan = configuration.plan.rawValue
        let sourceDirectory = configuration.testDirectory
        let proofLogFilename = configuration.proofLogURL.lastPathComponent
        let inputMediaFilename = configuration.mediaURL.lastPathComponent
        let identity = Self.betaDeviceTestRunStoreIdentity()
        let endedAt = Date()
        let report = await Task.detached(priority: .utility) {
            BetaDeviceTestRunStoreIO().finalizeRun(
                runID: runID,
                plan: plan,
                startedAt: startedAt,
                endedAt: endedAt,
                identity: identity,
                sourceDirectory: sourceDirectory,
                proofLogFilename: proofLogFilename,
                inputMediaFilename: inputMediaFilename
            )
        }.value

        var fields: [String: AutomationLogValue] = [
            "run_id": .string(runID),
            "test_plan": .string(plan),
            "store_directory": .string(report.runDirectoryURL.path),
            "outcome": .string(report.outcome.status.rawValue),
            "outcome_reason": .string(report.outcome.reason ?? ""),
            "copied_file_count": .int(report.copiedFileCount),
            "skipped_file_count": .int(report.skippedFileCount),
            "manifest_written": .bool(report.manifestWritten),
            "index_appended": .bool(report.indexAppended),
            "status": .string(report.succeeded ? "ok" : "failed")
        ]
        if !report.errorDetails.isEmpty {
            fields["error"] = .string(report.errorDetails.joined(separator: "; "))
        }
        logAutomation("beta_device_test_run_store_finalized", fields: fields)
        proofLogger.log("beta_device_test_run_store_finalized", fields: fields)
    }
}
#endif
