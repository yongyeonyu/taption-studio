import Foundation

#if DEBUG

/// Pure results model for the Taption Tests console (KPD-151 slice ③).
///
/// The console renders past runs from the unified run store written by
/// `BetaDeviceTestRunStore` (slice ②):
///
///   Documents/TaptionTests/index.jsonl               one JSON line per run
///   Documents/TaptionTests/Runs/<run_id>/run.json    per-run manifest
///   Documents/TaptionTests/Runs/<run_id>/*.jsonl     mirrored proof logs
///
/// Everything here takes injected `Data`/`String` and never touches
/// `FileManager`, so it is unit-tested in `TaptionTests`. The console's view
/// layer does the disk reads and feeds the bytes in.
///
/// The executed-unit tally deliberately mirrors, field for field, the Python
/// zero-execution gate (`Scripts/taption_tests_zero_execution_gate.py`): an
/// executed unit is a `beta_device_test_assertion`, a
/// `beta_device_test_<stage>_completed` workflow event, or a
/// `beta_device_test_visual_snapshot` — never the terminal lifecycle markers.
/// This keeps the in-app verdict identical to the Mac-side gate so a run the
/// console calls PASS is the same run `pull_taption_tests_runs.sh` calls PASS.
public nonisolated enum TestConsoleResultsModel {
    public static let defaultMinimumExecutedUnits = 1

    // MARK: - Real-touch (XCUITest) latest results

    /// The real-touch lane runs on the host Mac (Apple constraint: an app
    /// cannot launch XCUITest by tapping its own icon). To keep RESULTS visible
    /// THROUGH the Taption Tests app — so outcomes remain available in-app,
    /// not only in a Mac terminal — the host run pushes the lane summary to
    /// `Documents/TaptionTests/real-touch-latest.json`. This parses that
    /// `{per_test:[{name|method|filter, outcome}]}` payload into a lowercased
    /// name → outcome map. Absent/invalid file → empty (tiles show no verdict).
    public static func parseRealTouchLatest(_ data: Data) -> [String: String] {
        guard let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let perTest = object["per_test"] as? [[String: Any]] else {
            return [:]
        }
        var map: [String: String] = [:]
        for entry in perTest {
            let outcome = (entry["outcome"] as? String) ?? "unknown"
            let identifiers = ["name", "method", "filter"].compactMap { key in
                let value = entry[key] as? String
                return value?.isEmpty == false ? value : nil
            }
            for identifier in identifiers {
                map[identifier.lowercased()] = outcome
            }
        }
        return map
    }

    /// Match a tile's `resultKey` (e.g. "PlaybackMotionUITests") against parsed
    /// real-touch results (whose keys are the run's filters/methods). Returns the
    /// outcome string, or nil when no result names contain the key.
    public static func realTouchOutcome(forKey key: String, in results: [String: String]) -> String? {
        let needle = key.lowercased()
        guard !needle.isEmpty else { return nil }
        for (name, outcome) in results where name.contains(needle) {
            return outcome
        }
        return nil
    }

    /// Encode an in-app real-touch RUN REQUEST. The operator selects tiles in
    /// the Taption Tests app; this writes the chosen keys to
    /// `Documents/TaptionTests/real-touch-requested.json`, which the host-side
    /// orchestrator pulls and runs EXACTLY (execution stays Mac-driven per
    /// Apple, but the selection is made THROUGH the app). Keys are the tile
    /// `resultKey`s (XCUITest class names).
    public static func encodeRealTouchRequest(selectedKeys: [String], nonce: String? = nil) -> Data {
        var payload: [String: Any] = ["requested": selectedKeys.sorted()]
        // A per-save nonce makes each request distinct so the host-side runner
        // can re-run even the same selection.
        if let nonce, !nonce.isEmpty {
            payload["nonce"] = nonce
        }
        return (try? JSONSerialization.data(
            withJSONObject: payload,
            options: [.sortedKeys, .prettyPrinted]
        )) ?? Data("{}".utf8)
    }

    /// Parse a real-touch request payload back into its requested keys (round-trip
    /// with `encodeRealTouchRequest`; also what the orchestrator reads).
    public static func parseRealTouchRequest(_ data: Data) -> [String] {
        guard let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let requested = object["requested"] as? [String] else {
            return []
        }
        return requested.filter { !$0.isEmpty }
    }

    // MARK: - index.jsonl

    /// Parses `index.jsonl` into its entries, newest last (file order). Blank
    /// and malformed lines are skipped so a single bad append never hides the
    /// rest of the history.
    public static func parseIndex(_ data: Data) -> [BetaDeviceTestRunStore.IndexEntry] {
        let text = String(decoding: data, as: UTF8.self)
        let decoder = JSONDecoder()
        var entries: [BetaDeviceTestRunStore.IndexEntry] = []
        for rawLine in text.split(separator: "\n", omittingEmptySubsequences: true) {
            let line = String(rawLine).trimmingCharacters(in: .whitespacesAndNewlines)
            guard !line.isEmpty else { continue }
            guard let entry = try? decoder.decode(
                BetaDeviceTestRunStore.IndexEntry.self,
                from: Data(line.utf8)
            ) else {
                continue
            }
            entries.append(entry)
        }
        return entries
    }

    /// Index entries sorted newest-first by `startedAt` (ISO8601 strings sort
    /// lexicographically in time order). Ties keep input order.
    public static func indexEntriesNewestFirst(
        _ entries: [BetaDeviceTestRunStore.IndexEntry]
    ) -> [BetaDeviceTestRunStore.IndexEntry] {
        entries.enumerated().sorted { lhs, rhs in
            if lhs.element.startedAt != rhs.element.startedAt {
                return lhs.element.startedAt > rhs.element.startedAt
            }
            return lhs.offset > rhs.offset
        }.map(\.element)
    }

    // MARK: - run.json

    public static func parseManifest(_ data: Data) -> BetaDeviceTestRunStore.Manifest? {
        try? JSONDecoder().decode(BetaDeviceTestRunStore.Manifest.self, from: data)
    }

    // MARK: - Executed-unit tally (mirrors the Python zero-execution gate)

    public static let assertionEvent = "beta_device_test_assertion"
    public static let visualSnapshotEvent = "beta_device_test_visual_snapshot"
    public static let workflowPrefix = "beta_device_test_"
    public static let workflowSuffix = "_completed"
    public static let terminalCompletedEvent = "beta_device_test_completed"
    public static let terminalFailedEvent = "beta_device_test_failed"
    public struct ExecutionTally: Equatable, Sendable {
        public var assertionCount = 0
        public var workflowCompletedCount = 0
        public var visualSnapshotCount = 0
        public var terminalCompletedCount = 0
        public var terminalFailedCount = 0
        public var recordCount = 0
        public var malformedLineCount = 0

        /// The gate's execution unit: assertions + non-terminal workflow
        /// completions + visual snapshots. Terminal markers are excluded on
        /// purpose — they appear even for a do-nothing run.
        public var executedUnitCount: Int {
            assertionCount + workflowCompletedCount + visualSnapshotCount
        }
    }

    /// True for `beta_device_test_<stage>_completed` but NOT the terminal
    /// `beta_device_test_completed` (matches `is_workflow_completed_event`).
    public static func isWorkflowCompletedEvent(_ event: String) -> Bool {
        event.hasPrefix(workflowPrefix)
            && event.hasSuffix(workflowSuffix)
            && event != terminalCompletedEvent
    }

    /// Tallies executed units from a proof-log JSONL string. Malformed lines
    /// are counted but never satisfy the gate.
    public static func tallyExecution(proofLogJSONL text: String) -> ExecutionTally {
        var tally = ExecutionTally()
        for rawLine in text.split(separator: "\n", omittingEmptySubsequences: true) {
            let line = String(rawLine).trimmingCharacters(in: .whitespacesAndNewlines)
            guard !line.isEmpty else { continue }
            guard let object = try? JSONSerialization.jsonObject(with: Data(line.utf8)),
                  let record = object as? [String: Any] else {
                tally.malformedLineCount += 1
                continue
            }
            tally.recordCount += 1
            guard let event = record["event"] as? String else { continue }
            switch event {
            case assertionEvent:
                tally.assertionCount += 1
            case visualSnapshotEvent:
                tally.visualSnapshotCount += 1
            case terminalCompletedEvent:
                tally.terminalCompletedCount += 1
            case terminalFailedEvent:
                tally.terminalFailedCount += 1
            default:
                if isWorkflowCompletedEvent(event) {
                    tally.workflowCompletedCount += 1
                }
            }
        }
        return tally
    }

    // MARK: - Console verdict

    /// The console's honest verdict for a run. `.passed` is the ONLY success:
    /// a completed run that executed zero units is `.zeroExecution`, never a
    /// green PASS — this is the in-app half of the zero-execution gate.
    public enum Verdict: Equatable, Sendable {
        case passed(executedUnitCount: Int)
        case failed(reason: String)
        case aborted(reason: String)
        /// Lifecycle reached "completed" but nothing actually executed.
        case zeroExecution(executedUnitCount: Int, minExecuted: Int)
        /// Run is still in flight (start manifest only, no ended_at).
        case running

        public var isSuccess: Bool {
            if case .passed = self { return true }
            return false
        }

        /// Stable machine-readable token for logs and the console badge.
        public var token: String {
            switch self {
            case .passed: return "passed"
            case .failed: return "failed"
            case .aborted: return "aborted"
            case .zeroExecution: return "zero_execution"
            case .running: return "running"
            }
        }
    }

    /// Folds the manifest's lifecycle outcome with the executed-unit tally into
    /// a single console verdict. A `nil` `endedAt` means the run is still
    /// in flight (start manifest not yet overwritten).
    public static func verdict(
        outcome: BetaDeviceTestRunStore.Outcome,
        endedAt: String?,
        executedUnitCount: Int,
        minExecuted: Int = defaultMinimumExecutedUnits
    ) -> Verdict {
        if endedAt == nil {
            return .running
        }
        switch outcome.status {
        case .failed:
            return .failed(reason: outcome.reason ?? "beta_device_test_failed")
        case .aborted:
            return .aborted(reason: outcome.reason ?? "no_terminal_event")
        case .completed:
            if executedUnitCount >= minExecuted {
                return .passed(executedUnitCount: executedUnitCount)
            }
            return .zeroExecution(
                executedUnitCount: executedUnitCount,
                minExecuted: minExecuted
            )
        }
    }

    /// One fully-resolved row for the console's results list. Built by the view
    /// layer from an index entry, its manifest, and its proof-log text.
    public struct RunResult: Equatable, Sendable, Identifiable {
        public let runID: String
        public let plan: String
        public let startedAt: String
        public let endedAt: String?
        public let verdict: Verdict
        public let executedUnitCount: Int
        public let artifactCount: Int

        public var id: String { runID }
    }

    /// Resolves a run row from its manifest and (optional) mirrored proof-log
    /// text. When the proof log is unavailable the executed-unit count is 0, so
    /// a "completed" run with a missing proof log is honestly `.zeroExecution`,
    /// never a PASS (fails closed, exactly like the Python gate).
    public static func runResult(
        manifest: BetaDeviceTestRunStore.Manifest,
        proofLogJSONL: String?,
        minExecuted: Int = defaultMinimumExecutedUnits
    ) -> RunResult {
        let tally = proofLogJSONL.map { tallyExecution(proofLogJSONL: $0) } ?? ExecutionTally()
        let executed = tally.executedUnitCount
        return RunResult(
            runID: manifest.runID,
            plan: manifest.plan,
            startedAt: manifest.startedAt,
            endedAt: manifest.endedAt,
            verdict: verdict(
                outcome: manifest.outcome,
                endedAt: manifest.endedAt,
                executedUnitCount: executed,
                minExecuted: minExecuted
            ),
            executedUnitCount: executed,
            artifactCount: manifest.files.count
        )
    }
}
#endif
