import AVFoundation
import CoreGraphics

enum VideoPreviewPerformancePolicy {
    static var proxyMaximumResolution: CGSize {
        VideoPreviewProxyPolicy.maximumResolution
    }

    static var preferredForwardBufferDuration: TimeInterval {
        DeviceResourceManager.currentProfile().preferredForwardBufferDuration
    }

    static var deferredMetadataLoadDelayNanoseconds: UInt64 {
        deferredMetadataLoadDelayNanoseconds(for: DeviceResourceManager.currentProfile())
    }

    static var deferredWaveformLoadDelayNanoseconds: UInt64 {
        deferredWaveformLoadDelayNanoseconds(for: DeviceResourceManager.currentProfile())
    }

    static var deferredWaveformSpeechRegionLoadDelayNanoseconds: UInt64 {
        deferredWaveformSpeechRegionLoadDelayNanoseconds(for: DeviceResourceManager.currentProfile())
    }

    static func deferredMetadataLoadDelayNanoseconds(for profile: DeviceResourceProfile) -> UInt64 {
        profile.deferredMetadataLoadDelayNanoseconds
    }

    static func deferredWaveformLoadDelayNanoseconds(for profile: DeviceResourceProfile) -> UInt64 {
        // Start final waveform extraction as soon as metadata is ready. The
        // completed result is now published atomically, so delaying extraction
        // no longer protects the editor from progressive render churn.
        0
    }

    static func deferredWaveformSpeechRegionLoadDelayNanoseconds(for profile: DeviceResourceProfile) -> UInt64 {
        max(
            profile.deferredWaveformLoadDelayNanoseconds,
            deferredWaveformSpeechRegionMinimumDelayNanoseconds(for: profile)
        )
    }

    static var minimizesStartupLatency: Bool {
        boolValue(name: "AISS_VIDEO_PREVIEW_FAST_STARTUP", defaultValue: false)
    }

    static var waitsToMinimizeStalling: Bool {
        !minimizesStartupLatency
    }

    static func applyPreviewTuning(to item: AVPlayerItem) {
        item.preferredPeakBitRate = 0
        // This property does not create a low-resolution decode path for local
        // files. Real preview scaling is owned by VideoPreviewProxyService.
        item.preferredMaximumResolution = .zero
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

    private static func deferredWaveformSpeechRegionMinimumDelayNanoseconds(
        for profile: DeviceResourceProfile
    ) -> UInt64 {
        switch profile.performanceTier {
        case .high:
            return 1_200_000_000
        case .medium:
            return 1_400_000_000
        case .low:
            return 1_800_000_000
        }
    }
}
