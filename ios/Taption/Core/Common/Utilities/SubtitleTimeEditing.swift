import Foundation

nonisolated enum SubtitleTimeEditing {
    typealias TimeComponents = (minutes: Int, seconds: Int, centiseconds: Int)
    private static let frameInputPrefix = "frame:"

    static func displayString(
        for time: TimeInterval,
        includesCentiseconds: Bool = true
    ) -> String {
        let clamped = max(0, time.isFinite ? time : 0)
        let totalCentiseconds = max(0, Int((clamped * 100).rounded()))
        let components = components(fromCentiseconds: totalCentiseconds)
        let totalMinutes = components.minutes
        let secondsWithinMinute = components.seconds
        guard includesCentiseconds else {
            return String(format: "%02d:%02d", totalMinutes, secondsWithinMinute)
        }
        return String(format: "%02d:%02d.%02d", totalMinutes, secondsWithinMinute, components.centiseconds)
    }

    static func split(_ time: TimeInterval) -> TimeComponents {
        let clamped = max(0, time.isFinite ? time : 0)
        return components(fromCentiseconds: Int((clamped * 100).rounded()))
    }

    static func time(from components: TimeComponents) -> TimeInterval {
        timeInterval(
            minutes: components.minutes,
            seconds: components.seconds,
            centiseconds: components.centiseconds
        )
    }

    static func timeInterval(
        minutes: Int,
        seconds: Int,
        centiseconds: Int
    ) -> TimeInterval {
        Double(max(0, totalCentiseconds(for: minutes, seconds: seconds, centiseconds: centiseconds))) / 100
    }

    static func components(
        minutes: Int,
        seconds: Int,
        centiseconds: Int
    ) -> TimeComponents {
        components(fromCentiseconds: totalCentiseconds(for: minutes, seconds: seconds, centiseconds: centiseconds))
    }

    static func clamp(
        minutes: Int,
        seconds: Int,
        centiseconds: Int
    ) -> TimeComponents {
        components(minutes: minutes, seconds: seconds, centiseconds: centiseconds)
    }

    static func frameInputString(_ frame: Int) -> String {
        "\(frameInputPrefix)\(max(0, frame))"
    }

    static func parse(_ rawValue: String, fps: Double? = nil) -> TimeInterval? {
        let trimmed = rawValue.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        if trimmed.lowercased().hasPrefix(frameInputPrefix) {
            guard let fps,
                  let frame = Int(trimmed.dropFirst(frameInputPrefix.count)),
                  frame >= 0 else {
                return nil
            }
            return FrameClockSync.time(for: frame, fps: fps)
        }

        let normalized = trimmed.replacingOccurrences(of: ",", with: ".")
        let components = normalized.split(separator: ":").map(String.init)
        guard components.count == 2 || components.count == 3 else { return nil }

        let secondsComponent = components.last ?? ""
        guard let seconds = Double(secondsComponent) else { return nil }

        if components.count == 2 {
            guard let minutes = Double(components[0]) else { return nil }
            return max(0, minutes * 60 + seconds)
        }

        guard let hours = Double(components[0]),
              let minutes = Double(components[1]) else {
            return nil
        }
        return max(0, hours * 3600 + minutes * 60 + seconds)
    }

    private static func totalCentiseconds(for minutes: Int, seconds: Int, centiseconds: Int) -> Int {
        (minutes * 6_000) + (seconds * 100) + centiseconds
    }

    private static func components(fromCentiseconds: Int) -> TimeComponents {
        let clamped = max(0, fromCentiseconds)
        let minutes = clamped / 6_000
        let seconds = (clamped % 6_000) / 100
        let centiseconds = clamped % 100
        return (minutes: minutes, seconds: seconds, centiseconds: centiseconds)
    }
}
