import Foundation

/// A caption paired with its translation (idea E). Timing is preserved from the
/// source; only text differs.
public nonisolated struct BilingualCaption: Equatable, Sendable {
    public let id: UUID
    public let start: TimeInterval
    public let end: TimeInterval
    public let sourceText: String
    public let translatedText: String
}

/// A source caption fed to the bilingual builder (decoupled from SubtitleSegment
/// so the orchestration is pure and testable).
public nonisolated struct SourceCaption: Equatable, Sendable {
    public let id: UUID
    public let start: TimeInterval
    public let end: TimeInterval
    public let text: String
    public init(id: UUID = UUID(), start: TimeInterval, end: TimeInterval, text: String) {
        self.id = id; self.start = start; self.end = end; self.text = text
    }
}

/// Builds a parallel translated track by running each caption's text through a
/// text-enhancement stage (the on-device `TranslateStage` in production; a mock
/// in tests). Orchestration only — the actual translation lives in the stage,
/// which is Dex device work. Timing untouched.
public nonisolated enum BilingualSubtitleTrackBuilder {
    public static func build(
        _ captions: [SourceCaption],
        using stage: any TextEnhancementStage,
        sourceLanguage: String?
    ) async -> [BilingualCaption] {
        var result: [BilingualCaption] = []
        result.reserveCapacity(captions.count)
        for caption in captions {
            let translated = await stage.enhance(caption.text, language: sourceLanguage)
            result.append(
                BilingualCaption(
                    id: caption.id,
                    start: caption.start,
                    end: caption.end,
                    sourceText: caption.text,
                    translatedText: translated
                )
            )
        }
        return result
    }

    /// Renders the bilingual track as SRT with the source line above its
    /// translation. Pure/device-free; wiring into the app's SRT/FCPXML export
    /// pipeline is a merge-time hook.
    public static func bilingualSRT(_ captions: [BilingualCaption]) -> String {
        var lines: [String] = []
        for (index, caption) in captions.enumerated() {
            lines.append("\(index + 1)")
            lines.append("\(srtTimecode(caption.start)) --> \(srtTimecode(caption.end))")
            lines.append(caption.sourceText)
            if !caption.translatedText.isEmpty, caption.translatedText != caption.sourceText {
                lines.append(caption.translatedText)
            }
            lines.append("")
        }
        return lines.joined(separator: "\n")
    }

    static func srtTimecode(_ seconds: TimeInterval) -> String {
        SRTFormatter.timestampString(for: seconds)
    }
}
