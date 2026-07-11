import Foundation

#if DEBUG
import Photos
import UIKit

/// Result the console shows immediately after driving one plan. The full
/// evidence (run.json + mirrored proof log) always lands in the unified run
/// store regardless of this value, so the results list refreshes from disk.
struct BetaDeviceTestConsoleRunOutcome: Equatable, Sendable {
    enum Status: String, Equatable, Sendable {
        case completed
        case failed
        case aborted
        /// A preflight check blocked the run before it started.
        case blocked
    }

    let plan: String
    let runID: String
    let preflight: TestConsolePreflight.Report
    /// True once `performBetaDeviceTest` actually ran (preflight passed).
    let started: Bool
    let status: Status
    /// Machine-readable reason token, e.g. `storage:storage_low_...`.
    let detail: String?
}

/// Console runner hook (KPD-151 slice ③).
///
/// This is the additive bridge the "Taption Tests" console calls to run a plan.
/// It reuses the EXISTING pipeline — `BetaDeviceTestConfiguration.make`,
/// `resolveBetaDeviceTestConfiguration`, `performBetaDeviceTest`,
/// `recordBetaDeviceTestRunStoreStart`, `finalizeBetaDeviceTestRunStore` — and
/// only adds two things the env/file channels don't need:
///   1. it omits the one-shot `didStartBetaDeviceTest` static guard, so the
///      console can run plan after plan in one session;
///   2. it runs the permission/capacity preflight (`TestConsolePreflight`)
///      first, using NON-prompting samplers (`PHPhotoLibrary.authorizationStatus`,
///      volume capacity) so an unattended run can never hang on a system dialog.
///
/// Every run — even a preflight-blocked one — leaves an honest `run.json`
/// (outcome `failed` with a `preflight_<check>` stage) so
/// `pull_taption_tests_runs.sh` retrieves it and the zero-execution gate sees 0
/// executed units.
extension ContentViewModel {
    func runBetaDeviceTestPlanFromConsole(
        plan: BetaDeviceTestPlan,
        extraEnvironment: [String: String] = [:],
        now: Date = Date()
    ) async -> BetaDeviceTestConsoleRunOutcome {
        // Same gate as the runner itself: internal channel only. In a DEBUG
        // build the channel resolves to `.internalBuild` by default, so this is
        // belt-and-suspenders — a release build never reaches here.
        guard appEnvironment.channel == .internalBuild else {
            logAutomation(
                "beta_device_test_console_rejected",
                fields: [
                    "reason": .string("not_internal_channel"),
                    "app_channel": .string(appEnvironment.channel.rawValue),
                    "plan": .string(plan.rawValue),
                    "status": .string("rejected")
                ]
            )
            return BetaDeviceTestConsoleRunOutcome(
                plan: plan.rawValue,
                runID: "",
                preflight: TestConsolePreflight.Report(rows: []),
                started: false,
                status: .blocked,
                detail: "not_internal_channel"
            )
        }

        let runID = Self.betaDeviceTestConsoleRunID(plan: plan, now: now)
        let environment = Self.betaDeviceTestConsoleEnvironment(
            plan: plan,
            runID: runID,
            extraEnvironment: extraEnvironment,
            processEnvironment: ProcessInfo.processInfo.environment
        )
        // DEX-178 fix #1: owner-free run-all has no Mac-lane media staging, so
        // materialize a deterministic shared fixture (MP4 + paired .srt) for any
        // media-requiring plan whose resolved media path does not yet exist. This
        // is the single choke point every plan flows through, so all
        // media-requiring plans benefit; plans that don't require media are left
        // untouched by the resolver.
        let configuration = await BetaDeviceTestMediaFixture.resolve(
            configuration: BetaDeviceTestConfiguration.make(environment: environment)
        )

        logAutomation(
            "beta_device_test_console_run_requested",
            fields: [
                "plan": .string(plan.rawValue),
                "run_id": .string(runID),
                "test_directory": .string(configuration.testDirectory.path),
                "status": .string("requested")
            ]
        )

        Self.cleanBetaDeviceTestArtifacts(
            in: configuration.testDirectory,
            preservingMediaFilename: configuration.mediaURL.lastPathComponent
        )

        let startedAt = now
        recordBetaDeviceTestRunStoreStart(
            runID: runID,
            startedAt: startedAt,
            configuration: configuration
        )

        let proofLogger = BetaDeviceTestFileEventLogger(outputURL: configuration.proofLogURL)
        do {
            try proofLogger.reset()
        } catch {
            let fields = betaDeviceTestFailureFields(
                stage: "console_proof_log_reset",
                error: error.localizedDescription,
                configuration: configuration
            )
            logAutomation("beta_device_test_failed", fields: fields)
            await finalizeBetaDeviceTestRunStore(
                runID: runID,
                startedAt: startedAt,
                configuration: configuration,
                proofLogger: proofLogger
            )
            return BetaDeviceTestConsoleRunOutcome(
                plan: plan.rawValue,
                runID: runID,
                preflight: TestConsolePreflight.Report(rows: []),
                started: false,
                status: .aborted,
                detail: "proof_log_reset_failed"
            )
        }

        // ---- Permission / capacity preflight (slice ⑧). ----
        let preflight = betaDeviceTestConsolePreflightReport(for: plan)
        for row in preflight.rows {
            let fields: [String: AutomationLogValue] = [
                "plan": .string(plan.rawValue),
                "run_id": .string(runID),
                "preflight_check": .string(row.check),
                "preflight_outcome": .string(row.decision.token),
                "preflight_reason": .string(row.decision.reason),
                "status": .string(row.decision.allowsRun ? "ok" : "blocked")
            ]
            logAutomation("beta_device_test_console_preflight", fields: fields)
            proofLogger.log("beta_device_test_console_preflight", fields: fields)
        }
        if let blocking = preflight.blockingRow {
            let fields = betaDeviceTestFailureFields(
                stage: "preflight_\(blocking.check)",
                error: blocking.decision.reason,
                configuration: configuration
            )
            logAutomation("beta_device_test_failed", fields: fields)
            proofLogger.log("beta_device_test_failed", fields: fields)
            await finalizeBetaDeviceTestRunStore(
                runID: runID,
                startedAt: startedAt,
                configuration: configuration,
                proofLogger: proofLogger
            )
            return BetaDeviceTestConsoleRunOutcome(
                plan: plan.rawValue,
                runID: runID,
                preflight: preflight,
                started: false,
                status: .blocked,
                detail: "\(blocking.check):\(blocking.decision.reason)"
            )
        }

        guard let resolved = resolveBetaDeviceTestConfiguration(
            configuration,
            proofLogger: proofLogger
        ) else {
            await finalizeBetaDeviceTestRunStore(
                runID: runID,
                startedAt: startedAt,
                configuration: configuration,
                proofLogger: proofLogger
            )
            return BetaDeviceTestConsoleRunOutcome(
                plan: plan.rawValue,
                runID: runID,
                preflight: preflight,
                started: false,
                status: .failed,
                detail: "configuration_unresolved"
            )
        }

        await performBetaDeviceTest(configuration: resolved, proofLogger: proofLogger)
        await finalizeBetaDeviceTestRunStore(
            runID: runID,
            startedAt: startedAt,
            configuration: resolved,
            proofLogger: proofLogger
        )

        let proofLogData = try? Data(contentsOf: resolved.proofLogURL)
        let outcome = BetaDeviceTestRunStore.outcome(fromProofLogData: proofLogData)
        return BetaDeviceTestConsoleRunOutcome(
            plan: plan.rawValue,
            runID: runID,
            preflight: preflight,
            started: true,
            status: Self.betaDeviceTestConsoleStatus(from: outcome.status),
            detail: outcome.reason
        )
    }

    // MARK: - Preflight sampling (impure; decisions live in TestConsolePreflight)

    /// Builds the preflight report for a plan by sampling live, NON-prompting
    /// signals: Photos authorization status (never `requestAuthorization`),
    /// important-usage volume capacity, and foreground state.
    func betaDeviceTestConsolePreflightReport(
        for plan: BetaDeviceTestPlan
    ) -> TestConsolePreflight.Report {
        let usesPhotos = TestConsoleCatalog.planItem(for: plan)?.usesPhotos ?? false
        return TestConsolePreflight.report(
            planUsesPhotos: usesPhotos,
            photoStatus: Self.betaDeviceTestConsolePhotoAuthorization(),
            availableBytes: Self.betaDeviceTestConsoleAvailableImportantCapacityBytes(),
            appIsForeground: UIApplication.shared.applicationState == .active
        )
    }

    /// Maps `PHPhotoLibrary.authorizationStatus` to the pure preflight enum.
    /// Uses `authorizationStatus` — which never prompts — on purpose: the
    /// preflight must observe, not request.
    nonisolated static func betaDeviceTestConsolePhotoAuthorization() -> TestConsolePreflight.PhotoAuthorization {
        switch PHPhotoLibrary.authorizationStatus(for: .readWrite) {
        case .authorized:
            return .authorized
        case .limited:
            return .limited
        case .denied:
            return .denied
        case .restricted:
            return .restricted
        case .notDetermined:
            return .notDetermined
        @unknown default:
            return .denied
        }
    }

    /// Important-usage free capacity of the volume backing the app's Documents
    /// container, or nil when it cannot be read (fails closed in the preflight).
    nonisolated static func betaDeviceTestConsoleAvailableImportantCapacityBytes(
        fileManager: FileManager = .default
    ) -> Int64? {
        guard let documents = fileManager.urls(for: .documentDirectory, in: .userDomainMask).first else {
            return nil
        }
        let values = try? documents.resourceValues(
            forKeys: [.volumeAvailableCapacityForImportantUsageKey]
        )
        return values?.volumeAvailableCapacityForImportantUsage
    }

    // MARK: - Environment / run-id construction (pure)

    /// A unique, pull-safe run_id for a console run: `console-<plan>-<stamp>`.
    /// The stamp reuses the run store's compact UTC format, and every character
    /// is in the pull script's safe set (`[A-Za-z0-9._-]`).
    nonisolated static func betaDeviceTestConsoleRunID(plan: BetaDeviceTestPlan, now: Date) -> String {
        "console-\(plan.rawValue)-\(BetaDeviceTestRunStore.compactUTCTimestamp(from: now))"
    }

    /// Builds the launch environment for a console run: the process environment,
    /// overlaid by the caller's overrides, with the plan, a per-run cache
    /// directory, and the trigger flag applied last so the console always stays
    /// in control (the trigger cannot be disabled by an override).
    nonisolated static func betaDeviceTestConsoleEnvironment(
        plan: BetaDeviceTestPlan,
        runID: String,
        extraEnvironment: [String: String],
        processEnvironment: [String: String]
    ) -> [String: String] {
        var environment = processEnvironment
        for (key, value) in extraEnvironment {
            environment[key] = value
        }
        environment["TAPTION_BETA_DEVICE_TEST_PLAN"] = plan.rawValue
        environment["TAPTION_BETA_DEVICE_TEST_DIRECTORY"] =
            "\(BetaDeviceTestPlanRequestChannel.runDirectoryRootRelativePath)/\(runID)"
        environment["TAPTION_BETA_DEVICE_TEST"] = "1"
        return environment
    }

    nonisolated static func betaDeviceTestConsoleStatus(
        from status: BetaDeviceTestRunStore.Outcome.Status
    ) -> BetaDeviceTestConsoleRunOutcome.Status {
        switch status {
        case .completed:
            return .completed
        case .failed:
            return .failed
        case .aborted:
            return .aborted
        }
    }
}
#endif
