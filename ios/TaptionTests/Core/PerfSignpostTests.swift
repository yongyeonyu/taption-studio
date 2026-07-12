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
            "scrub", "drag", "playback"
        ])
        #expect(Set(PerfSignpost.Interaction.allCases.map(\.rawValue)).count == 3)
    }
}
