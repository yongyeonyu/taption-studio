/// A real-time recording-quality verdict for one microphone capture. Only
/// clipping and low volume are modeled because they are deterministically
/// detectable from a buffer's linear RMS and peak values.
public enum VoiceInputRecordingQuality: String, Equatable, Sendable, Codable {
    case ok
    case lowVolume = "low_volume"
    case clipping
}

/// Classifies microphone input quality from linear amplitude values.
public enum VoiceInputRecordingQualityPolicy {
    /// Peak (linear 0...1) at or above this is treated as clipping.
    public static let clippingPeakThreshold: Float = 0.98
    /// RMS (linear 0...1) below this is treated as too quiet to transcribe well.
    public static let lowVolumeRMSThreshold: Float = 0.02

    /// Returns the single-buffer verdict from raw linear RMS and peak amplitude.
    public static func classify(rms: Float, peak: Float) -> VoiceInputRecordingQuality {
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
/// fraction of the recent window before it becomes the displayed warning, and
/// clean buffers clear it as they age in.
public struct VoiceInputRecordingQualityMonitor: Equatable, Sendable {
    private let windowSize: Int
    private let warnRatio: Double
    private var recent: [VoiceInputRecordingQuality]
    public private(set) var warning: VoiceInputRecordingQuality

    public init(windowSize: Int = 24, warnRatio: Double = 0.34) {
        self.windowSize = max(1, windowSize)
        self.warnRatio = min(1, max(0, warnRatio))
        self.recent = []
        self.warning = .ok
    }

    /// Ingests one buffer amplitude, updates the sustained warning, and returns
    /// the new warning.
    @discardableResult
    public mutating func ingest(rms: Float, peak: Float) -> VoiceInputRecordingQuality {
        recent.append(VoiceInputRecordingQualityPolicy.classify(rms: rms, peak: peak))
        if recent.count > windowSize {
            recent.removeFirst(recent.count - windowSize)
        }

        // Use the complete window as the denominator so isolated early samples
        // cannot make the capture UI flicker into a warning state.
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

    /// Clears the rolling history when a recording starts again.
    public mutating func reset() {
        recent.removeAll(keepingCapacity: true)
        warning = .ok
    }
}
