import Foundation
import Testing
@testable import Taption

struct TTSDurationEstimatorTests {
    @Test func latinAndCJKScaleDifferently() {
        let estimator = TTSDurationEstimator(latinCharactersPerSecond: 10, cjkCharactersPerSecond: 5)
        // 10 latin chars @10/s = 1.0s
        #expect(abs(estimator.estimatedDuration(text: "abcdefghij") - 1.0) < 0.0001)
        // 5 CJK chars @5/s = 1.0s
        #expect(abs(estimator.estimatedDuration(text: "가나다라마") - 1.0) < 0.0001)
    }

    @Test func whitespaceIsNotCounted() {
        let estimator = TTSDurationEstimator(latinCharactersPerSecond: 10, cjkCharactersPerSecond: 5)
        #expect(abs(estimator.estimatedDuration(text: "  ab cd  ") - 0.4) < 0.0001) // 4 latin chars
    }

    @Test func higherRateShortensDuration() {
        let estimator = TTSDurationEstimator(latinCharactersPerSecond: 10, cjkCharactersPerSecond: 5)
        let base = estimator.estimatedDuration(text: "abcdefghij", rate: 0.5)  // default
        let faster = estimator.estimatedDuration(text: "abcdefghij", rate: 1.0)
        #expect(abs(faster - base / 2) < 0.0001)
    }
}

struct TTSRateFitterTests {
    private let estimator = TTSDurationEstimator(latinCharactersPerSecond: 10, cjkCharactersPerSecond: 5)

    @Test func fitsComfortablyWithoutOverflow() {
        let fitter = TTSRateFitter(minRate: 0.4, maxRate: 0.62, estimator: estimator)
        // 10 chars → 1.0s at default; target 1.25s means we can slow down.
        let fit = fitter.fit(text: "abcdefghij", targetDuration: 1.25)
        #expect(!fit.overflowsLimit)
        #expect(fit.overflowSeconds == 0)
        #expect(fit.rate >= fitter.minRate && fit.rate <= fitter.maxRate)
        // Projected duration should land near the target.
        #expect(abs(fit.projectedDuration - 1.25) < 0.05)
    }

    @Test func flagsOverflowWhenTooLongEvenAtMaxRate() {
        let fitter = TTSRateFitter(minRate: 0.4, maxRate: 0.62, estimator: estimator)
        // 30 latin chars → 3.0s at default. Target 1.0s. Max rate 0.62 →
        // duration = 3.0 * 0.5/0.62 ≈ 2.42s, still > 1.0 → overflow (red).
        let fit = fitter.fit(text: String(repeating: "a", count: 30), targetDuration: 1.0)
        #expect(fit.overflowsLimit)
        #expect(fit.overflowSeconds > 1.0)
        #expect(fit.rate == fitter.maxRate) // pinned to the fastest allowed rate
    }

    @Test func clampsToMinRateWhenTextIsShort() {
        let fitter = TTSRateFitter(minRate: 0.4, maxRate: 0.62, estimator: estimator)
        // 2 chars → 0.2s; huge target would need an absurdly slow rate → pin to min.
        let fit = fitter.fit(text: "ab", targetDuration: 10.0)
        #expect(fit.rate == fitter.minRate)
        #expect(!fit.overflowsLimit)
    }

    @Test func emptyTextNeverOverflows() {
        let fitter = TTSRateFitter(estimator: estimator)
        let fit = fitter.fit(text: "   ", targetDuration: 2.0)
        #expect(!fit.overflowsLimit)
        #expect(fit.rate == TTSSynthesisRequest.defaultRate)
    }
}
