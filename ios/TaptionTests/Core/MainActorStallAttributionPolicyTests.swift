import Foundation
import QuartzCore
import Testing
@testable import Taption

@Suite(.serialized)
struct MainActorStallAttributionPolicyTests {
    private let budgetMS = InteractionFrameBudgetPolicy.budgetMilliseconds(displayFPS: 120)
    private let stallMS = InteractionFrameBudgetPolicy.stallMilliseconds

    @Test func severityBoundariesFollowThe240HzBudget() {
        func severity(_ busy: Double) -> MainActorStallSeverity {
            MainActorStallAttributionPolicy.severity(
                busyMilliseconds: busy,
                budgetMilliseconds: budgetMS,
                stallMilliseconds: stallMS
            )
        }

        #expect(severity(0) == .withinBudget)
        // Exactly at the budget is still a pass; one microsecond past is not.
        #expect(severity(budgetMS) == .withinBudget)
        #expect(severity(budgetMS + 0.001) == .missedFrame)
        // 8.333 ms used to be "one frame, fine". Under the 240 Hz budget it is a
        // measured miss.
        #expect(severity(1_000.0 / 120.0) == .missedFrame)
        #expect(severity(stallMS - 0.001) == .missedFrame)
        #expect(severity(stallMS) == .stall)
        #expect(severity(155) == .stall)
    }

    @Test func attributionRequiresTheScopeToActuallyCoverThePass() {
        #expect(
            MainActorStallAttributionPolicy.attribution(
                dominantScope: "clip_trim_preview_callback",
                dominantScopeMilliseconds: 120,
                busyMilliseconds: 155
            ) == "clip_trim_preview_callback"
        )
        // Half the pass is the boundary: at exactly half the scope still owns it.
        #expect(
            MainActorStallAttributionPolicy.attribution(
                dominantScope: "clip_trim_preview_callback",
                dominantScopeMilliseconds: 77.5,
                busyMilliseconds: 155
            ) == "clip_trim_preview_callback"
        )
        // Below the boundary the row refuses to blame the nearest suspect.
        #expect(
            MainActorStallAttributionPolicy.attribution(
                dominantScope: "clip_trim_preview_callback",
                dominantScopeMilliseconds: 12,
                busyMilliseconds: 155
            ) == "clip_trim_preview_callback+unattributed"
        )
    }

    @Test func anUninstrumentedStallIsReportedAsUnattributedNotGuessed() {
        #expect(
            MainActorStallAttributionPolicy.attribution(
                dominantScope: nil,
                dominantScopeMilliseconds: 0,
                busyMilliseconds: 155
            ) == "unattributed"
        )
        #expect(
            MainActorStallAttributionPolicy.attribution(
                dominantScope: "",
                dominantScopeMilliseconds: 40,
                busyMilliseconds: 155
            ) == "unattributed"
        )
        #expect(
            MainActorStallAttributionPolicy.unattributedMilliseconds(
                busyMilliseconds: 155,
                coveredMilliseconds: 12
            ) == 143
        )
        #expect(
            MainActorStallAttributionPolicy.unattributedMilliseconds(
                busyMilliseconds: 155,
                coveredMilliseconds: 200
            ) == 0
        )
    }

    @Test func accumulatorKeepsTheWorstPassAndCountsBudgetMisses() {
        var accumulator = MainActorStallAccumulator()
        func record(_ busy: Double, scope: String?, scopeMS: Double) {
            accumulator.recordPass(
                busyMilliseconds: busy,
                dominantScope: scope,
                dominantScopeMilliseconds: scopeMS,
                coveredMilliseconds: scopeMS,
                budgetMilliseconds: budgetMS,
                stallMilliseconds: stallMS
            )
        }

        record(1.2, scope: "trackpad_pan_callback", scopeMS: 0.9)
        record(9.0, scope: "trackpad_pan_callback", scopeMS: 1.0)
        record(155.0, scope: "clip_trim_preview_callback", scopeMS: 130.0)
        record(6.0, scope: "trackpad_pan_callback", scopeMS: 5.0)

        let snapshot = accumulator.snapshot
        #expect(snapshot.passCount == 4)
        #expect(snapshot.busyMaxMilliseconds == 155.0)
        #expect(snapshot.overBudgetPassCount == 3)
        #expect(snapshot.stallPassCount == 1)
        #expect(snapshot.worstAttribution == "clip_trim_preview_callback")
        #expect(snapshot.worstScopeMilliseconds == 130.0)
        #expect(snapshot.worstUnattributedMilliseconds == 25.0)
        #expect(snapshot.hasObservation)
    }

    @Test func accumulatorIgnoresImpossiblePassesAndStartsEmpty() {
        var accumulator = MainActorStallAccumulator()
        #expect(!accumulator.snapshot.hasObservation)
        #expect(accumulator.snapshot.worstAttribution == "none")

        accumulator.recordPass(
            busyMilliseconds: -3,
            dominantScope: "trackpad_pan_callback",
            dominantScopeMilliseconds: 1,
            coveredMilliseconds: 1,
            budgetMilliseconds: budgetMS,
            stallMilliseconds: stallMS
        )
        accumulator.recordPass(
            busyMilliseconds: .nan,
            dominantScope: "trackpad_pan_callback",
            dominantScopeMilliseconds: 1,
            coveredMilliseconds: 1,
            budgetMilliseconds: budgetMS,
            stallMilliseconds: stallMS
        )

        #expect(accumulator.snapshot.passCount == 0)
    }

    @MainActor
    @Test func probeStaysDisarmedUntilAGestureArmsIt() {
        let probe = MainActorStallProbe.shared
        _ = probe.end()
        #expect(!probe.isArmed)
        // A disarmed probe must not charge idle work: measure runs the body and
        // records nothing.
        var ran = false
        MainActorStallProbe.measure("test_scope") { ran = true }
        #expect(ran)
        #expect(probe.end() == MainActorStallSnapshot())
        #expect(!probe.isArmed)
    }

    @MainActor
    @Test func probeAttributesAnInstrumentedScopeInsideOnePass() {
        let probe = MainActorStallProbe.shared
        probe.begin(budgetMilliseconds: 4.166, stallMilliseconds: 33.33, now: 100)
        probe.recordPassForTesting(
            busyMilliseconds: 155,
            dominantScope: "test_slow_scope",
            dominantScopeMilliseconds: 130,
            coveredMilliseconds: 130
        )
        let snapshot = probe.end(now: 100.150)

        #expect(snapshot.hasObservation)
        #expect(snapshot.worstAttribution == "test_slow_scope")
        #expect(snapshot.stallPassCount >= 1)
        #expect(!probe.isArmed)
    }

    @MainActor
    @Test func endingBeforeAnObservedRunLoopPassDoesNotChargeFingerHoldTime() {
        let probe = MainActorStallProbe.shared
        _ = probe.end()
        probe.begin(
            budgetMilliseconds: 4.166,
            stallMilliseconds: 33.33,
            now: 100
        )

        let snapshot = probe.end(now: 102.6)

        #expect(!snapshot.hasObservation)
        #expect(snapshot.busyMaxMilliseconds == 0)
        #expect(snapshot.stallPassCount == 0)
        #expect(!probe.isArmed)
    }

    @MainActor
    @Test func probeMeasuresARealMainRunLoopPassAndNamesTheBlockingScope() async {
        // End-to-end proof of the instrument itself: block the main thread inside
        // an instrumented scope, let the main run loop finish that pass, and the
        // probe must report the stall and name the scope — no synthetic feed.
        let probe = MainActorStallProbe.shared
        _ = probe.end()
        probe.begin()
        await withCheckedContinuation { continuation in
            DispatchQueue.main.async {
                MainActorStallProbe.measure("test_blocking_scope") {
                    let deadline = CACurrentMediaTime() + 0.05
                    while CACurrentMediaTime() < deadline {}
                }
                continuation.resume()
            }
        }
        let snapshot = probe.end()

        #expect(snapshot.hasObservation)
        #expect(snapshot.busyMaxMilliseconds >= 45)
        // A real simulator pass may include unrelated main-thread work before
        // the observer closes it. The probe must still retain the measured
        // scope name and its duration; `+unattributed` is valid when that
        // external work makes the named scope cover less than half the pass.
        #expect(snapshot.worstAttribution.hasPrefix("test_blocking_scope"))
        #expect(snapshot.worstScopeMilliseconds >= 45)
        #expect(snapshot.stallPassCount >= 1)
        #expect(!probe.isArmed)
    }
}
