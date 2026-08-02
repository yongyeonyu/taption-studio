import Testing
@testable import Taption

@Suite struct PerfSignpostTests {

    /// Locks the exact event-name strings the benchmark gate
    /// `analyze_reactive_body_reeval_cost.py` parses. A rename on the Swift side
    /// that would silently make the gate miss the event breaks this test.
    @Test func hotPathLogEventNamesMatchBenchmarkGateContract() {
        #expect(PerfSignpost.HotPath.reactiveBodyEval.logEventName == "nle_reactive_body_eval")
        #expect(PerfSignpost.HotPath.cacheBuild.logEventName == "nle_cache_build")
        #expect(PerfSignpost.HotPath.playbackTick.logEventName == "nle_playback_tick")
        #expect(PerfSignpost.HotPath.playbackTickMainHop.logEventName == "nle_playback_tick_mainhop")
    }

    @Test func allFourHotPathsAreEnumerated() {
        #expect(PerfSignpost.HotPath.allCases.count == 4)
        #expect(Set(PerfSignpost.HotPath.allCases.map(\.logEventName)).count == 4) // unique
    }

    @Test func fieldKeysMatchGateContract() {
        #expect(PerfSignpost.Field.flagState.rawValue == "flag_state")
        #expect(PerfSignpost.Field.cache.rawValue == "cache")
        #expect(PerfSignpost.Field.hit.rawValue == "hit")
        #expect(PerfSignpost.Field.allocated.rawValue == "allocated")
    }

    @Test func flagStateValuesMatchGateContract() {
        #expect(PerfSignpost.FlagState.on.rawValue == "on")
        #expect(PerfSignpost.FlagState.off.rawValue == "off")
    }

    @Test func auditedCacheNamesAreTheSevenFromTheAudit() {
        #expect(PerfSignpost.auditedCacheNames.count == 7)
        #expect(Set(PerfSignpost.auditedCacheNames).count == 7) // no dupes
        #expect(PerfSignpost.auditedCacheNames.contains("visibleLayoutCache"))
        #expect(PerfSignpost.auditedCacheNames.contains("blockCollectionCache"))
        #expect(PerfSignpost.auditedCacheNames.contains("staticRenderSignature"))
        #expect(PerfSignpost.Cache.allCases.map(\.rawValue) == PerfSignpost.auditedCacheNames)
    }

    @Test func interactionMetricVocabularyIsStableAndUnique() {
        #expect(PerfSignpost.interactionCategory == "interaction")
        #expect(PerfSignpost.Interaction.allCases.map(\.rawValue) == [
            "tap", "drag", "scrub", "pinch", "trim", "keyboard",
            "edit_transition", "menu", "navigation", "playback"
        ])
        #expect(Set(PerfSignpost.Interaction.allCases.map(\.rawValue)).count == 10)
        #expect(PerfSignpost.Interaction.allCases.map(\.fixedIndex) == Array(0..<10))
    }

    @MainActor
    @Test func intervalRecorderRetainsKindsUntilEverySourceEnds() {
        let recorder = PerformanceInteractionIntervalRecorder()

        recorder.begin(.drag, source: "touch")
        recorder.begin(.drag, source: "pencil")
        recorder.begin(.playback, source: "player")

        #expect(recorder.currentActiveKinds == [.drag, .playback])
        #expect(recorder.activeSourceCount(for: .drag) == 2)

        recorder.end(.drag, source: "touch")
        #expect(recorder.currentActiveKinds.contains(.drag))
        recorder.end(.drag, source: "pencil")
        #expect(!recorder.currentActiveKinds.contains(.drag))
        #expect(recorder.currentActiveKinds == [.playback])

        recorder.end(.playback, source: "player")
        #expect(recorder.currentActiveKinds.isEmpty)

        let diagnostics = recorder.consumePendingDiagnosticsForTesting()
        #expect(diagnostics.count == 6)
        #expect(diagnostics.filter { $0.phase == .started }.count == 3)
        #expect(diagnostics.filter { $0.phase == .completed }.count == 3)
        #expect(diagnostics.allSatisfy {
            $0.status == "started" || $0.status == "finished"
        })
        #expect(recorder.pendingDiagnosticCountForTesting == 0)
    }

    @MainActor
    @Test func recorderDefersCancelledDiagnosticPayloadUntilDrain() {
        let recorder = PerformanceInteractionIntervalRecorder()

        recorder.begin(.scrub, source: "touch")
        recorder.cancel(.scrub, source: "touch")

        #expect(recorder.pendingDiagnosticCountForTesting == 2)
        let diagnostics = recorder.consumePendingDiagnosticsForTesting()
        #expect(diagnostics.map(\.kind) == [.scrub, .scrub])
        #expect(diagnostics.map(\.status) == ["started", "cancelled"])
        #expect(diagnostics[1].durationMilliseconds >= 0)
    }
}
