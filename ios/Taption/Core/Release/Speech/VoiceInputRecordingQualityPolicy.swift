import Foundation

/// A real-time recording-quality verdict for one microphone capture, surfaced on
/// the mic icon (R8). Only the two verdicts that are reliably detectable from a
/// buffer's linear RMS/peak are modeled — clipping (distortion) and low volume.
/// Background-noise detection needs spectral/SNR analysis and is intentionally
/// out of scope here.
nonisolated enum VoiceInputRecordingQuality: String, Equatable, Sendable, Codable {
    case ok
    case lowVolume = "low_volume"
    case clipping

    /// Clipping is the more urgent warning (audible distortion), so it wins when
    /// both conditions trend together.
    var severity: Int {
        switch self {
        case .ok: return 0
        case .lowVolume: return 1
        case .clipping: return 2
        }
    }

    var isWarning: Bool { self != .ok }
}

/// R8 — classifies microphone input quality from linear amplitude values and
/// smooths per-buffer verdicts into a sustained warning with hysteresis, so a
/// single stray sample never flickers the mic icon but sustained clipping / low
/// volume does. Pure and deterministic (a value-type rolling window).
nonisolated enum VoiceInputRecordingQualityPolicy {
    /// Peak (linear 0...1) at or above this is treated as clipping.
    static let clippingPeakThreshold: Float = 0.98
    /// RMS (linear 0...1) below this is treated as too quiet to transcribe well.
    static let lowVolumeRMSThreshold: Float = 0.02

    /// Single-buffer verdict from raw linear RMS + peak amplitude.
    static func classify(rms: Float, peak: Float) -> VoiceInputRecordingQuality {
        if peak >= clippingPeakThreshold {
            return .clipping
        }
        if rms < lowVolumeRMSThreshold {
            return .lowVolume
        }
        return .ok
    }
}

/// Rolling-window smoother over per-buffer verdicts. A verdict must dominate a
/// fraction of the recent window before it becomes the displayed warning, and it
/// clears naturally as clean buffers age in — the hysteresis that keeps the mic
/// icon steady.
nonisolated struct VoiceInputRecordingQualityMonitor: Equatable, Sendable {
    private let windowSize: Int
    private let warnRatio: Double
    private var recent: [VoiceInputRecordingQuality]
    private(set) var warning: VoiceInputRecordingQuality

    init(windowSize: Int = 24, warnRatio: Double = 0.34) {
        self.windowSize = max(1, windowSize)
        self.warnRatio = min(1, max(0, warnRatio))
        self.recent = []
        self.warning = .ok
    }

    /// Ingests one buffer's amplitude, updates the sustained warning, and returns
    /// it. Callers can compare to the previous value to emit an event only on a
    /// change.
    @discardableResult
    mutating func ingest(rms: Float, peak: Float) -> VoiceInputRecordingQuality {
        recent.append(VoiceInputRecordingQualityPolicy.classify(rms: rms, peak: peak))
        if recent.count > windowSize {
            recent.removeFirst(recent.count - windowSize)
        }
        // Denominator is the full window, not the samples seen so far, so the
        // first few buffers of a recording can never trip a warning on their own.
        let threshold = Double(windowSize) * warnRatio
        let clippingCount = recent.reduce(0) { $0 + ($1 == .clipping ? 1 : 0) }
        let lowVolumeCount = recent.reduce(0) { $0 + ($1 == .lowVolume ? 1 : 0) }
        if Double(clippingCount) >= threshold, clippingCount > 0 {
            warning = .clipping
        } else if Double(lowVolumeCount) >= threshold, lowVolumeCount > 0 {
            warning = .lowVolume
        } else {
            warning = .ok
        }
        return warning
    }

    /// Clears history — call when recording (re)starts.
    mutating func reset() {
        recent.removeAll(keepingCapacity: true)
        warning = .ok
    }
}
