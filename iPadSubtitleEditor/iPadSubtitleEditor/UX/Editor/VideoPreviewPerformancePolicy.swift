import AVFoundation
import CoreGraphics

enum VideoPreviewPerformancePolicy {
    static let displayOnlyMaximumResolution = CGSize(width: 1280, height: 720)

    static var usesDisplayOnly720pHint: Bool {
        boolValue(name: "AISS_VIDEO_PREVIEW_720P_HINT", defaultValue: true)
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
