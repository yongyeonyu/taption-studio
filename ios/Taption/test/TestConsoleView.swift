import Foundation

#if DEBUG
import Combine
import SwiftUI

/// The "Taption Tests" console (KPD-151 slice ③).
///
/// Root of the standalone `com.taption.tests` app. It hosts a `ContentViewModel`
/// purely as the runner target and drives every in-app `BetaDeviceTestPlan`
/// through `runBetaDeviceTestPlanFromConsole`, which writes to the SAME unified
/// run store (`Documents/TaptionTests/`) that `pull_taption_tests_runs.sh`
/// reads. Nothing here is release-facing: the whole file is DEBUG-only and the
/// root view refuses to run outside the internal channel.
///
/// This view references app-module types (`ContentViewModel`, the runner hook,
/// the catalog/results/preflight models). Those link only once Dex adds the
/// app source/framework dependency to the console target — see
/// `README_DEX_TARGET_SETUP.md`.
@MainActor
final class TestConsoleController: ObservableObject {
    /// The plan currently executing, or nil when idle.
    @Published var runningPlan: BetaDeviceTestPlan?
    /// True while a "Run all" sweep is in progress.
    @Published var isRunningAll = false
    /// Resolved rows from the unified run store, newest first.
    @Published var results: [TestConsoleResultsModel.RunResult] = []
    /// Preflight report from the most recent run (surfaced verbatim).
    @Published var lastPreflight: TestConsolePreflight.Report?
    /// Short status token from the most recent run.
    @Published var lastOutcomeDetail: String?

    /// The runner host. Constructed once; never mounted as a visible editor, so
    /// no auto-run (`onAppear`) fires — the console drives every run explicitly.
    private let runnerHost: ContentViewModel

    /// `runnerHost` defaults to nil so the main-actor `ContentViewModel` is built
    /// inside this @MainActor initializer body rather than in the synchronous
    /// nonisolated default-argument expression (which cannot touch main-actor
    /// state). Tests still inject a host explicitly.
    init(runnerHost: ContentViewModel? = nil) {
        self.runnerHost = runnerHost ?? ContentViewModel(previewMode: false, appEnvironment: .current)
    }

    var isBusy: Bool { runningPlan != nil || isRunningAll }

    func runPlan(_ plan: BetaDeviceTestPlan) async {
        guard runningPlan == nil else { return }
        runningPlan = plan
        defer { runningPlan = nil }
        let outcome = await runnerHost.runBetaDeviceTestPlanFromConsole(plan: plan)
        lastPreflight = outcome.preflight
        lastOutcomeDetail = "\(plan.rawValue): \(outcome.status.rawValue)"
            + (outcome.detail.map { " (\($0))" } ?? "")
        refreshResults()
    }

    func runAll() async {
        guard !isBusy else { return }
        isRunningAll = true
        defer { isRunningAll = false }
        for plan in TestConsoleCatalog.allPlans {
            runningPlan = plan
            let outcome = await runnerHost.runBetaDeviceTestPlanFromConsole(plan: plan)
            lastPreflight = outcome.preflight
            lastOutcomeDetail = "\(plan.rawValue): \(outcome.status.rawValue)"
                + (outcome.detail.map { " (\($0))" } ?? "")
            runningPlan = nil
            refreshResults()
        }
    }

    /// Rebuilds the results list from the on-device run store. Reads
    /// `index.jsonl`, each run's `run.json`, and the mirrored proof-log JSONL,
    /// then folds them through the pure `TestConsoleResultsModel` (identical
    /// verdict to the Python zero-execution gate).
    func refreshResults() {
        let io = BetaDeviceTestRunStoreIO()
        guard let indexData = try? Data(contentsOf: io.indexFileURL) else {
            results = []
            return
        }
        let entries = TestConsoleResultsModel.indexEntriesNewestFirst(
            TestConsoleResultsModel.parseIndex(indexData)
        )
        var rows: [TestConsoleResultsModel.RunResult] = []
        for entry in entries {
            let manifestURL = io.manifestURL(runID: entry.runID)
            guard let manifestData = try? Data(contentsOf: manifestURL),
                  let manifest = TestConsoleResultsModel.parseManifest(manifestData) else {
                continue
            }
            let proofText = Self.proofLogText(
                for: manifest,
                runDirectory: io.runDirectoryURL(runID: entry.runID)
            )
            rows.append(TestConsoleResultsModel.runResult(
                manifest: manifest,
                proofLogJSONL: proofText
            ))
        }
        results = rows
    }

    /// DEX-175: emits the `test_console_autorun_ready` automation row through the
    /// runner host's logger (the same non-preview JSONL sink the console's runs
    /// use), so Dex sees the seam engage the moment the sheet presents.
    func emitAutorunReadyLog(action: TestConsoleAutorunAction) {
        var fields: [String: AutomationLogValue] = [
            "ready_marker_id": .string(TestConsoleAutorunSeam.readyMarkerID),
            "action": .string(action.automationToken),
            "status": .string("ok")
        ]
        if let plan = action.autorunPlan {
            fields["plan"] = .string(plan.rawValue)
            fields["completed_marker_id"] = .string(
                TestConsoleAutorunSeam.completedMarkerID(for: plan)
            )
        } else if case let .runAll(plans) = action {
            fields["plan"] = .string("all")
            fields["plan_count"] = .string(String(plans.count))
            fields["completed_marker_id"] = .string(
                TestConsoleAutorunSeam.allCompletedMarkerID
            )
        }
        runnerHost.logAutomation("test_console_autorun_ready", fields: fields)
    }

    /// DEX-175: emits the `test_console_autorun_completed` automation row after
    /// the autorun plan finishes, carrying the plan and its outcome token.
    func emitAutorunCompletedLog(plan: BetaDeviceTestPlan) {
        runnerHost.logAutomation(
            "test_console_autorun_completed",
            fields: [
                "plan": .string(plan.rawValue),
                "outcome": .string(lastOutcomeDetail ?? ""),
                "completed_marker_id": .string(
                    TestConsoleAutorunSeam.completedMarkerID(for: plan)
                ),
                "status": .string("ok")
            ]
        )
    }

    /// Emitted once a `.runAll` autorun finishes the whole suite, carrying the
    /// plan count and the last outcome so Dex sees the suite terminate through
    /// the same JSONL sink as a single-plan completion.
    func emitAutorunAllCompletedLog(plans: [BetaDeviceTestPlan]) {
        runnerHost.logAutomation(
            "test_console_autorun_completed",
            fields: [
                "plan": .string("all"),
                "plan_count": .string(String(plans.count)),
                "outcome": .string(lastOutcomeDetail ?? ""),
                "completed_marker_id": .string(
                    TestConsoleAutorunSeam.allCompletedMarkerID
                ),
                "status": .string("ok")
            ]
        )
    }

    /// Reads the first manifest-listed `.jsonl` proof log (path-traversal safe
    /// by construction: manifest paths are run-directory-relative).
    private static func proofLogText(
        for manifest: BetaDeviceTestRunStore.Manifest,
        runDirectory: URL
    ) -> String? {
        for file in manifest.files where file.path.hasSuffix(".jsonl") {
            let url = runDirectory.appendingPathComponent(file.path, isDirectory: false)
            if let data = try? Data(contentsOf: url) {
                return String(decoding: data, as: UTF8.self)
            }
        }
        return nil
    }
}

/// Console root. Gates on the internal channel and otherwise shows the console.
struct TestConsoleRootView: View {
    private let appEnvironment = AppEnvironment.current
    /// DEX-175: the raw `TAPTION_TEST_CONSOLE_AUTORUN` flag value when the console
    /// was auto-opened by the launch seam, else nil for normal owner-tap use.
    var autorunFlagValue: String? = nil

    var body: some View {
        if appEnvironment.channel == .internalBuild {
            TestConsoleView(autorunFlagValue: autorunFlagValue)
        } else {
            TestConsoleUnavailableView(
                headline: "Taption Tests is unavailable",
                detail: "This console only runs on internal builds "
                    + "(current channel: \(appEnvironment.channel.rawValue))."
            )
        }
    }
}

struct TestConsoleView: View {
    @StateObject private var controller = TestConsoleController()
    /// DEX-175: raw autorun flag value threaded from the launch seam (nil for
    /// normal owner-tap use, which leaves every autorun path inert).
    var autorunFlagValue: String? = nil
    @State private var didStartAutorun = false
    /// The accessibility marker exposed on the console root. Starts at the ready
    /// marker while the autorun is active, then switches to the per-plan
    /// completion marker once the autorun plan finishes.
    @State private var autorunMarkerID = TestConsoleAutorunSeam.readyMarkerID

    /// The autorun action requested for this presentation (`.none` for normal
    /// owner use, since `autorunFlagValue` is nil then). The channel gate is
    /// already enforced upstream (launch modifier + `TestConsoleRootView`), so
    /// reaching here means the internal channel; only the flag needs parsing.
    private var autorunAction: TestConsoleAutorunAction {
        TestConsoleAutorunSeam.action(forFlagValue: autorunFlagValue)
    }

    private var autorunActive: Bool {
        autorunAction.presentsConsole
    }

    var body: some View {
        NavigationStack {
            List {
                buildHeaderSection
                if let detail = controller.lastOutcomeDetail {
                    Section("Last run") {
                        Text(detail).font(.footnote).monospaced()
                    }
                }
                if let preflight = controller.lastPreflight {
                    preflightSection(preflight)
                }
                planSections
                resultsSection
                macLaneSection
            }
            .navigationTitle("Taption Tests")
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Button {
                        Task { await controller.runAll() }
                    } label: {
                        if controller.isRunningAll {
                            ProgressView()
                        } else {
                            Text("Run all")
                        }
                    }
                    .disabled(controller.isBusy)
                }
            }
            .onAppear { controller.refreshResults() }
            .accessibilityIdentifier(autorunActive ? autorunMarkerID : "")
            .task { await runAutorunIfRequested() }
        }
    }

    /// DEX-175: drives one owner-free autorun through the REAL controller. Emits
    /// the ready row + stamps `test.console.ready` when the sheet appears; for a
    /// `.runPlan` action it reuses the existing `controller.runPlan(_:)` path,
    /// then emits the completed row + switches the marker to
    /// `test.console.autorun.completed.<plan>`. Guarded so it fires exactly once.
    private func runAutorunIfRequested() async {
        guard autorunActive, !didStartAutorun else { return }
        didStartAutorun = true
        controller.emitAutorunReadyLog(action: autorunAction)
        let plans = autorunAction.autorunPlans
        guard !plans.isEmpty else { return }
        for plan in plans {
            await controller.runPlan(plan)
            controller.emitAutorunCompletedLog(plan: plan)
        }
        if case .runAll = autorunAction {
            controller.emitAutorunAllCompletedLog(plans: plans)
            autorunMarkerID = TestConsoleAutorunSeam.allCompletedMarkerID
        } else if let plan = plans.last {
            autorunMarkerID = TestConsoleAutorunSeam.completedMarkerID(for: plan)
        }
    }

    private var buildHeaderSection: some View {
        Section {
            LabeledContent("Build tag", value: BuildInfo.buildTag)
            LabeledContent("Commit", value: BuildInfo.commitSHA)
            LabeledContent("App version", value: "\(AppVersion.bundleShortVersion) (\(AppVersion.bundleBuildNumber))")
        } header: {
            Text("Build under test")
        } footer: {
            Text("Runs write to Documents/TaptionTests on com.taption.tests. "
                + "Pull with: BUNDLE_ID=com.taption.tests Scripts/pull_taption_tests_runs.sh --latest")
        }
    }

    private func preflightSection(_ report: TestConsolePreflight.Report) -> some View {
        Section("Permission preflight (last run)") {
            ForEach(Array(report.rows.enumerated()), id: \.offset) { _, row in
                HStack {
                    Text(row.check).font(.subheadline)
                    Spacer()
                    Text(row.decision.token)
                        .font(.caption)
                        .foregroundStyle(row.decision.allowsRun ? Color.secondary : Color.red)
                }
                Text(row.decision.reason)
                    .font(.caption2)
                    .monospaced()
                    .foregroundStyle(.secondary)
            }
        }
    }

    private var planSections: some View {
        ForEach(Array(TestConsoleCatalog.PlanItem.Group.allCases.enumerated()), id: \.offset) { _, group in
            let items = TestConsoleCatalog.planItems.filter { $0.group == group }
            if !items.isEmpty {
                Section(group.rawValue) {
                    ForEach(Array(items.enumerated()), id: \.offset) { _, item in
                        planRow(item)
                    }
                }
            }
        }
    }

    private func planRow(_ item: TestConsoleCatalog.PlanItem) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(item.title).font(.headline)
                    Text(item.plan.rawValue).font(.caption2).monospaced().foregroundStyle(.secondary)
                }
                Spacer()
                Button("Run") {
                    Task { await controller.runPlan(item.plan) }
                }
                .buttonStyle(.borderedProminent)
                .disabled(controller.isBusy)
            }
            Text(item.summary).font(.footnote).foregroundStyle(.secondary)
            if controller.runningPlan == item.plan {
                HStack(spacing: 6) {
                    ProgressView()
                    Text("Running…").font(.caption)
                }
            }
        }
        .padding(.vertical, 2)
    }

    private var resultsSection: some View {
        Section("Results (from run store)") {
            if controller.results.isEmpty {
                Text("No runs recorded yet. Run a plan above.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            } else {
                ForEach(Array(controller.results.enumerated()), id: \.offset) { _, result in
                    resultRow(result)
                }
            }
        }
    }

    private func resultRow(_ result: TestConsoleResultsModel.RunResult) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack {
                Text(result.plan).font(.subheadline)
                Spacer()
                Text(verdictLabel(result.verdict))
                    .font(.caption).bold()
                    .foregroundStyle(verdictColor(result.verdict))
            }
            Text(result.runID).font(.caption2).monospaced().foregroundStyle(.secondary)
            Text("executed units: \(result.executedUnitCount) · artifacts: \(result.artifactCount)")
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
    }

    private var macLaneSection: some View {
        Section {
            ForEach(Array(TestConsoleCatalog.macLaneFlows.enumerated()), id: \.offset) { _, flow in
                VStack(alignment: .leading, spacing: 2) {
                    Text(flow.title).font(.subheadline)
                    Text(flow.reason).font(.caption2).foregroundStyle(.secondary)
                    Text(flow.macLaneHarness).font(.caption2).monospaced().foregroundStyle(.secondary)
                }
            }
        } header: {
            Text("Mac lane only (not runnable in-app)")
        } footer: {
            Text("These real-touch XCUI flows need a Mac driving XCUIApplication. "
                + "The console runs the in-app runner plans above, which re-express the underlying logic.")
        }
    }

    private func verdictLabel(_ verdict: TestConsoleResultsModel.Verdict) -> String {
        switch verdict {
        case .passed(let count): return "PASS (\(count))"
        case .failed: return "FAIL"
        case .aborted: return "ABORTED"
        case .zeroExecution: return "ZERO-EXEC"
        case .running: return "RUNNING"
        }
    }

    private func verdictColor(_ verdict: TestConsoleResultsModel.Verdict) -> Color {
        switch verdict {
        case .passed: return .green
        case .failed, .zeroExecution: return .red
        case .aborted: return .orange
        case .running: return .secondary
        }
    }
}

/// Shown when the console cannot run (release channel, or a non-DEBUG build via
/// the app entry's `#else`).
struct TestConsoleUnavailableView: View {
    let headline: String
    let detail: String

    var body: some View {
        VStack(spacing: 12) {
            Image(systemName: "xmark.seal")
                .font(.system(size: 44))
                .foregroundStyle(.secondary)
            Text(headline).font(.headline)
            Text(detail)
                .font(.footnote)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .padding()
    }
}
#endif
