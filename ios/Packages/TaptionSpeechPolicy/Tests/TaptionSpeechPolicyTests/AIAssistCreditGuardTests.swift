import Foundation
import Testing
@testable import TaptionSpeechPolicy

struct AIAssistCallGateTests {
    private let t0 = Date(timeIntervalSince1970: 1_800_000_000)

    private func ticket(_ decision: AIAssistGateDecision) -> AIAssistTicket? {
        if case .allowed(let ticket) = decision { return ticket }
        return nil
    }

    @Test func secondCallWhileOneIsInFlightIsBusy() {
        var gate = AIAssistCallGate()
        let first = ticket(gate.admit(.contextCorrection, inputSize: 100, now: t0))
        #expect(first != nil)
        #expect(gate.admit(.contextCorrection, inputSize: 100, now: t0) == .denied(.busy))
        // Another feature has its own slot.
        #expect(ticket(gate.admit(.marginMemo, inputSize: 100, now: t0)) != nil)
    }

    @Test func onlySuccessfulCallsSpendTheDailyQuota() throws {
        var gate = AIAssistCallGate()
        gate.adoptServerQuota(AIAssistQuota(dailyRequests: 2, perMinute: 100, maxInputCharacters: 1_000), for: .highlightScan)
        var now = t0
        let failed = try #require(ticket(gate.admit(.highlightScan, inputSize: 10, now: now)))
        gate.settle(failed, .failedUncharged, now: now)
        #expect(gate.remainingToday(.highlightScan, now: now) == 2)
        // 61 s apart: the per-minute cap (2) is not what this test measures.
        for _ in 0..<2 {
            now = now.addingTimeInterval(61)
            let ok = try #require(ticket(gate.admit(.highlightScan, inputSize: 10, now: now)))
            gate.settle(ok, .succeeded, now: now)
        }
        #expect(gate.admit(.highlightScan, inputSize: 10, now: now) == .denied(.dailyLimitReached))
        // Next day resets.
        #expect(ticket(gate.admit(.highlightScan, inputSize: 10, now: now.addingTimeInterval(86_400))) != nil)
    }

    @Test func perMinuteLimitReportsWaitUntilOldestExpires() throws {
        var gate = AIAssistCallGate()
        gate.adoptServerQuota(AIAssistQuota(dailyRequests: 100, perMinute: 2, maxInputCharacters: 1_000), for: .marginMemo)
        for offset in [0.0, 10.0] {
            let now = t0.addingTimeInterval(offset)
            let ok = try #require(ticket(gate.admit(.marginMemo, inputSize: 1, now: now)))
            gate.settle(ok, .succeeded, now: now)
        }
        #expect(gate.admit(.marginMemo, inputSize: 1, now: t0.addingTimeInterval(20)) == .denied(.rateLimited(retryAfter: 40)))
        #expect(ticket(gate.admit(.marginMemo, inputSize: 1, now: t0.addingTimeInterval(61))) != nil)
    }

    @Test func serverPauseBlocksUntilItEnds() throws {
        var gate = AIAssistCallGate()
        let call = try #require(ticket(gate.admit(.speakerTone, inputSize: 1, now: t0)))
        let until = t0.addingTimeInterval(600)
        gate.settle(call, .pausedByServer(until: until), now: t0)
        #expect(gate.admit(.speakerTone, inputSize: 1, now: t0.addingTimeInterval(300)) == .denied(.coolingDown(until: until)))
        #expect(ticket(gate.admit(.speakerTone, inputSize: 1, now: t0.addingTimeInterval(601))) != nil)
    }

    @Test func oversizedInputNeverLeavesTheDevice() {
        var gate = AIAssistCallGate()
        let limit = gate.quota(for: .contextCorrection).maxInputCharacters
        #expect(gate.admit(.contextCorrection, inputSize: limit + 1, now: t0) == .denied(.inputTooLarge(limit: limit)))
        #expect(ticket(gate.admit(.contextCorrection, inputSize: limit, now: t0)) != nil)
    }

    @Test func serverQuotaCanOnlyLowerTheLocalLimit() {
        var gate = AIAssistCallGate()
        gate.adoptServerQuota(AIAssistQuota(dailyRequests: 9_999, perMinute: 9_999, maxInputCharacters: 9_999_999), for: .contextCorrection)
        #expect(gate.quota(for: .contextCorrection) == AIAssistQuota.standard(for: .contextCorrection))
    }
}

struct AIAssistResponseCacheTests {
    private let t0 = Date(timeIntervalSince1970: 1_800_000_000)

    @Test func keyChangesWithEveryAnswerAffectingField() {
        let base = AIAssistCacheKey.make(feature: .contextCorrection, schemaVersion: 1, route: "bedrock-haiku", language: "ko", payload: ["ab", "c"])
        #expect(base == AIAssistCacheKey.make(feature: .contextCorrection, schemaVersion: 1, route: "bedrock-haiku", language: "ko", payload: ["ab", "c"]))
        #expect(base != AIAssistCacheKey.make(feature: .contextCorrection, schemaVersion: 1, route: "bedrock-haiku", language: "ko", payload: ["a", "bc"]))
        #expect(base != AIAssistCacheKey.make(feature: .contextCorrection, schemaVersion: 2, route: "bedrock-haiku", language: "ko", payload: ["ab", "c"]))
        #expect(base != AIAssistCacheKey.make(feature: .contextCorrection, schemaVersion: 1, route: "bedrock-sonnet", language: "ko", payload: ["ab", "c"]))
        #expect(base != AIAssistCacheKey.make(feature: .marginMemo, schemaVersion: 1, route: "bedrock-haiku", language: "ko", payload: ["ab", "c"]))
        // A bare SHA-256 hex digest: no payload text can appear in the key.
        #expect(base.count == 64 && base.allSatisfy { $0.isHexDigit })
    }

    @Test func fingerprintIgnoresWhitespaceAndNormalizationOnly() {
        let composed = "한글 자막"
        let decomposed = composed.decomposedStringWithCanonicalMapping
        #expect(AIAssistCacheKey.cueFingerprint(composed) == AIAssistCacheKey.cueFingerprint("  한글\n자막 "))
        #expect(AIAssistCacheKey.cueFingerprint(composed) == AIAssistCacheKey.cueFingerprint(decomposed))
        #expect(AIAssistCacheKey.cueFingerprint(composed) != AIAssistCacheKey.cueFingerprint("한글 자막!"))
    }

    @Test func entriesExpireAndLeastRecentlyUsedIsEvicted() {
        var cache = AIAssistResponseCache(capacity: 2, timeToLive: 100)
        cache.store(Data("a".utf8), for: "a", now: t0)
        cache.store(Data("b".utf8), for: "b", now: t0.addingTimeInterval(1))
        _ = cache.value(for: "a", now: t0.addingTimeInterval(2))
        cache.store(Data("c".utf8), for: "c", now: t0.addingTimeInterval(3))
        #expect(cache.value(for: "b", now: t0.addingTimeInterval(4)) == nil)
        #expect(cache.value(for: "a", now: t0.addingTimeInterval(4)) == Data("a".utf8))
        #expect(cache.value(for: "c", now: t0.addingTimeInterval(103)) == nil)
    }
}

struct AIAssistFailurePolicyTests {
    @Test func quotaAndBudgetRefusalsAreNeverRetried() {
        #expect(AIAssistFailurePolicy.recovery(for: .http(status: 429, code: "quota_exceeded", retryAfter: 7_200), attempt: 0)
            == .fallBackToOnDevice(reason: "quota_exceeded", coolDown: 7_200))
        #expect(AIAssistFailurePolicy.recovery(for: .http(status: 503, code: "budget_paused", retryAfter: nil), attempt: 0)
            == .fallBackToOnDevice(reason: "budget_paused", coolDown: 3_600))
    }

    @Test func shortRateLimitRetriesLongOneCoolsDown() {
        #expect(AIAssistFailurePolicy.recovery(for: .http(status: 429, code: nil, retryAfter: 5), attempt: 0) == .retry(after: 5))
        #expect(AIAssistFailurePolicy.recovery(for: .http(status: 429, code: nil, retryAfter: 120), attempt: 0)
            == .fallBackToOnDevice(reason: "rate_limited", coolDown: 120))
    }

    @Test func serverErrorsBackOffThenFallBack() {
        #expect(AIAssistFailurePolicy.recovery(for: .http(status: 502, code: nil, retryAfter: nil), attempt: 0) == .retry(after: 1))
        #expect(AIAssistFailurePolicy.recovery(for: .http(status: 502, code: nil, retryAfter: nil), attempt: 1) == .retry(after: 2))
        #expect(AIAssistFailurePolicy.recovery(for: .http(status: 502, code: nil, retryAfter: nil), attempt: 2)
            == .fallBackToOnDevice(reason: "server_error", coolDown: 60))
    }

    @Test func attestationIsRefreshedOnceAndMalformedOutputIsNotRetried() {
        #expect(AIAssistFailurePolicy.recovery(for: .http(status: 401, code: "attest_expired", retryAfter: nil), attempt: 0) == .reattestThenRetry)
        #expect(AIAssistFailurePolicy.recovery(for: .http(status: 401, code: "attest_expired", retryAfter: nil), attempt: 1)
            == .stop(reason: "attestation_rejected"))
        #expect(AIAssistFailurePolicy.recovery(for: .invalidResponse, attempt: 0) == .fallBackToOnDevice(reason: "invalid_response", coolDown: nil))
        #expect(AIAssistFailurePolicy.recovery(for: .http(status: 400, code: nil, retryAfter: nil), attempt: 0) == .stop(reason: "client_error_400"))
    }
}
