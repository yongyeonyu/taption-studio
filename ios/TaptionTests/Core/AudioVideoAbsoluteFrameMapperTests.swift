import XCTest
@testable import Taption

final class AudioVideoAbsoluteFrameMapperTests: XCTestCase {
    private let framesPerSecond = 60_000.0 / 1_001.0
    private let totalFrames: Int64 = 103_849

    func testPreservesActualAudioTimestampsInAbsoluteVideoFrames() {
        let mapper = AudioVideoAbsoluteFrameMapper(
            sourceStart: 0.125,
            sourceEnd: 1_729.875,
            totalVideoFrames: totalFrames,
            framesPerSecond: framesPerSecond
        )

        XCTAssertEqual(
            mapper.targetFrame(forSourceTime: 0.125),
            Int64(FrameTimeQuantizer.frame(for: 0.125, fps: framesPerSecond))
        )
        XCTAssertEqual(
            mapper.targetFrame(forSourceTime: 1_729.875),
            Int64(
                FrameTimeQuantizer.frame(
                    for: 1_729.875,
                    fps: framesPerSecond
                )
            )
        )
        XCTAssertLessThan(
            mapper.targetFrame(forSourceTime: 1_729.875),
            totalFrames
        )
        XCTAssertEqual(
            mapper.targetFrame(forSourceTime: mapper.videoDuration),
            totalFrames
        )
        XCTAssertEqual(
            mapper.videoDuration,
            Double(totalFrames) * 1_001.0 / 60_000.0,
            accuracy: 0.000_000_001
        )
    }

    func testMidpointMappingIsMonotonicAndFrameBounded() {
        let mapper = AudioVideoAbsoluteFrameMapper(
            sourceStart: 10,
            sourceEnd: 110,
            totalVideoFrames: totalFrames,
            framesPerSecond: framesPerSecond
        )

        let first = mapper.targetFrame(forSourceTime: 10)
        let midpoint = mapper.targetFrame(forSourceTime: 60)
        let last = mapper.targetFrame(forSourceTime: 110)

        XCTAssertEqual(first, 599)
        XCTAssertGreaterThan(midpoint, first)
        XCTAssertLessThan(midpoint, last)
        XCTAssertEqual(last, 6_593)
        XCTAssertEqual(mapper.targetFrame(forSourceTime: -1_000), 0)
        XCTAssertEqual(mapper.targetFrame(forSourceTime: 10_000), totalFrames)
    }

    func testWaveformAndVADShareTheSameAbsoluteFrameDuration() {
        let mapper = AudioVideoAbsoluteFrameMapper(
            sourceStart: 0,
            sourceEnd: 90,
            totalVideoFrames: 6_000,
            framesPerSecond: 60
        )
        let waveform = mapper.normalizing(
            WaveformPeakResult(
                waveform: [0, 0.25, 0.75, 1, 0.5, 0],
                duration: 120
            )
        )
        let speech = mapper.normalizing(
            AudioSpeechRegionExtractionResult(
                speechRanges: [WaveformSpeechRange(start: 45, end: 90)],
                duration: 120,
                detectorLabel: "test",
                detectorSource: "test",
                provenance: AudioSpeechRegionExtractor.provenance(
                    sensitivitySettings: .default,
                    noiseSuppressionEnabled: false,
                    sourceFPS: framesPerSecond
                )
            )
        )

        XCTAssertEqual(waveform.duration, 100, accuracy: 0.000_000_001)
        XCTAssertEqual(speech.duration, waveform.duration, accuracy: 0.000_000_001)
        XCTAssertEqual(speech.speechRanges.count, 1)
        XCTAssertEqual(speech.speechRanges.first?.start ?? -1, 45, accuracy: 0.000_000_001)
        XCTAssertEqual(speech.speechRanges.first?.end ?? -1, 90, accuracy: 0.000_000_001)
        XCTAssertEqual(speech.provenance.sourceFPS ?? -1, framesPerSecond, accuracy: 0.000_000_001)
        XCTAssertEqual(speech.provenance.strategyID, "webrtc_energy_intersection_fallback")
    }
}
