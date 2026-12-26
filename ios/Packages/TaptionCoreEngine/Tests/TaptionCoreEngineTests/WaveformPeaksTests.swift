import Testing
@testable import TaptionCoreEngine

@Suite("TaptionCoreEngine waveform peaks")
struct WaveformPeaksTests {
    @Test func downsamplePreservesPeakEnvelopeAndNormalizesIt() {
        let result = WaveformPeaks.downsample(
            [-0.25, 0.5, -1, 0.75],
            sampleRate: 4,
            pointsPerSecond: 2,
            duration: 1
        )

        #expect(result.duration == 1)
        #expect(result.waveform == [0.5, 1])
    }

    @Test func displayDownsampleKeepsTheLoudestPointPerColumn() {
        let result = WaveformPeaks.displayDownsample(
            [0.1, 0.6, 0.2, 0.9],
            maxPoints: 2
        )

        #expect(result.count == 2)
        #expect(abs(result[0] - (2.0 / 3.0)) < 0.000_001)
        #expect(result[1] == 1)
    }

    @Test func unevenDownsampleIncludesTheLastSample() {
        let result = WaveformPeaks.downsample(
            [0.5, 0, 0, 0, 0, 0, 0, 0, 0, 1],
            sampleRate: 10,
            pointsPerSecond: 6,
            duration: 1
        )

        #expect(result.waveform.count == 6)
        #expect(result.waveform.first == 0.5)
        #expect(result.waveform.last == 1)
    }

    @Test func invalidOrHugeDurationDoesNotTrap() {
        let fallback = WaveformPeaks.downsample(
            [0.5, 1], sampleRate: 2, pointsPerSecond: 2, duration: .infinity
        )
        #expect(fallback.duration == 1)
        #expect(fallback.waveform == [0.5, 1])

        let huge = WaveformPeaks.downsample(
            [0.5, 1],
            sampleRate: 2,
            pointsPerSecond: 2,
            duration: .greatestFiniteMagnitude
        )
        #expect(huge.waveform == [0.5, 1])
    }

    @Test func invalidInputFailsClosed() {
        let result = WaveformPeaks.downsample([0], sampleRate: 4, pointsPerSecond: 2)

        #expect(result.waveform.isEmpty)
        #expect(result.duration == 0)
    }

    @Test func persistedPeakCapKeepsTheFourMiBPayloadContract() {
        #expect(WaveformPeakPersistenceCapPolicy.maximumPersistedPeakCount == 1_048_576)
        #expect(WaveformPeakPersistenceCapPolicy.bytesPerPersistedPeak == 4)
        #expect(
            WaveformPeakPersistenceCapPolicy.persistedPeakBytes(
                peakCount: WaveformPeakPersistenceCapPolicy.maximumPersistedPeakCount
            ) == 4 * 1_024 * 1_024
        )
        #expect(WaveformPeakPersistenceCapPolicy.exceedsCap(peakCount: 1_048_577))
        #expect(!WaveformPeakPersistenceCapPolicy.exceedsCap(peakCount: 1_048_576))
    }
}
