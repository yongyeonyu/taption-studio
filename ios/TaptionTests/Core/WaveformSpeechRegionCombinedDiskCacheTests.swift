import Foundation
import Testing
@testable import Taption

@Suite(.serialized)
struct WaveformSpeechRegionCombinedDiskCacheTests {
    @Test func binaryRoundTripAndLegacyJSONRegeneration() throws {
        let key = "combined-cache-test-\(UUID().uuidString)"
        let expected = AudioWaveformSpeechExtractionResult(
            waveform: WaveformPeakResult(
                waveform: [0, 0.25, 0.75, 1],
                duration: 2
            ),
            speech: AudioSpeechRegionExtractionResult(
                speechRanges: [WaveformSpeechRange(start: 0.2, end: 1.4)],
                duration: 2,
                detectorLabel: "WebRTC VAD + APM Noise Suppression (BSD)",
                detectorSource: "webrtc_vad_bsd+webrtc_apm_ns_bsd",
                provenance: AudioSpeechRegionExtractor.provenance(
                    sensitivitySettings: .default,
                    noiseSuppressionEnabled: true,
                    fusionStrategy: .adaptiveHysteresisZCRV1,
                    sourceFPS: 60_000.0 / 1_001.0
                )
            )
        )
        defer { WaveformSpeechRegionCombinedDiskCache.removePayloadForTesting(for: key) }
        WaveformSpeechRegionCombinedDiskCache.removePayloadForTesting(for: key)

        WaveformSpeechRegionCombinedDiskCache.store(expected, for: key)
        #expect(
            WaveformSpeechRegionCombinedDiskCache
                .storedPayloadIsCompressedForTesting(for: key)
        )
        let binaryPayload = try #require(
            WaveformSpeechRegionCombinedDiskCache.payloadForTesting(for: key)
        )
        #expect(binaryPayload.starts(with: Data("TPWVAD01".utf8)))
        let firstLoad = try #require(WaveformSpeechRegionCombinedDiskCache.load(for: key))
        #expect(firstLoad.waveform.waveform == expected.waveform.waveform)
        #expect(firstLoad.waveform.duration == expected.waveform.duration)
        #expect(firstLoad.speech == expected.speech)

        try WaveformSpeechRegionCombinedDiskCache.replacePayloadForTesting(
            binaryPayload,
            for: key
        )
        #expect(
            !WaveformSpeechRegionCombinedDiskCache
                .storedPayloadIsCompressedForTesting(for: key)
        )
        #expect(WaveformSpeechRegionCombinedDiskCache.load(for: key) != nil)
        #expect(
            WaveformSpeechRegionCombinedDiskCache
                .storedPayloadIsCompressedForTesting(for: key)
        )

        let legacyJSON = Data(
            "{\"schema\":\"taption.waveform_speech_region_combined_disk_cache.v1\"}".utf8
        )
        try WaveformSpeechRegionCombinedDiskCache.replacePayloadForTesting(legacyJSON, for: key)
        #expect(WaveformSpeechRegionCombinedDiskCache.load(for: key) == nil)

        WaveformSpeechRegionCombinedDiskCache.store(expected, for: key)
        let regeneratedPayload = try #require(
            WaveformSpeechRegionCombinedDiskCache.payloadForTesting(for: key)
        )
        #expect(regeneratedPayload.starts(with: Data("TPWVAD01".utf8)))
        #expect(
            WaveformSpeechRegionCombinedDiskCache
                .storedPayloadIsCompressedForTesting(for: key)
        )
        #expect(WaveformSpeechRegionCombinedDiskCache.load(for: key) != nil)
    }
}
