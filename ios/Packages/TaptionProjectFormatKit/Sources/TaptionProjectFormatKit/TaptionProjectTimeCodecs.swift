import Foundation

public nonisolated enum TaptionFCPXMLRationalTimeCodec {
    public static func parseSeconds(
        _ raw: String
    ) -> (numerator: Int, denominator: Int)? {
        let trimmed = raw.trimmingCharacters(in: .whitespaces)
        guard trimmed.hasSuffix("s") else { return nil }
        let body = String(trimmed.dropLast())
        guard !body.isEmpty else { return nil }
        if body.contains("/") {
            let parts = body.components(separatedBy: "/")
            guard parts.count == 2,
                  let numerator = Int(parts[0]),
                  let denominator = Int(parts[1]),
                  denominator != 0 else {
                return nil
            }
            return (numerator, denominator)
        }
        guard let numerator = Int(body) else { return nil }
        return (numerator, 1)
    }

    public static func seconds(fromRationalSeconds raw: String) -> Double? {
        guard let parsed = parseSeconds(raw) else { return nil }
        return Double(parsed.numerator) / Double(parsed.denominator)
    }
}

public nonisolated enum TaptionSRTTimestampCodec {
    public static func parse(_ raw: String) -> TimeInterval? {
        let cleaned = raw
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: ",", with: ".")
        let parts = cleaned.split(separator: ":")
        guard parts.count == 3,
              let hours = Double(parts[0]),
              let minutes = Double(parts[1]) else {
            return nil
        }
        let secondsParts = parts[2].split(separator: ".", omittingEmptySubsequences: false)
        guard let seconds = Double(secondsParts[0]) else { return nil }
        let fraction: Double
        if secondsParts.count == 2 {
            guard let value = Double(secondsParts[1]) else { return nil }
            fraction = value / pow(10, Double(secondsParts[1].count))
        } else if secondsParts.count == 1 {
            fraction = 0
        } else {
            return nil
        }
        return hours * 3_600 + minutes * 60 + seconds + fraction
    }

    public static func format(_ time: TimeInterval) -> String {
        let clamped = max(0, time.isFinite ? time : 0)
        let totalMilliseconds = Int((clamped * 1_000).rounded())
        let milliseconds = totalMilliseconds % 1_000
        let totalSeconds = totalMilliseconds / 1_000
        let seconds = totalSeconds % 60
        let totalMinutes = totalSeconds / 60
        let minutes = totalMinutes % 60
        let hours = totalMinutes / 60
        return String(
            format: "%02d:%02d:%02d,%03d",
            hours,
            minutes,
            seconds,
            milliseconds
        )
    }
}
