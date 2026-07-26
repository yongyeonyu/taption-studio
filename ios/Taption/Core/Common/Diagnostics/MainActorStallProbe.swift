import Foundation
import QuartzCore

/// How bad one main-run-loop pass was relative to the interaction budget.
nonisolated enum MainActorStallSeverity: String, Equatable, Sendable {
    case withinBudget = "within_budget"
    case missedFrame = "missed_frame"
    case stall = "stall"
}

/// Pure classification/attribution rules for main-thread busy passes.
///
/// Owner 2026-07-25: the drag summary reported `touch_visual_callback_gap_max_ms`
/// up to 155 ms without ever naming what held the main actor. Guessing the cause
/// is not allowed, so the gap is now measured as "how long did one main run-loop
/// pass stay busy" and attributed to the widest instrumented scope that was open
/// during that pass. When no scope covers the pass, the row says `unattributed`
/// rather than blaming the nearest suspect.
nonisolated enum MainActorStallAttributionPolicy {
    static let unattributedLabel = "unattributed"
    static let idleLabel = "none"
    /// A scope must cover at least this share of the pass to own it outright.
    static let dominantScopeCoverage = 0.5

    static func severity(
        busyMilliseconds: Double,
        budgetMilliseconds: Double,
        stallMilliseconds: Double
    ) -> MainActorStallSeverity {
        guard busyMilliseconds.isFinite else { return .withinBudget }
        if busyMilliseconds >= max(budgetMilliseconds, stallMilliseconds) {
            return .stall
        }
        return busyMilliseconds > budgetMilliseconds ? .missedFrame : .withinBudget
    }

    static func attribution(
        dominantScope: String?,
        dominantScopeMilliseconds: Double,
        busyMilliseconds: Double,
        coverage: Double = dominantScopeCoverage
    ) -> String {
        guard let dominantScope, !dominantScope.isEmpty, dominantScopeMilliseconds > 0 else {
            return unattributedLabel
        }
        guard busyMilliseconds > 0 else { return dominantScope }
        let requiredCoverage = busyMilliseconds * max(0, min(1, coverage))
        return dominantScopeMilliseconds >= requiredCoverage
            ? dominantScope
            : "\(dominantScope)+\(unattributedLabel)"
    }

    /// Main-thread time in the pass that no instrumented scope explains.
    static func unattributedMilliseconds(
        busyMilliseconds: Double,
        coveredMilliseconds: Double
    ) -> Double {
        guard busyMilliseconds.isFinite, coveredMilliseconds.isFinite else { return 0 }
        return max(0, busyMilliseconds - max(0, coveredMilliseconds))
    }
}

/// Aggregate of every main-run-loop pass observed inside one gesture.
nonisolated struct MainActorStallSnapshot: Equatable, Sendable {
    var passCount = 0
    var busyMaxMilliseconds = 0.0
    var busyTotalMilliseconds = 0.0
    var overBudgetPassCount = 0
    var stallPassCount = 0
    var worstAttribution = MainActorStallAttributionPolicy.idleLabel
    var worstScopeMilliseconds = 0.0
    var worstUnattributedMilliseconds = 0.0

    var hasObservation: Bool { passCount > 0 }
}

/// Pure accumulator so the aggregation is provable without a run loop.
nonisolated struct MainActorStallAccumulator: Equatable, Sendable {
    private(set) var snapshot = MainActorStallSnapshot()

    mutating func recordPass(
        busyMilliseconds: Double,
        dominantScope: String?,
        dominantScopeMilliseconds: Double,
        coveredMilliseconds: Double,
        budgetMilliseconds: Double,
        stallMilliseconds: Double
    ) {
        guard busyMilliseconds.isFinite, busyMilliseconds >= 0 else { return }
        snapshot.passCount += 1
        snapshot.busyTotalMilliseconds += busyMilliseconds
        let severity = MainActorStallAttributionPolicy.severity(
            busyMilliseconds: busyMilliseconds,
            budgetMilliseconds: budgetMilliseconds,
            stallMilliseconds: stallMilliseconds
        )
        switch severity {
        case .withinBudget:
            break
        case .missedFrame:
            snapshot.overBudgetPassCount += 1
        case .stall:
            snapshot.overBudgetPassCount += 1
            snapshot.stallPassCount += 1
        }
        guard busyMilliseconds > snapshot.busyMaxMilliseconds else { return }
        snapshot.busyMaxMilliseconds = busyMilliseconds
        snapshot.worstScopeMilliseconds = max(0, dominantScopeMilliseconds)
        snapshot.worstAttribution = MainActorStallAttributionPolicy.attribution(
            dominantScope: dominantScope,
            dominantScopeMilliseconds: dominantScopeMilliseconds,
            busyMilliseconds: busyMilliseconds
        )
        snapshot.worstUnattributedMilliseconds = MainActorStallAttributionPolicy.unattributedMilliseconds(
            busyMilliseconds: busyMilliseconds,
            coveredMilliseconds: coveredMilliseconds
        )
    }
}

/// Measures how long the main run loop stays busy inside a gesture, and names
/// the instrumented scope responsible for the worst pass.
///
/// Armed only while a timeline gesture is in flight, so an idle app pays
/// nothing. While armed the cost is two `CACurrentMediaTime()` reads per run
/// loop pass plus one per instrumented scope.
@MainActor
final class MainActorStallProbe {
    static let shared = MainActorStallProbe()

    /// Bounded so a pathological gesture cannot grow the per-pass table.
    private static let maximumTrackedScopesPerPass = 12

    /// Scope names stay `StaticString` all the way to the log row. Building a
    /// `String` per scope would put an allocation on every drag frame — the exact
    /// class of per-frame cost this probe exists to find.
    private struct OpenScope {
        let key: UnsafeRawPointer
        let name: StaticString
        let startedUptime: CFTimeInterval
    }

    private struct PassScope {
        let key: UnsafeRawPointer
        let name: StaticString
        var milliseconds: Double
    }

    private var observer: CFRunLoopObserver?
    private var accumulator = MainActorStallAccumulator()
    private var openScopes: [OpenScope] = []
    private var passScopes: [PassScope] = []
    private var passStartedUptime: CFTimeInterval = 0
    /// True only after the run-loop observer has witnessed the beginning of a
    /// real pass. A touch can remain down while the run loop sleeps; charging
    /// begin→end as one pass falsely reported 0.8–2.6 second "main stalls" in
    /// the attached device log even when each visual callback took ~2.8 ms.
    private var isPassOpen = false
    private var budgetMilliseconds = InteractionFrameBudgetPolicy.budgetMilliseconds()
    private var stallMilliseconds = InteractionFrameBudgetPolicy.stallMilliseconds
    private(set) var isArmed = false

    private init() {}

    /// Starts a measurement window. Re-arming an already-armed probe restarts it,
    /// which keeps a cancelled gesture from leaking its passes into the next one.
    func begin(
        budgetMilliseconds: Double = InteractionFrameBudgetPolicy.budgetMilliseconds(),
        stallMilliseconds: Double = InteractionFrameBudgetPolicy.stallMilliseconds,
        now: CFTimeInterval = CACurrentMediaTime()
    ) {
        self.budgetMilliseconds = budgetMilliseconds
        self.stallMilliseconds = stallMilliseconds
        accumulator = MainActorStallAccumulator()
        openScopes.removeAll(keepingCapacity: true)
        passScopes.removeAll(keepingCapacity: true)
        passStartedUptime = now
        isPassOpen = false
        isArmed = true
        installObserverIfNeeded()
    }

    /// Ends the window and returns everything observed inside it.
    @discardableResult
    func end(now: CFTimeInterval = CACurrentMediaTime()) -> MainActorStallSnapshot {
        guard isArmed else { return MainActorStallSnapshot() }
        if isPassOpen {
            closePass(at: now)
        }
        isPassOpen = false
        isArmed = false
        removeObserver()
        openScopes.removeAll(keepingCapacity: true)
        passScopes.removeAll(keepingCapacity: true)
        return accumulator.snapshot
    }

    /// Times `body` as a named main-actor scope. Free when the probe is disarmed.
    @discardableResult
    static func measure<T>(_ name: StaticString, _ body: () -> T) -> T {
        let probe = MainActorStallProbe.shared
        guard probe.isArmed else { return body() }
        probe.beginScope(name)
        defer { probe.endScope(name) }
        return body()
    }

    func beginScope(_ name: StaticString, now: CFTimeInterval = CACurrentMediaTime()) {
        guard isArmed,
              isPassOpen,
              name.hasPointerRepresentation,
              openScopes.count < Self.maximumTrackedScopesPerPass
        else { return }
        openScopes.append(
            OpenScope(
                key: UnsafeRawPointer(name.utf8Start),
                name: name,
                startedUptime: now
            )
        )
    }

    func endScope(_ name: StaticString, now: CFTimeInterval = CACurrentMediaTime()) {
        guard isArmed, isPassOpen, name.hasPointerRepresentation else { return }
        let key = UnsafeRawPointer(name.utf8Start)
        guard let index = openScopes.lastIndex(where: { $0.key == key }) else { return }
        let scope = openScopes.remove(at: index)
        // Clip to the current pass so a scope that spanned a run loop boundary
        // cannot charge this pass for time it did not spend.
        let start = max(scope.startedUptime, passStartedUptime)
        let elapsedMS = max(0, (now - start) * 1_000)
        guard elapsedMS > 0 else { return }
        if let existing = passScopes.firstIndex(where: { $0.key == key }) {
            passScopes[existing].milliseconds += elapsedMS
        } else if passScopes.count < Self.maximumTrackedScopesPerPass {
            passScopes.append(PassScope(key: key, name: scope.name, milliseconds: elapsedMS))
        }
    }

    /// Test seam: feed one synthetic pass without a run loop.
    func recordPassForTesting(
        busyMilliseconds: Double,
        dominantScope: String?,
        dominantScopeMilliseconds: Double,
        coveredMilliseconds: Double
    ) {
        accumulator.recordPass(
            busyMilliseconds: busyMilliseconds,
            dominantScope: dominantScope,
            dominantScopeMilliseconds: dominantScopeMilliseconds,
            coveredMilliseconds: coveredMilliseconds,
            budgetMilliseconds: budgetMilliseconds,
            stallMilliseconds: stallMilliseconds
        )
    }

    private func closePass(at now: CFTimeInterval) {
        let busyMS = max(0, (now - passStartedUptime) * 1_000)
        var dominantScope: StaticString?
        var dominantMS = 0.0
        var coveredMS = 0.0
        for scope in passScopes {
            coveredMS += scope.milliseconds
            if scope.milliseconds > dominantMS {
                dominantMS = scope.milliseconds
                dominantScope = scope.name
            }
        }
        // Only the worst pass keeps its attribution, so the String is built at
        // most once per pass that actually becomes the new maximum.
        let dominantName = busyMS > accumulator.snapshot.busyMaxMilliseconds
            ? dominantScope.map { String(describing: $0) }
            : nil
        accumulator.recordPass(
            busyMilliseconds: busyMS,
            dominantScope: dominantName,
            dominantScopeMilliseconds: dominantMS,
            // Nested scopes double-count their inner time, so coverage can never
            // exceed the pass itself.
            coveredMilliseconds: min(coveredMS, busyMS),
            budgetMilliseconds: budgetMilliseconds,
            stallMilliseconds: stallMilliseconds
        )
        passScopes.removeAll(keepingCapacity: true)
    }

    private func installObserverIfNeeded() {
        guard observer == nil else { return }
        let activities = CFRunLoopActivity.beforeSources.rawValue
            | CFRunLoopActivity.beforeWaiting.rawValue
            | CFRunLoopActivity.afterWaiting.rawValue
            | CFRunLoopActivity.exit.rawValue
        let created = CFRunLoopObserverCreateWithHandler(
            kCFAllocatorDefault,
            activities,
            true,
            // Run last, so the pass measurement covers the work of this pass.
            CFIndex(Int32.max)
        ) { _, activity in
            MainActorStallProbe.handleRunLoopActivity(activity)
        }
        guard let created else { return }
        observer = created
        CFRunLoopAddObserver(CFRunLoopGetMain(), created, CFRunLoopMode.commonModes)
    }

    private func removeObserver() {
        guard let observer else { return }
        CFRunLoopRemoveObserver(CFRunLoopGetMain(), observer, CFRunLoopMode.commonModes)
        self.observer = nil
    }

    /// The observer handler is invoked on the main thread by CFRunLoop, which the
    /// C callback signature cannot express.
    private nonisolated static func handleRunLoopActivity(_ activity: CFRunLoopActivity) {
        MainActor.assumeIsolated {
            let probe = MainActorStallProbe.shared
            guard probe.isArmed else { return }
            let now = CACurrentMediaTime()
            if activity == .afterWaiting || activity == .beforeSources {
                guard !probe.isPassOpen else { return }
                probe.passStartedUptime = now
                probe.passScopes.removeAll(keepingCapacity: true)
                probe.isPassOpen = true
            } else {
                guard probe.isPassOpen else { return }
                probe.closePass(at: now)
                probe.isPassOpen = false
            }
        }
    }
}
