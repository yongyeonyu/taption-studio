import Foundation
import Testing
@testable import Taption

/// Pins the cache-schema bump that retires waveform/VAD payloads written while
/// an unresolvable frame rate was silently replaced by 30 fps. Both halves are
/// functional: a payload whose header still carries the invented-grid component
/// must fail to restore (so the loader falls through to a fresh decode), while a
/// payload written under the current component must restore unchanged.
@Suite(.serialized)
struct WaveformCacheSchemaInvalidationTests {
    /// The component every pre-fix cache payload was written under.
    private static let inventedGridComponent = "absolute_video_frame_v2"

    private static var currentComponent: String {
        AudioVideoAbsoluteFrameMapper.cacheSchemaComponent
    }

    @Test func inventedGridCacheComponentIsRetired() {
        #expect(Self.currentComponent != Self.inventedGridComponent)
    }

    @Test func combinedDiskCacheDropsInventedGridPayloadAndKeepsCurrentOne() throws {
        let key = "combined-schema-bump-\(UUID().uuidString)"
        let expected = AudioWaveformSpeechExtractionResult(
            waveform: WaveformPeakResult(
                waveform: [0, 0.25, 0.75, 1],
                duration: 2
            ),
            speech: AudioSpeechRegionExtractionResult(
                speechRanges: [WaveformSpeechRange(start: 0.2, end: 1.4)],
                duration: 2,
                detectorLabel: "WebRTC VAD (BSD)",
                detectorSource: "webrtc_vad_bsd"
            )
        )
        defer { WaveformSpeechRegionCombinedDiskCache.removePayloadForTesting(for: key) }
        WaveformSpeechRegionCombinedDiskCache.removePayloadForTesting(for: key)

        WaveformSpeechRegionCombinedDiskCache.store(expected, for: key)
        let currentPayload = try #require(
            WaveformSpeechRegionCombinedDiskCache.payloadForTesting(for: key)
        )
        let restored = try #require(WaveformSpeechRegionCombinedDiskCache.load(for: key))
        #expect(restored.waveform.waveform == expected.waveform.waveform)
        #expect(restored.speech == expected.speech)

        // Same byte count (both components are the same length), so the framing
        // stays valid and only the schema string differs: a restore failure can
        // only come from the schema check, not from a truncated payload.
        let downgraded = Self.replacingComponent(
            in: currentPayload,
            with: Self.inventedGridComponent
        )
        #expect(downgraded.count == currentPayload.count)
        #expect(downgraded != currentPayload)

        try WaveformSpeechRegionCombinedDiskCache.replacePayloadForTesting(downgraded, for: key)
        #expect(WaveformSpeechRegionCombinedDiskCache.load(for: key) == nil)

        // The recomputed result is stored and restored normally afterwards.
        WaveformSpeechRegionCombinedDiskCache.store(expected, for: key)
        let regenerated = try #require(WaveformSpeechRegionCombinedDiskCache.load(for: key))
        #expect(regenerated.waveform.waveform == expected.waveform.waveform)
        #expect(regenerated.speech == expected.speech)
    }

    @Test func peakCacheFramingDropsInventedGridPayloadAndKeepsCurrentOne() throws {
        let key = "peak-schema-bump-\(UUID().uuidString)"
        let currentSchema = "taption.waveform.peak_cache.v3.\(Self.currentComponent)"
        let legacySchema = "taption.waveform.peak_cache.v3.\(Self.inventedGridComponent)"
        let result = WaveformPeakResult(waveform: [0, 0.5, 1], duration: 3)

        let legacyPayload = try #require(
            WaveformPeakBinaryCodec.encode(
                result,
                key: key,
                schema: legacySchema,
                maximumPeakCount: WaveformPeaks.maxDisplayPoints
            )
        )
        #expect(
            WaveformPeakBinaryCodec.decode(
                legacyPayload,
                expectedKey: key,
                schema: currentSchema,
                maximumPeakCount: WaveformPeaks.maxDisplayPoints
            ) == nil
        )

        let currentPayload = try #require(
            WaveformPeakBinaryCodec.encode(
                result,
                key: key,
                schema: currentSchema,
                maximumPeakCount: WaveformPeaks.maxDisplayPoints
            )
        )
        let decoded = try #require(
            WaveformPeakBinaryCodec.decode(
                currentPayload,
                expectedKey: key,
                schema: currentSchema,
                maximumPeakCount: WaveformPeaks.maxDisplayPoints
            )
        )
        #expect(decoded.waveform == result.waveform)
        #expect(decoded.duration == result.duration)
    }

    private static func replacingComponent(
        in payload: Data,
        with replacement: String
    ) -> Data {
        let needle = Data(currentComponent.utf8)
        let substitute = Data(replacement.utf8)
        var output = payload
        var searchStart = output.startIndex
        while searchStart < output.endIndex,
              let found = output.range(of: needle, in: searchStart..<output.endIndex) {
            output.replaceSubrange(found, with: substitute)
            searchStart = output.index(found.lowerBound, offsetBy: substitute.count)
        }
        return output
    }
}
