import Foundation

// Adapter mapping app subtitle segments into bilingual source captions.
public extension BilingualSubtitleTrackBuilder {
    static func build(
        segments: [SubtitleSegment],
        using stage: any TextEnhancementStage,
        sourceLanguage: String?
    ) async -> [BilingualCaption] {
        let sources = segments.compactMap { segment -> SourceCaption? in
            segment.isGap ? nil : SourceCaption(
                id: segment.id, start: segment.start, end: segment.end, text: segment.text
            )
        }
        return await build(sources, using: stage, sourceLanguage: sourceLanguage)
    }
}
