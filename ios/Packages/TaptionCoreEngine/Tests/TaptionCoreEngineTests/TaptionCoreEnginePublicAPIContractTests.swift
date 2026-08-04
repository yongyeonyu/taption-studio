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

        let rate = FrameTimeQuantizer.rate(for: 29.97)
        #expect(rate.signature == "30000/1001")
        #expect(FrameTimeQuantizer.frame(for: 1, rate: rate) == 30)

        let intervals = TimelineIntervalIndex([
            (id: "subtitle", start: 10, end: 20)
        ])
        #expect(intervals.first(containing: 15)?.id == "subtitle")
        #expect(InteractionFrameBudgetPolicy.budgetHz(displayFPS: 120) == 240)
        #expect(
            AdaptiveCacheByteAllocationPolicy.byteLimit(
                for: .waveformPeaks,
                totalBudgetBytes: 10_000
            ) == 1_500
        )

        let rippleMove = SubtitleRippleTimingPolicy.move(
            currentStartFrame: 10,
            currentEndFrame: 20,
            requestedStartFrame: 15
        )
        #expect(rippleMove?.deltaFrames == 5)

        var smoother = SubtitleDragFrameSmoother.immediateResponse()
        smoother.reset(anchorFrame: 10)
        #expect(smoother.filteredFrame(11) == 11)

        let snapCandidates = [
            SubtitleSnapFrameCandidate(frame: 10, kind: "subtitle")
        ]
        let snapResult = SubtitleFrameSnapping.resolve(
            requestedFrame: 9,
            candidates: snapCandidates,
            minimumFrame: 0,
            maximumFrame: 20,
            thresholdFrames: 2
        )
        #expect(snapResult.snappedFrame == 10)
        #expect(snapResult.candidateOffset == 0)

        #expect(
            SubtitleTimelineStaticSurfaceCarryOverPolicy.adopts(
                keysMatch: true,
                isFirstResolvePass: true,
                byteBudget: 1_000
            )
        )
        #expect(
            SubtitleTimelineStaticSurfaceCarryOverPolicy.carryOverByteBudget(
                roleByteLimit: 8_000_000
            ) == 4_000_000
        )
        #expect(
            SubtitleTimelineStaticSurfaceCarryOverPolicy.stores(
                byteCount: 1_000,
                byteBudget: 1_000
            )
        )
    }
}
