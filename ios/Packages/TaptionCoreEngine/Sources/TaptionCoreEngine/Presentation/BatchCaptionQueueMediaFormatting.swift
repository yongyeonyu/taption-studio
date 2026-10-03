import Foundation

/// Presentation-only formatting. Never changes source FPS or media time.
public enum PackagedBatchCaptionQueueMediaFormatting {
    public static func duration(_ seconds: Double) -> String {
        guard seconds.isFinite else { return "–" }
        let rounded = max(0, seconds.rounded())
        guard rounded < Double(Int.max) else { return "–" }
        let total = Int(rounded)
        let hours = total / 3_600
        let minutes = (total % 3_600) / 60
        let remainder = total % 60
        if hours > 0 { return "\(hours):" + String(format: "%02d:%02d", minutes, remainder) }
        return String(format: "%d:%02d", minutes, remainder)
    }

    public static func fps(_ value: Double) -> String {
        guard value.isFinite, value > 0, value < Double(Int.max) else { return "–" }
        return value.rounded() == value ? String(Int(value)) : String(format: "%.2f", value)
    }
}
