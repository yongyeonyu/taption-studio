import Foundation
import SwiftUI

// DEX-175: Owner-free UI autorun seam for the "Taption Tests" console.
//
// Build 141 installed the Test Console into the main app (Settings > Internal >
// Test Console, KPD-174). The runner/store/pull plumbing is already owner-free,
// but there was no owner-free way to *open the console UI sheet and press a
// plan*, so UI reachability could not be closed without owner taps.
//
// This seam adds a DEBUG-only, internal-channel-gated launch flag
// (`TAPTION_TEST_CONSOLE_AUTORUN`) that:
//   - `=open`            -> opens the real console sheet, no run
//   - `=first`           -> opens + autoruns the first catalog plan
//   - `=all`             -> opens + autoruns EVERY catalog plan in order
//                           (one owner-free run of the whole suite; stamps
//                           `test.console.autorun.completed.all` when done)
//   - `=<planRawValue>`  -> opens + autoruns exactly that catalog plan
//   - unknown value      -> opens the sheet only (documented safe fallback:
//                           UI reachability is still exercised, no run attempted)
//   - absent / empty     -> no-op (normal owner flow, sheet never auto-opens)
//
// The console is presented via the REAL `TestConsoleRootView` from a top-level
// launch hook (`TestConsoleAutorunModifier`, attached at the ContentView root,
// mirroring the Help-screenshot marker attach) because the console sheet lives
// inside `EditorSettingsPopupView`, which is not on screen at launch. The
// console itself (`TestConsoleView`) drives the run through the existing
// `TestConsoleController.runPlan(_:)` path — no run logic is duplicated — and
// publishes stable accessibility markers plus `logAutomation` JSONL rows so Dex
// can launch -> wait-for-marker -> observe -> pull without owner involvement.
//
// The whole seam is `#if DEBUG`, and every entry re-checks the internal channel
// (`AppChannel.internalBuild`), so a release build never auto-opens the console,
// never publishes a marker, and never emits a row: the modifier compiles to an
// inert passthrough and `TestConsoleRootView` is not compiled at all.

// MARK: - Pure decision logic (nonisolated, testable, no view/actor state)

#if DEBUG
/// What the launch flag asks the seam to do, independent of gating.
nonisolated enum TestConsoleAutorunAction: Equatable, Sendable {
    /// No auto-open (flag absent/empty, or gate not satisfied).
    case none
    /// Open the console sheet only; do not run a plan.
    case openOnly
    /// Open the console sheet and autorun exactly this catalogued plan.
    case runPlan(BetaDeviceTestPlan)
    /// Open the console sheet and autorun every catalogued plan in order.
    case runAll([BetaDeviceTestPlan])

    /// The single plan this action will autorun, or nil for
    /// `none`/`openOnly`/`runAll` (use `autorunPlans` for the full list).
    var autorunPlan: BetaDeviceTestPlan? {
        if case let .runPlan(plan) = self { return plan }
        return nil
    }

    /// The ordered plans this action will autorun: `[plan]` for `.runPlan`, the
    /// full list for `.runAll`, empty for `none`/`openOnly`. Lets the view drive
    /// one or many runs through a single loop.
    var autorunPlans: [BetaDeviceTestPlan] {
        switch self {
        case .none, .openOnly: return []
        case let .runPlan(plan): return [plan]
        case let .runAll(plans): return plans
        }
    }

    /// Whether the action should present the console sheet at launch.
    var presentsConsole: Bool {
        self != .none
    }

    /// Stable diagnostic token for the automation row.
    var automationToken: String {
        switch self {
        case .none: return "none"
        case .openOnly: return "open_only"
        case .runPlan: return "run_plan"
        case .runAll: return "run_all"
        }
    }
}

nonisolated enum TestConsoleAutorunSeam {
    /// Launch environment key that requests the autorun seam.
    static let requestEnvironmentKey = "TAPTION_TEST_CONSOLE_AUTORUN"
    /// Flag value that opens the sheet without running a plan.
    static let openValue = "open"
    /// Flag value that opens the sheet and runs the first catalog plan.
    static let firstValue = "first"
    /// Flag value that opens the sheet and runs every catalog plan in order.
    static let allValue = "all"

    /// Accessibility identifier stamped on the console root once the autorun
    /// sheet is presented. Dex waits on this before observing.
    static let readyMarkerID = "test.console.ready"
    /// Prefix for the per-plan completion marker
    /// (`test.console.autorun.completed.<planRawValue>`).
    static let completedMarkerPrefix = "test.console.autorun.completed."
    /// Completion marker id stamped once a `.runAll` autorun finishes every plan.
    static let allCompletedMarkerID = "test.console.autorun.completed.all"

    /// Deterministic completion marker id derived purely from the plan, so a plan
    /// value cannot silently drift away from its marker.
    static func completedMarkerID(for plan: BetaDeviceTestPlan) -> String {
        completedMarkerPrefix + plan.rawValue
    }

    /// Pure parse of the flag value into an action. Does NOT apply the channel
    /// gate — callers combine with `shouldAutorun(channel:)` (or use
    /// `resolvedAction(forFlagValue:channel:)`).
    ///
    /// Fallbacks: absent/empty -> `.none`; `open` -> `.openOnly`; `first` ->
    /// first catalog plan (or `.openOnly` if the catalog is somehow empty);
    /// `all` -> every catalog plan (`.runAll`, or `.openOnly` if empty); an
    /// exact catalogued plan raw value -> `.runPlan`; any other (unknown) value
    /// -> `.openOnly` (documented safe fallback — still exercises UI reachability
    /// without attempting an unknown run).
    static func action(forFlagValue rawValue: String?) -> TestConsoleAutorunAction {
        guard let trimmed = rawValue?.trimmingCharacters(in: .whitespacesAndNewlines),
              !trimmed.isEmpty else {
            return .none
        }
        if trimmed == openValue {
            return .openOnly
        }
        if trimmed == firstValue {
            guard let first = TestConsoleCatalog.allPlans.first else { return .openOnly }
            return .runPlan(first)
        }
        if trimmed == allValue {
            let plans = TestConsoleCatalog.allPlans
            guard !plans.isEmpty else { return .openOnly }
            return .runAll(plans)
        }
        if let plan = BetaDeviceTestPlan(rawValue: trimmed),
           TestConsoleCatalog.allPlans.contains(plan) {
            return .runPlan(plan)
        }
        // Unknown plan value: open-only so UI reachability is still closed.
        return .openOnly
    }

    /// Gate predicate: the seam only ever acts on the internal build channel —
    /// the SAME runtime condition the Test Console entry
    /// (`EditorSettingsPopupView.shouldShowTestConsoleEntry`) and the runner
    /// (`ContentViewModel.runBetaDeviceTestPlanFromConsole`) use. Paired with the
    /// compile-time `#if DEBUG` guard on this whole file, the seam can act only
    /// where the console can run, and never in a release build.
    static func shouldAutorun(channel: AppChannel) -> Bool {
        channel == .internalBuild
    }

    /// Combined decision honoring both the flag and the channel gate.
    static func resolvedAction(
        forFlagValue rawValue: String?,
        channel: AppChannel
    ) -> TestConsoleAutorunAction {
        guard shouldAutorun(channel: channel) else { return .none }
        return action(forFlagValue: rawValue)
    }
}
#endif

// MARK: - Launch presenter (top-level, ContentView-root attach; release-inert)

/// Presents the REAL `TestConsoleRootView` at launch when
/// `TAPTION_TEST_CONSOLE_AUTORUN` is set on an internal DEBUG build. Attached at
/// the ContentView root (mirroring `HelpScreenshotScenarioMarkerModifier`)
/// because the console sheet normally lives inside `EditorSettingsPopupView`,
/// which is not on screen at launch. Release builds compile the `#else`
/// passthrough — no auto-open, no state, fully inert.
struct TestConsoleAutorunModifier: ViewModifier {
    let channel: AppChannel

    #if DEBUG
    @State private var isPresented = false
    @State private var requestedFlagValue: String?
    @State private var didEvaluate = false

    func body(content: Content) -> some View {
        content
            .onAppear { evaluateOnce() }
            .sheet(isPresented: $isPresented) {
                TestConsoleRootView(autorunFlagValue: requestedFlagValue)
            }
    }

    private func evaluateOnce() {
        guard !didEvaluate else { return }
        didEvaluate = true
        let environment = ProcessInfo.processInfo.environment
        let rawValue = environment[TestConsoleAutorunSeam.requestEnvironmentKey]
        let action = TestConsoleAutorunSeam.resolvedAction(
            forFlagValue: rawValue,
            channel: channel
        )
        guard action.presentsConsole, let rawValue, !rawValue.isEmpty else { return }
        requestedFlagValue = rawValue
        isPresented = true
    }
    #else
    func body(content: Content) -> some View {
        content
    }
    #endif
}
