import Foundation

enum TimelineRenderPerformanceTuning {
    enum WaveformColumnMode: String {
        case baseline
        case optimizedLegacy = "optimized_legacy"
        case optimized
    }

    static let defaultUsesSubtitleSegmentDrawingGroup = false

    static var usesSubtitleSegmentDrawingGroup: Bool {
        boolValue(
            name: "AISS_SUBTITLE_SEGMENT_DRAWING_GROUP",
            defaultValue: defaultUsesSubtitleSegmentDrawingGroup
        )
    }

    static var subtitleRenderWindowMarginFactor: Double {
        doubleValue(
            name: "AISS_SUBTITLE_RENDER_MARGIN_FACTOR",
            defaultValue: 0.28,
            range: 0.2...0.8
        )
    }

    static var waveformColumnMode: WaveformColumnMode {
        guard let rawValue = environmentValue("AISS_WAVEFORM_COLUMNS_MODE"),
              let mode = WaveformColumnMode(rawValue: rawValue) else {
            return .optimized
        }
        return mode
    }

    private static func boolValue(name: String, defaultValue: Bool) -> Bool {
        guard let rawValue = environmentValue(name) else {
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

    private static func doubleValue(
        name: String,
        defaultValue: Double,
        range: ClosedRange<Double>
    ) -> Double {
        guard let rawValue = environmentValue(name),
              let value = Double(rawValue),
              value.isFinite else {
            return defaultValue
        }
        return min(range.upperBound, max(range.lowerBound, value))
    }

    private static func environmentValue(_ name: String) -> String? {
        guard let value = getenv(name) else { return nil }
        return String(cString: value)
    }
}
