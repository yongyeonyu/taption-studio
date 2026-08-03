import Testing
import TaptionSpeechPolicy

struct VoiceInputRecordingQualityPolicyTests {
    @Test func exposesTheFrozenPublicContractVersion() {
        #expect(TaptionSpeechPolicyVersion.current == "01.00.00")
    }

    @Test func classifiesClippingBeforeLowVolume() {
        #expect(VoiceInputRecordingQualityPolicy.classify(rms: 0.001, peak: 1.0) == .clipping)
    }

    @Test func classifiesLowVolumeAndHealthyInput() {
        #expect(VoiceInputRecordingQualityPolicy.classify(rms: 0.01, peak: 0.4) == .lowVolume)
        #expect(VoiceInputRecordingQualityPolicy.classify(rms: 0.12, peak: 0.5) == .ok)
    }

    @Test func monitorRequiresAndClearsASustainedWarning() {
        var monitor = VoiceInputRecordingQualityMonitor(windowSize: 24, warnRatio: 0.34)
        #expect(monitor.ingest(rms: 0.3, peak: 1.0) == .ok)

        for _ in 0..<23 { monitor.ingest(rms: 0.3, peak: 0.99) }
        #expect(monitor.warning == .clipping)

        for _ in 0..<24 { monitor.ingest(rms: 0.12, peak: 0.5) }
        #expect(monitor.warning == .ok)
    }

    @Test func resetClearsTheWarning() {
        var monitor = VoiceInputRecordingQualityMonitor(windowSize: 1, warnRatio: 1)
        monitor.ingest(rms: 0.005, peak: 0.2)
        #expect(monitor.warning == .lowVolume)
        monitor.reset()
        #expect(monitor.warning == .ok)
    }
}
