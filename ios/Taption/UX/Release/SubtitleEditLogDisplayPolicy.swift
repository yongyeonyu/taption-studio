import Foundation

nonisolated enum SubtitleEditLogDisplayPolicy {
    private static let maximumFallbackCharacterCount = 18

    static func displayText(
        forSource source: String?,
        hasUnsavedTimingChange: Bool = false,
        hasUnsavedTextChange: Bool = false
    ) -> String? {
        if hasUnsavedTextChange && hasUnsavedTimingChange {
            return "Text + timing"
        }
        if hasUnsavedTextChange {
            return "Text edit"
        }
        if hasUnsavedTimingChange {
            return "Timing edit"
        }

        guard let source = source?.trimmingCharacters(in: .whitespacesAndNewlines),
              !source.isEmpty else {
            return nil
        }

        let lowercased = source.lowercased()
        switch lowercased {
        case SubtitleSegment.manualAddRowSource:
            return "Manual"
        case "voice_input_pending":
            return "Listening"
        case "voice_input_recognized":
            return "Voice take"
        case "plain_text_seed":
            return "Plain text"
        case "ai_review_manual_srt":
            return "AI review"
        case "paired_srt":
            return "Paired SRT"
        case "synthetic":
            return "Sample"
        case "final":
            return "Final track"
        case "visual":
            return "Visual track"
        default:
            break
        }

        if lowercased.contains("unsupported speech") {
            return "Unavailable"
        }
        if lowercased.contains("whisper") {
            return whisperDisplayText(for: lowercased)
        }
        if lowercased.contains("apple dictation") {
            return appendingLocale("Dictation", from: source)
        }
        if lowercased.contains("apple speech server") {
            return appendingLocale("Apple cloud", from: source)
        }
        if lowercased.contains("apple speech legacy") {
            return appendingLocale("Apple legacy", from: source)
        }
        if lowercased.contains("apple speech") {
            return appendingLocale("Apple STT", from: source)
        }
        if lowercased.contains("roughcut") || lowercased.contains("rough cut") {
            return "Rough cut"
        }
        if lowercased.contains("vad") {
            if lowercased.contains("skip") {
                return "VAD skipped"
            }
            return "VAD result"
        }
        if lowercased.contains("lora") {
            if lowercased.contains("skip") {
                return "LoRA skipped"
            }
            return "LoRA refined"
        }
        if lowercased.contains("deep learning")
            || lowercased.contains(" dl ")
            || lowercased.hasPrefix("dl ")
            || lowercased.hasPrefix("dl_") {
            if lowercased.contains("skip") {
                return "DL skipped"
            }
            return "DL refined"
        }
        if lowercased.contains("cut snap") || lowercased.contains("cut boundary") {
            if lowercased.contains("skip") {
                return "Cut snap skipped"
            }
            return "Cut snapped"
        }
        if lowercased.contains("speaker") {
            if lowercased.contains("skip") {
                return "Speaker skipped"
            }
            return "Speaker assigned"
        }
        if lowercased.contains("failure") || lowercased.contains("review required") {
            return "Needs review"
        }
        if lowercased.contains("srt") {
            return "SRT"
        }
        if lowercased.contains("import") {
            return "Imported"
        }
        if lowercased.contains("manual") {
            return "Manual"
        }

        return fallbackDisplayText(for: source)
    }

    static func contextText(for segment: SubtitleSegment, fps: Double) -> String {
        let safeFPS = fps.isFinite && fps > 0 ? fps : 30
        let startFrame = Int((segment.start * safeFPS).rounded())
        let endFrame = max(startFrame, Int((segment.end * safeFPS).rounded()))
        let duration = max(0, segment.end - segment.start)
        var values = [
            "#\(segment.index)",
            "F\(startFrame)-\(endFrame)",
            String(format: "%.2fs", duration)
        ]
        if let speaker = SpeakerPresentation.normalizedStoredSpeaker(segment.speaker) {
            values.append(speaker)
        }
        return values.joined(separator: " · ")
    }

    private static func whisperDisplayText(for lowercased: String) -> String {
        if lowercased.contains("silence") {
            return "Whisper gap"
        }
        if lowercased.contains("draft") {
            return "Whisper draft"
        }
        if lowercased.contains("final") {
            return "Whisper final"
        }
        if lowercased.contains("proof") {
            return "Whisper proof"
        }
        if lowercased.contains("large") || lowercased.contains("turbo") {
            return "Whisper large"
        }
        if lowercased.contains("medium") {
            return "Whisper medium"
        }
        if lowercased.contains("small") {
            return "Whisper small"
        }
        if lowercased.contains("progressive") {
            return "Whisper live"
        }
        return "Whisper"
    }

    private static func appendingLocale(_ label: String, from source: String) -> String {
        guard let locale = localeSuffix(from: source) else {
            return label
        }
        return "\(label) \(locale)"
    }

    private static func localeSuffix(from source: String) -> String? {
        guard let openIndex = source.lastIndex(of: "("),
              let closeIndex = source.lastIndex(of: ")"),
              openIndex < closeIndex else {
            return nil
        }
        let start = source.index(after: openIndex)
        let candidate = String(source[start..<closeIndex])
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard !candidate.isEmpty else {
            return nil
        }
        let localePattern = #"^[A-Za-z]{2,3}([_-][A-Za-z0-9]{2,8})*$"#
        guard candidate.range(of: localePattern, options: .regularExpression) != nil else {
            return nil
        }
        return candidate.replacingOccurrences(of: "_", with: "-")
    }

    private static func fallbackDisplayText(for source: String) -> String {
        let words = source
            .replacingOccurrences(of: "_", with: " ")
            .replacingOccurrences(of: "-", with: " ")
            .split(whereSeparator: { $0.isWhitespace })
            .prefix(3)
            .joined(separator: " ")
        let label = sentenceCased(words.isEmpty ? source : words)
        guard label.count > maximumFallbackCharacterCount else {
            return label
        }
        return "\(label.prefix(maximumFallbackCharacterCount - 3))..."
    }

    private static func sentenceCased(_ text: String) -> String {
        guard let first = text.first else {
            return text
        }
        return first.uppercased() + text.dropFirst()
    }
}
