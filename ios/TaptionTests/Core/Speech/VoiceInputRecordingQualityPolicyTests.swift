import Foundation
import Testing
import TaptionSpeechPolicy
@testable import Taption

struct VoiceInputRecordingQualityPolicyTests {
    // MARK: - Single-buffer classification

    @Test func classifiesClippingByPeak() {
        #expect(VoiceInputRecordingQualityPolicy.classify(rms: 0.3, peak: 0.99) == .clipping)
    }

    @Test func classifiesLowVolumeByRMS() {
        #expect(VoiceInputRecordingQualityPolicy.classify(rms: 0.01, peak: 0.4) == .lowVolume)
    }

    @Test func classifiesHealthyLevelAsOK() {
        #expect(VoiceInputRecordingQualityPolicy.classify(rms: 0.12, peak: 0.5) == .ok)
    }

    @Test func clippingWinsOverLowVolume() {
        // Peak clips even though RMS is quiet — distortion is the priority.
        #expect(VoiceInputRecordingQualityPolicy.classify(rms: 0.001, peak: 1.0) == .clipping)
    }

    // MARK: - Sustained monitor

    @Test func sustainedClippingRaisesWarning() {
        var monitor = VoiceInputRecordingQualityMonitor(windowSize: 24, warnRatio: 0.34)
        for _ in 0..<24 { monitor.ingest(rms: 0.3, peak: 0.99) }
        #expect(monitor.warning == .clipping)
    }

    @Test func isolatedClipDoesNotWarn() {
        var monitor = VoiceInputRecordingQualityMonitor(windowSize: 24, warnRatio: 0.34)
        for _ in 0..<23 { monitor.ingest(rms: 0.12, peak: 0.5) }
        monitor.ingest(rms: 0.3, peak: 1.0) // one clip among healthy buffers
        #expect(monitor.warning == .ok)
    }

    @Test func firstBufferNeverWarns() {
        var monitor = VoiceInputRecordingQualityMonitor(windowSize: 24, warnRatio: 0.34)
        let verdict = monitor.ingest(rms: 0.3, peak: 1.0)
        #expect(verdict == .ok)
    }

    @Test func warningClearsAsCleanBuffersAgeIn() {
        var monitor = VoiceInputRecordingQualityMonitor(windowSize: 24, warnRatio: 0.34)
        for _ in 0..<24 { monitor.ingest(rms: 0.3, peak: 0.99) }
        #expect(monitor.warning == .clipping)
        for _ in 0..<24 { monitor.ingest(rms: 0.12, peak: 0.5) }
        #expect(monitor.warning == .ok)
    }

    @Test func sustainedLowVolumeRaisesWarning() {
        var monitor = VoiceInputRecordingQualityMonitor(windowSize: 24, warnRatio: 0.34)
        for _ in 0..<24 { monitor.ingest(rms: 0.005, peak: 0.2) }
        #expect(monitor.warning == .lowVolume)
    }

    @Test func resetClearsWarning() {
        var monitor = VoiceInputRecordingQualityMonitor(windowSize: 24, warnRatio: 0.34)
        for _ in 0..<24 { monitor.ingest(rms: 0.3, peak: 0.99) }
        #expect(monitor.warning == .clipping)
        monitor.reset()
        #expect(monitor.warning == .ok)
    }
}
