import Foundation
import Testing
@testable import Taption

#if DEBUG

/// DEX-175: unit tests for the pure Test Console autorun seam decision logic.
/// Deterministic, no device, no SwiftUI: the launch-flag parser, the channel
/// gate predicate, the combined resolver, and marker-id derivation. The actual
/// SwiftUI presentation + autorun wiring (`TestConsoleAutorunModifier`,
/// `TestConsoleView.runAutorunIfRequested`) is UI-only and stays uncovered here,
/// exactly as KPD-174 left the console `.sheet` presentation UI-only.
struct TestConsoleAutorunSeamTests {

    // MARK: - Flag parser

    @Test func absentOrEmptyFlagIsNoAction() {
        #expect(TestConsoleAutorunSeam.action(forFlagValue: nil) == .none)
        #expect(TestConsoleAutorunSeam.action(forFlagValue: "") == .none)
        #expect(TestConsoleAutorunSeam.action(forFlagValue: "   ") == .none)
    }

    @Test func openValueIsOpenOnly() {
        #expect(TestConsoleAutorunSeam.action(forFlagValue: "open") == .openOnly)
        // Surrounding whitespace is trimmed.
        #expect(TestConsoleAutorunSeam.action(forFlagValue: "  open ") == .openOnly)
    }

    @Test func firstValueRunsFirstCatalogPlan() {
        let first = TestConsoleCatalog.allPlans.first
        #expect(first != nil)
        #expect(TestConsoleAutorunSeam.action(forFlagValue: "first") == .runPlan(first!))
    }

    @Test func allValueRunsEveryCatalogPlanInOrder() {
        let plans = TestConsoleCatalog.allPlans
        #expect(!plans.isEmpty)
        #expect(TestConsoleAutorunSeam.action(forFlagValue: "all") == .runAll(plans))
        // Whitespace is trimmed, same as the other tokens.
        #expect(TestConsoleAutorunSeam.action(forFlagValue: "  all ") == .runAll(plans))
    }

    @Test func exactPlanRawValueRunsThatPlan() {
        #expect(
            TestConsoleAutorunSeam.action(forFlagValue: "editor_workflow")
                == .runPlan(.editorWorkflow)
        )
        #expect(
            TestConsoleAutorunSeam.action(forFlagValue: "av1_cancel_cleanup")
                == .runPlan(.av1CancelCleanup)
        )
        #expect(
            TestConsoleAutorunSeam.action(forFlagValue: "codec_inspection")
                == .runPlan(.codecInspection)
        )
        #expect(
            TestConsoleAutorunSeam.action(forFlagValue: "codec_transcode")
                == .runPlan(.codecTranscode)
        )
        #expect(
            TestConsoleAutorunSeam.action(forFlagValue: "codec_transcode_cancel")
                == .runPlan(.codecTranscodeCancel)
        )
    }

    @Test func unknownValueFallsBackToOpenOnly() {
        // Documented safe fallback: unknown values still open the sheet (closing
        // UI reachability) but never attempt an unknown run.
        #expect(TestConsoleAutorunSeam.action(forFlagValue: "not_a_plan") == .openOnly)
        #expect(TestConsoleAutorunSeam.action(forFlagValue: "run_all") == .openOnly)
    }

    // MARK: - Drift tripwire: every autorun-able plan maps to a catalog plan

    @Test func everyCatalogPlanRawValueParsesToItsRunPlanAction() {
        for plan in TestConsoleCatalog.allPlans {
            #expect(
                TestConsoleAutorunSeam.action(forFlagValue: plan.rawValue) == .runPlan(plan)
            )
        }
    }

    // MARK: - Channel gate

    @Test func gateAdmitsOnlyInternalBuild() {
        #expect(TestConsoleAutorunSeam.shouldAutorun(channel: .internalBuild))
        #expect(!TestConsoleAutorunSeam.shouldAutorun(channel: .release))
    }

    @Test func resolvedActionIsNoneOffInternalChannelRegardlessOfFlag() {
        // Even a valid flag yields no action on the release channel.
        #expect(
            TestConsoleAutorunSeam.resolvedAction(forFlagValue: "first", channel: .release)
                == .none
        )
        #expect(
            TestConsoleAutorunSeam.resolvedAction(forFlagValue: "open", channel: .release)
                == .none
        )
        #expect(
            TestConsoleAutorunSeam.resolvedAction(
                forFlagValue: "editor_workflow",
                channel: .release
            ) == .none
        )
        #expect(
            TestConsoleAutorunSeam.resolvedAction(forFlagValue: "all", channel: .release)
                == .none
        )
    }

    @Test func resolvedActionOnInternalChannelMatchesFlagParse() {
        #expect(
            TestConsoleAutorunSeam.resolvedAction(forFlagValue: "open", channel: .internalBuild)
                == .openOnly
        )
        #expect(
            TestConsoleAutorunSeam.resolvedAction(
                forFlagValue: "editor_workflow",
                channel: .internalBuild
            ) == .runPlan(.editorWorkflow)
        )
        #expect(
            TestConsoleAutorunSeam.resolvedAction(forFlagValue: nil, channel: .internalBuild)
                == .none
        )
    }

    // MARK: - Action helpers

    @Test func actionAutorunPlanAndPresentsConsole() {
        #expect(TestConsoleAutorunAction.none.autorunPlan == nil)
        #expect(TestConsoleAutorunAction.none.presentsConsole == false)

        #expect(TestConsoleAutorunAction.openOnly.autorunPlan == nil)
        #expect(TestConsoleAutorunAction.openOnly.presentsConsole == true)

        #expect(TestConsoleAutorunAction.runPlan(.nlePlayback).autorunPlan == .nlePlayback)
        #expect(TestConsoleAutorunAction.runPlan(.nlePlayback).presentsConsole == true)

        // runAll carries the whole list via autorunPlans, but no single autorunPlan.
        let all = TestConsoleAutorunAction.runAll(TestConsoleCatalog.allPlans)
        #expect(all.autorunPlan == nil)
        #expect(all.presentsConsole == true)
    }

    @Test func autorunPlansEnumeratesOneOrManyOrNone() {
        #expect(TestConsoleAutorunAction.none.autorunPlans.isEmpty)
        #expect(TestConsoleAutorunAction.openOnly.autorunPlans.isEmpty)
        #expect(
            TestConsoleAutorunAction.runPlan(.nlePlayback).autorunPlans == [.nlePlayback]
        )
        #expect(
            TestConsoleAutorunAction.runAll(TestConsoleCatalog.allPlans).autorunPlans
                == TestConsoleCatalog.allPlans
        )
    }

    @Test func allCompletedMarkerIsStable() {
        #expect(
            TestConsoleAutorunSeam.allCompletedMarkerID == "test.console.autorun.completed.all"
        )
    }

    @Test func automationTokensAreStable() {
        #expect(TestConsoleAutorunAction.none.automationToken == "none")
        #expect(TestConsoleAutorunAction.openOnly.automationToken == "open_only")
        #expect(TestConsoleAutorunAction.runPlan(.videoAnalysis).automationToken == "run_plan")
        #expect(
            TestConsoleAutorunAction.runAll(TestConsoleCatalog.allPlans).automationToken
                == "run_all"
        )
    }

    // MARK: - Marker id derivation

    @Test func readyMarkerIsStable() {
        #expect(TestConsoleAutorunSeam.readyMarkerID == "test.console.ready")
    }

    @Test func completedMarkerDerivesDeterministicallyFromPlan() {
        #expect(
            TestConsoleAutorunSeam.completedMarkerID(for: .editorWorkflow)
                == "test.console.autorun.completed.editor_workflow"
        )
        // Every catalog plan yields a distinct, prefix-stable completion marker.
        var seen = Set<String>()
        for plan in TestConsoleCatalog.allPlans {
            let id = TestConsoleAutorunSeam.completedMarkerID(for: plan)
            #expect(id.hasPrefix(TestConsoleAutorunSeam.completedMarkerPrefix))
            #expect(id.hasSuffix(plan.rawValue))
            #expect(seen.insert(id).inserted)
        }
    }
}

#endif
