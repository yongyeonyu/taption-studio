import AVFoundation
import CoreGraphics

enum VideoPreviewPerformancePolicy {
    static var displayOnlyMaximumResolution: CGSize {
        DeviceResourceManager.currentProfile().preferredPreviewMaximumResolution
    }

    static var preferredForwardBufferDuration: TimeInterval {
        DeviceResourceManager.currentProfile().preferredForwardBufferDuration
    }

    static var deferredMetadataLoadDelayNanoseconds: UInt64 {
        DeviceResourceManager.currentProfile().deferredMetadataLoadDelayNanoseconds
    }

    static var deferredWaveformLoadDelayNanoseconds: UInt64 {
        DeviceResourceManager.currentProfile().deferredWaveformLoadDelayNanoseconds
    }

    static var deferredWaveformSpeechRegionLoadDelayNanoseconds: UInt64 {
        let profile = DeviceResourceManager.currentProfile()
        switch profile.performanceTier {
        case .high:
            return 150_000_000
        case .medium:
            return 220_000_000
        case .low:
            return 360_000_000
        }
    }

    static var usesDisplayOnly720pHint: Bool {
        boolValue(name: "AISS_VIDEO_PREVIEW_720P_HINT", defaultValue: true)
    }

    static var minimizesStartupLatency: Bool {
        boolValue(name: "AISS_VIDEO_PREVIEW_FAST_STARTUP", defaultValue: true)
    }

    static func applyPreviewTuning(to item: AVPlayerItem) {
        guard usesDisplayOnly720pHint else { return }
        item.preferredMaximumResolution = displayOnlyMaximumResolution
    }

    private static func boolValue(name: String, defaultValue: Bool) -> Bool {
        guard let rawValue = ProcessInfo.processInfo.environment[name] else {
            return defaultValue
        }
        switch rawValue.lowercased() {
        case "1", "true", "yes", "on":
            return true
        case "0", "false", "no", "off":
            return false
        default:
            return defaultValue
        }
    }
}
