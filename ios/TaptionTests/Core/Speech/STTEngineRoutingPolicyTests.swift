import Foundation
import Testing
@testable import Taption

/// Owner 2026-11-30 20:02: 자동 / Whisper / Deepgram routing, with the pinned
/// engine staying pinned and every fallback announced.
struct STTEngineRoutingPolicyTests {
    @Test func autoStartsOnDeviceAndFallsBackToDeepgram() {
        let plan = STTEngineRoutingPolicy.plan(
            preference: .auto,
            deepgramAvailable: true
        )
        #expect(plan.primary == .whisper)
        #expect(plan.fallback == .deepgram)
        #expect(plan.hasFallback)
        #expect(plan.primaryRequiresSendConsent == false)
        #expect(plan.fallbackRequiresSendConsent)
        #expect(plan.availability == .deepgramAvailable)
        #expect(plan.routeOrderLabel == "whisper>deepgram")
    }

    @Test func autoWithoutRelayRunsOnlyOnDevice() {
        let plan = STTEngineRoutingPolicy.plan(
            preference: .auto,
            deepgramAvailable: false
        )
        #expect(plan.primary == .whisper)
        #expect(plan.fallback == nil)
        #expect(plan.hasFallback == false)
        #expect(plan.availability == .deepgramUnavailable)
        #expect(plan.routeOrderLabel == "whisper")
    }

    @Test func pinnedWhisperKeepsWhisperFirstAndKeepsASecondAttempt() {
        let plan = STTEngineRoutingPolicy.plan(
            preference: .whisper,
            deepgramAvailable: true
        )
        #expect(plan.primary == .whisper)
        #expect(plan.fallback == .deepgram)
    }

    @Test func pinnedDeepgramStaysDeepgramAndFallsBackOnDevice() {
        let plan = STTEngineRoutingPolicy.plan(
            preference: .deepgram,
            deepgramAvailable: true
        )
        #expect(plan.primary == .deepgram)
        #expect(plan.fallback == .whisper)
        #expect(plan.primaryRequiresSendConsent)
        #expect(plan.fallbackRequiresSendConsent == false)
        #expect(plan.routeOrderLabel == "deepgram>whisper")
    }

    @Test func pinnedDeepgramWithoutRelayRunsOnDeviceAndSaysSo() {
        let plan = STTEngineRoutingPolicy.plan(
            preference: .deepgram,
            deepgramAvailable: false
        )
        #expect(plan.primary == .whisper)
        #expect(plan.fallback == nil)
        #expect(
            STTEngineRoutingPolicy.pinnedEngineUnavailable(
                preference: .deepgram,
                deepgramAvailable: false
            )
        )
        #expect(
            STTEngineRoutingPolicy.pinnedEngineUnavailable(
                preference: .auto,
                deepgramAvailable: false
            ) == false
        )
    }

    @Test func failureOfThePrimaryEngineAnnouncesTheSecondEngine() {
        let plan = STTEngineRoutingPolicy.plan(
            preference: .auto,
            deepgramAvailable: true
        )
        #expect(
            STTEngineRoutingPolicy.fallback(after: .whisper, plan: plan)
                == .switchEngine(.deepgram, announcesFirst: true)
        )
    }

    @Test func failureOfTheFallbackEngineStops() {
        let plan = STTEngineRoutingPolicy.plan(
            preference: .deepgram,
            deepgramAvailable: true
        )
        #expect(
            STTEngineRoutingPolicy.fallback(after: .whisper, plan: plan)
                == .stop
        )
        #expect(
            STTEngineRoutingPolicy.fallback(after: .deepgram, plan: plan)
                == .switchEngine(.whisper, announcesFirst: true)
        )
    }

    @Test func noPlanHasNoFallback() {
        let plan = STTEngineRoutingPolicy.plan(
            preference: .whisper,
            deepgramAvailable: false
        )
        #expect(
            STTEngineRoutingPolicy.fallback(after: .whisper, plan: plan)
                == .stop
        )
    }
}
