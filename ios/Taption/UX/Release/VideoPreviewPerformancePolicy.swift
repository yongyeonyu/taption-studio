import AVFoundation
import CoreGraphics

enum VideoPreviewPerformancePolicy {
    static var proxyMaximumResolution: CGSize {
        VideoPreviewProxyPolicy.maximumResolution
    }

    static var preferredForwardBufferDuration: TimeInterval {
        if let rawValue = ProcessInfo.processInfo.environment[
            "AISS_VIDEO_PREVIEW_FORWARD_BUFFER_SECONDS"
        ],
        let override = TimeInterval(rawValue),
        override.isFinite,
        override >= 0 {
            return override
        }
        return DeviceResourceManager.currentProfile().preferredForwardBufferDuration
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

nonisolated enum ProjectOpenWaveformGateStatus: Equatable, Sendable {
    case waitingForPlayer
    case playerReady
    case playerFailed
    case playerUnavailable
}

/// Protects the first video frame and immediate editor interaction from a
/// simultaneous full-media waveform decode. The waveform remains independent
/// background work: release it after the player is ready, or after a bounded
/// fail-open timeout so an unhealthy player never suppresses waveform forever.
nonisolated enum ProjectOpenWaveformGatePolicy {
    static let pollIntervalNanoseconds: UInt64 = 50_000_000
    static let maximumWaitNanoseconds: UInt64 = 5_000_000_000
    // Keep the first visible frame and the owner's first timeline gesture clear
    // of a cold full-media audio decode. The extraction remains bounded by the
    // fail-open timeout and starts automatically after this short launch grace.
    static let postPlayerReadySettleNanoseconds: UInt64 = 1_500_000_000
    // Require a continuous quiet window after that grace. One point-in-time
    // idle check races the first UIKit touch and can launch the decode after a
    // drag has already begun.
    static let interactionIdleSettleNanoseconds: UInt64 = 750_000_000

    static func releaseReason(
        status: ProjectOpenWaveformGateStatus,
        elapsedNanoseconds: UInt64
    ) -> String? {
        switch status {
        case .playerReady:
            return "player_ready"
        case .playerFailed:
            return "player_failed"
        case .playerUnavailable:
            return "player_unavailable"
        case .waitingForPlayer:
            return elapsedNanoseconds >= maximumWaitNanoseconds
                ? "player_ready_timeout"
                : nil
        }
    }
}
