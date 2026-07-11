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
    /// DEX-178 fix #3: default per-plan wall-clock cap for a `.runAll` autorun, so
    /// one hanging plan cannot stall the whole owner-free sweep. Generous because a
    /// real recognition over the tiny fixture is fast; this is only a backstop.
    static let autorunPerPlanTimeoutSeconds: TimeInterval = 240

    /// DEX-194: the large-model STT repro runs a REAL large_multilingual
    /// recognition over the bundled speech sample, which legitimately takes ~276s
    /// on device — past the 240s default backstop, which would record it `blocked`.
    /// Give only that one long plan a longer bound; every other plan keeps the
    /// tight 240s cap so a genuine hang is still caught quickly.
    static let autorunLargeSTTPlanTimeoutSeconds: TimeInterval = 360

    /// Per-plan wall-clock cap for a `.runAll` autorun. Only the long large-model
    /// STT recognition plan gets the extended bound; all other plans use the tight
    /// default backstop.
    static func autorunPerPlanTimeout(for plan: BetaDeviceTestPlan) -> TimeInterval {
        switch plan {
        case .sttLargeDocumentPickerRepro:
            return autorunLargeSTTPlanTimeoutSeconds
        default:
            return autorunPerPlanTimeoutSeconds
        }
    }

    /// DEX-178 fix #3: fail-closed per-plan verdict for the run-all aggregate.
    enum AutorunPlanResult: Equatable, Sendable {
        case passed
        case failed
        case blocked
    }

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

    /// Live run-all progress, surfaced so the owner can SEE the sweep executing
    /// (not just an idle window). Updated as each plan finalizes.
    @Published var autorunTotalCount = 0
    @Published var autorunCompletedCount = 0
    @Published var autorunPassCount = 0
    @Published var autorunFailCount = 0
    @Published var autorunBlockedCount = 0

    /// Resets the live progress tally and marks a run-all sweep active.
    func beginAutorunProgress(total: Int) {
        autorunTotalCount = total
        autorunCompletedCount = 0
        autorunPassCount = 0
        autorunFailCount = 0
        autorunBlockedCount = 0
        isRunningAll = true
    }

    /// Records one finished plan into the live tally (drives the progress UI).
    func recordAutorunProgress(_ result: AutorunPlanResult) {
        autorunCompletedCount += 1
        switch result {
        case .passed: autorunPassCount += 1
        case .failed: autorunFailCount += 1
        case .blocked: autorunBlockedCount += 1
        }
    }

    /// Marks the run-all sweep finished.
    func endAutorunProgress() {
        isRunningAll = false
    }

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
        beginAutorunProgress(total: TestConsoleCatalog.allPlans.count)
        defer { endAutorunProgress() }
        for plan in TestConsoleCatalog.allPlans {
            runningPlan = plan
            let outcome = await runnerHost.runBetaDeviceTestPlanFromConsole(plan: plan)
            lastPreflight = outcome.preflight
            lastOutcomeDetail = "\(plan.rawValue): \(outcome.status.rawValue)"
                + (outcome.detail.map { " (\($0))" } ?? "")
            runningPlan = nil
            switch outcome.status {
            case .completed: recordAutorunProgress(.passed)
            case .failed, .aborted: recordAutorunProgress(.failed)
            case .blocked: recordAutorunProgress(.blocked)
            }
            refreshResults()
        }
    }

    /// DEX-178 fix #3: runs one autorun plan bounded by a per-plan timeout. A
    /// hang is capped: the watchdog cancels the run task (its cooperative
    /// `Task.sleep` awaits then unwind quickly), and the plan is recorded
    /// `blocked` so the sweep continues and still emits an aggregate. Reuses the
    /// existing runner + run-store outcome mapping; does not touch single-plan
    /// autorun (`runPlan`).
    func runAutorunPlanBounded(_ plan: BetaDeviceTestPlan) async -> AutorunPlanResult {
        guard runningPlan == nil else { return .blocked }
        runningPlan = plan
        defer { runningPlan = nil }

        let timeout = Self.autorunPerPlanTimeout(for: plan)
        let work = Task { @MainActor in
            await self.runnerHost.runBetaDeviceTestPlanFromConsole(plan: plan)
        }
        let watchdog = Task {
            try? await Task.sleep(nanoseconds: UInt64(timeout * 1_000_000_000))
            work.cancel()
        }
        let startedAt = ProcessInfo.processInfo.systemUptime
        let outcome = await work.value
        watchdog.cancel()
        let elapsed = ProcessInfo.processInfo.systemUptime - startedAt

        lastPreflight = outcome.preflight
        refreshResults()

        if elapsed >= timeout {
            lastOutcomeDetail = "\(plan.rawValue): blocked (timed_out)"
            return .blocked
        }
        lastOutcomeDetail = "\(plan.rawValue): \(outcome.status.rawValue)"
            + (outcome.detail.map { " (\($0))" } ?? "")
        switch outcome.status {
        case .completed:
            return .passed
        case .failed, .aborted:
            return .failed
        case .blocked:
            return .blocked
        }
    }

    /// DEX-178 fix #3: emits the fail-closed run-all aggregate row carrying the
    /// pass/fail/blocked counts and an overall status that is `ok` ONLY when
    /// nothing failed or was blocked/timed-out. Emitted through the same JSONL
    /// sink as the other autorun rows, and always emitted (the per-plan timeout
    /// guarantees the loop terminates), so Dex always gets an honest tally.
    func emitAutorunAllAggregate(
        plans: [BetaDeviceTestPlan],
        passCount: Int,
        failCount: Int,
        blockedCount: Int
    ) {
        let overallOK = failCount == 0 && blockedCount == 0
        runnerHost.logAutomation(
            "test_console_autorun_aggregate",
            fields: [
                "plan": .string("all"),
                "plan_total": .int(plans.count),
                "pass_count": .int(passCount),
                "fail_count": .int(failCount),
                "blocked_count": .int(blockedCount),
                "completed_marker_id": .string(TestConsoleAutorunSeam.allCompletedMarkerID),
                "status": .string(overallOK ? "ok" : "failed")
            ]
        )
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
    /// Dismisses the presented console sheet (used to auto-close after autorun).
    @Environment(\.dismiss) private var dismiss
    /// DEX-175: raw autorun flag value threaded from the launch seam (nil for
    /// normal owner-tap use, which leaves every autorun path inert).
    var autorunFlagValue: String? = nil
    @State private var didStartAutorun = false
    /// The accessibility marker exposed on the console root. Starts at the ready
    /// marker while the autorun is active, then switches to the per-plan
    /// completion marker once the autorun plan finishes.
    @State private var autorunMarkerID = TestConsoleAutorunSeam.readyMarkerID
    /// KPD-225: latest real-touch (XCUITest) outcomes pushed into the app
    /// container by Dex's run, so the tiles show pass/fail READ IN-APP.
    @State private var realTouchResults: [String: String] = [:]
    /// KPD-226: real-touch tiles KPD/Dex selected in-app; saved as a run request
    /// Dex's Mac orchestrator services (execution stays Mac-driven per Apple).
    @State private var selectedRealTouch: Set<String> = []
    @State private var realTouchRequestMessage: String?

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

    /// Live, prominent progress while a run is executing so the owner can SEE
    /// tests running (not just an idle console window). Shows the current plan,
    /// the run-all completed/total count, and a running pass/fail/blocked tally.
    @ViewBuilder private var liveProgressSection: some View {
        if controller.isBusy {
            Section("Running") {
                HStack(spacing: 10) {
                    ProgressView()
                    VStack(alignment: .leading, spacing: 2) {
                        if controller.autorunTotalCount > 0 {
                            Text("Running all — \(controller.autorunCompletedCount)/\(controller.autorunTotalCount)")
                                .font(.headline)
                            Text("✓ \(controller.autorunPassCount)   ✗ \(controller.autorunFailCount)   ⏭︎ \(controller.autorunBlockedCount)")
                                .font(.subheadline)
                                .monospaced()
                        }
                        if let plan = controller.runningPlan {
                            Text("Now: \(plan.rawValue)")
                                .font(.caption)
                                .monospaced()
                                .foregroundStyle(Color.secondary)
                                .accessibilityIdentifier("test.console.running.plan")
                        }
                    }
                }
                .accessibilityIdentifier("test.console.live.progress")
            }
        }
    }

    var body: some View {
        NavigationStack {
            List {
                buildHeaderSection
                liveProgressSection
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
                        Task {
                            await controller.runAll()
                            // KPD-212 (owner): auto-close the window when the
                            // manual full run finishes. runAll() awaits every
                            // plan's finalization before returning, so the
                            // run-store rows are durable before we dismiss —
                            // unlike the env-autorun path (DEX-195) this cannot
                            // abort an unfinished run.
                            dismiss()
                        }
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
            .onAppear {
                controller.refreshResults()
                realTouchResults = Self.loadRealTouchResults()
            }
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
        if case .runAll = autorunAction {
            // DEX-178 fix #3: bound each plan with a per-plan timeout and tally a
            // fail-closed aggregate so one hanging/failed plan cannot stall or
            // silence the whole owner-free sweep.
            var passCount = 0
            var failCount = 0
            var blockedCount = 0
            // Publish live progress so the owner SEES the sweep executing.
            controller.beginAutorunProgress(total: plans.count)
            defer { controller.endAutorunProgress() }
            for plan in plans {
                let result = await controller.runAutorunPlanBounded(plan)
                controller.recordAutorunProgress(result)
                switch result {
                case .passed:
                    passCount += 1
                case .failed:
                    failCount += 1
                case .blocked:
                    blockedCount += 1
                }
                controller.emitAutorunCompletedLog(plan: plan)
            }
            controller.emitAutorunAllAggregate(
                plans: plans,
                passCount: passCount,
                failCount: failCount,
                blockedCount: blockedCount
            )
            controller.emitAutorunAllCompletedLog(plans: plans)
            autorunMarkerID = TestConsoleAutorunSeam.allCompletedMarkerID
        } else {
            // Single-plan autorun: unchanged behavior.
            for plan in plans {
                await controller.runPlan(plan)
                controller.emitAutorunCompletedLog(plan: plan)
            }
            if let plan = plans.last {
                autorunMarkerID = TestConsoleAutorunSeam.completedMarkerID(for: plan)
            }
        }
        // KPD-212 (DEX-195): do NOT auto-dismiss here. This is the env-driven
        // autorun path Dex uses; dismissing tore the sheet down before the
        // runner finalized the run-store row and completion marker, aborting the
        // run (`run_did_not_finish`). Dex needs the console to persist until it
        // has observed the marker and pulled. Owner-facing auto-close lives on
        // the manual "Run all" button (owner never hits this env path).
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
                HStack(alignment: .top, spacing: 12) {
                    Image(systemName: flow.iconSystemName)
                        .font(.title3)
                        .frame(width: 30, height: 30)
                        .foregroundStyle(flow.isOwnerPain ? Color.accentColor : Color.secondary)
                        .background(
                            RoundedRectangle(cornerRadius: 7)
                                .fill((flow.isOwnerPain ? Color.accentColor : Color.secondary).opacity(0.12))
                        )
                        .accessibilityIdentifier("tile.real_touch.\(flow.id)")
                        .overlay(alignment: .topTrailing) {
                            if !flow.resultKey.isEmpty, selectedRealTouch.contains(flow.resultKey) {
                                Image(systemName: "checkmark.circle.fill")
                                    .font(.caption2)
                                    .foregroundStyle(Color.accentColor)
                            }
                        }
                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 6) {
                            Text(flow.title).font(.subheadline)
                            if flow.isOwnerPain {
                                Text("real touch")
                                    .font(.caption2).bold()
                                    .padding(.horizontal, 5).padding(.vertical, 1)
                                    .background(Capsule().fill(Color.accentColor.opacity(0.16)))
                                    .foregroundStyle(Color.accentColor)
                            }
                            if let outcome = realTouchOutcome(for: flow) {
                                Text(outcome.uppercased())
                                    .font(.caption2).bold()
                                    .padding(.horizontal, 5).padding(.vertical, 1)
                                    .background(Capsule().fill(realTouchOutcomeColor(outcome).opacity(0.18)))
                                    .foregroundStyle(realTouchOutcomeColor(outcome))
                                    .accessibilityIdentifier("tile.real_touch.\(flow.id).outcome")
                            }
                        }
                        Text(flow.reason).font(.caption2).foregroundStyle(.secondary)
                        Text(flow.macLaneHarness).font(.caption2).monospaced().foregroundStyle(.secondary)
                    }
                    Spacer(minLength: 0)
                }
                .padding(.vertical, 2)
                .contentShape(Rectangle())
                .onTapGesture { toggleRealTouchSelection(flow) }
            }

            if TestConsoleCatalog.macLaneFlows.contains(where: { !$0.resultKey.isEmpty }) {
                Button {
                    saveRealTouchRequest()
                } label: {
                    Label(
                        selectedRealTouch.isEmpty
                            ? "Tap tiles to select, then save a run request"
                            : "Save run request (\(selectedRealTouch.count) selected)",
                        systemImage: "square.and.arrow.up"
                    )
                }
                .disabled(selectedRealTouch.isEmpty)
                .accessibilityIdentifier("button.real_touch.save_request")
                if let message = realTouchRequestMessage {
                    Text(message).font(.caption2).foregroundStyle(.secondary)
                }
            }
        } header: {
            Text("Real-touch (XCUITest) lane")
        } footer: {
            Text("Select tiles here to REQUEST a real-touch run, then Dex's Mac "
                + "orchestrator (`REQUEST_FROM_APP=1 run_all_taption_tests.sh`) runs "
                + "exactly those and pushes results back — each tile then shows its "
                + "latest outcome. Apple does not let an app tap its own icon to "
                + "launch XCUITest, so execution stays Mac-driven; selection and "
                + "results happen through this app.")
        }
    }

    private func realTouchOutcome(for flow: TestConsoleCatalog.MacLaneFlow) -> String? {
        guard !flow.resultKey.isEmpty else { return nil }
        return TestConsoleResultsModel.realTouchOutcome(forKey: flow.resultKey, in: realTouchResults)
    }

    private func realTouchOutcomeColor(_ outcome: String) -> Color {
        switch outcome.lowercased() {
        case "passed": return .green
        case "failed": return .red
        case "skipped": return .orange
        default: return .secondary
        }
    }

    private func toggleRealTouchSelection(_ flow: TestConsoleCatalog.MacLaneFlow) {
        guard !flow.resultKey.isEmpty else { return }
        if selectedRealTouch.contains(flow.resultKey) {
            selectedRealTouch.remove(flow.resultKey)
        } else {
            selectedRealTouch.insert(flow.resultKey)
        }
        realTouchRequestMessage = nil
    }

    /// KPD-226: write the selected real-touch tiles as a run request into the app
    /// container. Dex's Mac orchestrator pulls
    /// `Documents/TaptionTests/real-touch-requested.json` and runs EXACTLY these
    /// (`REQUEST_FROM_APP=1 run_all_taption_tests.sh`) — the selection is made
    /// THROUGH the app; only the Apple-mandated execution stays Mac-driven.
    private func saveRealTouchRequest() {
        guard !selectedRealTouch.isEmpty,
              let documents = FileManager.default.urls(
                  for: .documentDirectory, in: .userDomainMask
              ).first else { return }
        let dir = documents.appendingPathComponent("TaptionTests", isDirectory: true)
        let url = dir.appendingPathComponent("real-touch-requested.json", isDirectory: false)
        let data = TestConsoleResultsModel.encodeRealTouchRequest(
            selectedKeys: Array(selectedRealTouch),
            nonce: UUID().uuidString
        )
        do {
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            try data.write(to: url, options: .atomic)
            realTouchRequestMessage = "Saved request for \(selectedRealTouch.count) test(s). "
                + "Dex's next run (REQUEST_FROM_APP=1) will run exactly these and push results back."
        } catch {
            realTouchRequestMessage = "Could not save request: \(error.localizedDescription)"
        }
    }

    /// Reads the real-touch results Dex's run pushed to
    /// `Documents/TaptionTests/real-touch-latest.json` (absent → empty).
    static func loadRealTouchResults() -> [String: String] {
        guard let documents = FileManager.default.urls(
            for: .documentDirectory, in: .userDomainMask
        ).first else { return [:] }
        let url = documents
            .appendingPathComponent("TaptionTests", isDirectory: true)
            .appendingPathComponent("real-touch-latest.json", isDirectory: false)
        guard let data = try? Data(contentsOf: url) else { return [:] }
        return TestConsoleResultsModel.parseRealTouchLatest(data)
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
