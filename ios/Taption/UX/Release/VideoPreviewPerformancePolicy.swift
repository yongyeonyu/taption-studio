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
        profile.deferredWaveformLoadDelayNanoseconds
    }

    static func deferredWaveformSpeechRegionLoadDelayNanoseconds(for profile: DeviceResourceProfile) -> UInt64 {
        max(
            profile.deferredWaveformLoadDelayNanoseconds,
            deferredWaveformSpeechRegionMinimumDelayNanoseconds(for: profile)
        )
    }

    static var usesDisplayOnly720pHint: Bool {
        boolValue(name: "AISS_VIDEO_PREVIEW_720P_HINT", defaultValue: true)
    }

    static var minimizesStartupLatency: Bool {
        boolValue(name: "AISS_VIDEO_PREVIEW_FAST_STARTUP", defaultValue: false)
    }

    static var waitsToMinimizeStalling: Bool {
        !minimizesStartupLatency
    }

    static func applyPreviewTuning(to item: AVPlayerItem) {
        item.preferredPeakBitRate = 0
        guard usesDisplayOnly720pHint else { return }
        let maximumResolution = displayOnlyMaximumResolution
        if maximumResolution == .zero {
            item.preferredMaximumResolution = .zero
        } else {
            item.preferredMaximumResolution = maximumResolution
        }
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
