import Foundation
import Testing
import TaptionCoreEngine

/// Client-facing checks intentionally import the package without `@testable`.
/// If a public symbol is accidentally narrowed or removed, this suite fails at
/// compile time instead of allowing the app's same-module tests to hide it.
@Suite("TaptionCoreEngine public API contract")
struct TaptionCoreEnginePublicAPIContractTests {
    @Test func packageVersionUsesTheCanonicalEngineTag() {
        #expect(
            TaptionCoreEngineVersion.current.range(
                of: #"^\d{2}\.\d{2}\.\d{2}$"#,
                options: .regularExpression
            ) != nil
        )
        #expect(
            TaptionCoreEngineVersion.contractTag
                == "engine-v\(TaptionCoreEngineVersion.current)"
        )
    }

    @Test func waveformResultAndPoliciesAreAvailableToClients() {
        let result = WaveformPeaks.downsample(
            [-1, 0.5, 0.25, -0.75],
            sampleRate: 4,
            pointsPerSecond: 2,
            duration: 1
        )
        let publicResult = WaveformPeakResult(
            waveform: result.waveform,
            duration: result.duration
        )

        #expect(publicResult == result)
        #expect(WaveformPeaks.normalize([0, 0.5, 1]) == [0, 0.5, 1])
        #expect(
            WaveformPeaks.displayDownsample([0.1, 0.8], maxPoints: 2)
                == [0.1, 0.8]
        )
        #expect(
            WaveformPeakPersistenceCapPolicy.persistedPeakBytes(peakCount: 2)
                == 2 * WaveformPeakPersistenceCapPolicy.bytesPerPersistedPeak
        )
        #expect(
            PlaybackRefreshRatePolicy.observerFPS(
                forSourceFPS: 29.97,
                displayFPS: 120
            ) == 60
        )
    }
}
