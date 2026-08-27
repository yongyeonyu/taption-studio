import Combine
import SwiftUI
import UIKit

nonisolated struct SubtitleProofreadingRequest: Equatable {
    let segmentID: UUID
    let sourceText: String
    let sourceRevision: Int
    let wordRange: NSRange
    let anchorScreenRect: CGRect
}

nonisolated struct SubtitleProofreadingSession: Equatable, Identifiable {
    let id: UUID
    let segmentID: UUID
    let sourceText: String
    let sourceRevision: Int
    let wordRange: NSRange
    let anchorScreenRect: CGRect
    let language: String?
    var wordSuggestions: [String]
    var sentenceSuggestions: [String]
    var sentenceAvailability: SubtitleProofreadingSentenceAvailability
}

@MainActor
final class SubtitleProofreadingCoordinator: ObservableObject {
    typealias SentenceSuggestionProvider = @Sendable (
        _ text: String,
        _ language: String?
    ) async -> (
        availability: SubtitleProofreadingSentenceAvailability,
        candidates: [String]
    )

    @Published private(set) var session: SubtitleProofreadingSession?
    private var sentenceTask: Task<Void, Never>?
    private let sentenceSuggestionProvider: SentenceSuggestionProvider

    init(
        sentenceSuggestionProvider: @escaping SentenceSuggestionProvider = {
            text,
            language in
            await SubtitleProofreadingRuntime.sentenceSuggestions(
                for: text,
                language: language
            )
        }
    ) {
        self.sentenceSuggestionProvider = sentenceSuggestionProvider
    }

    func begin(_ request: SubtitleProofreadingRequest) {
        guard SubtitleProofreadingPolicy.wordRange(
            validating: request.wordRange,
            in: request.sourceText
        ) != nil else {
            dismiss()
            return
        }
        sentenceTask?.cancel()
        let generation = UUID()
        let language = SubtitleProofreadingRuntime.language(for: request.sourceText)
        session = SubtitleProofreadingSession(
            id: generation,
            segmentID: request.segmentID,
            sourceText: request.sourceText,
            sourceRevision: request.sourceRevision,
            wordRange: request.wordRange,
            anchorScreenRect: request.anchorScreenRect,
            language: language,
            wordSuggestions: SubtitleProofreadingRuntime.wordSuggestions(
                text: request.sourceText,
                range: request.wordRange,
                language: language
            ),
            sentenceSuggestions: [],
            sentenceAvailability: .loading
        )
        sentenceTask = Task { [weak self] in
            let result = await self?.sentenceSuggestionProvider(
                request.sourceText,
                language
            ) ?? (.unavailable, [])
            guard !Task.isCancelled,
                  let self,
                  self.session?.id == generation else {
                return
            }
            self.session?.sentenceAvailability = result.availability
            self.session?.sentenceSuggestions = result.candidates
        }
    }

    func wordReplacement(_ candidate: String) -> (UUID, String)? {
        guard let session,
              let text = SubtitleProofreadingPolicy.replacingWord(
                in: session.sourceText,
                range: session.wordRange,
                with: candidate
              ) else {
            return nil
        }
        return (session.segmentID, text)
    }

    func sentenceReplacement(_ candidate: String) -> (UUID, String)? {
        guard let session,
              let text = SubtitleProofreadingPolicy.replacingSentence(
                session.sourceText,
                with: candidate
              ) else {
            return nil
        }
        return (session.segmentID, text)
    }

    func invalidate(sourceRevision: Int) {
        guard let session, session.sourceRevision != sourceRevision else { return }
        dismiss()
    }

    func invalidate(targetSegmentID: UUID?) {
        guard let session, session.segmentID != targetSegmentID else { return }
        dismiss()
    }

    func invalidate(segmentID: UUID, sourceText: String) {
        guard let session,
              session.segmentID == segmentID,
              session.sourceText != sourceText else {
            return
        }
        dismiss()
    }

    func dismiss() {
        sentenceTask?.cancel()
        sentenceTask = nil
        session = nil
    }

    deinit {
        sentenceTask?.cancel()
    }
}

nonisolated struct SubtitleProofreadingMappedDisplayLine: Equatable {
    let text: String
    let sourceRange: NSRange?
}

@MainActor
enum SubtitleProofreadingTextHitLayout {
    static func request(
        segmentID: UUID,
        sourceText: String,
        sourceRevision: Int,
        displayLines: [String],
        font: UIFont,
        textAlignment: NSTextAlignment,
        lineSpacing: CGFloat,
        location: CGPoint,
        in view: UIView
    ) -> SubtitleProofreadingRequest? {
        guard !sourceText.isEmpty,
              !displayLines.isEmpty,
              view.bounds.width > 1,
              view.bounds.height > 1 else {
            return nil
        }
        let mappedLines = mappedDisplayLines(
            sourceText: sourceText,
            displayLines: displayLines
        )
        let spacing = max(0, lineSpacing)
        let totalSpacing = spacing * CGFloat(max(0, mappedLines.count - 1))
        let lineHeight = max(
            1,
            (view.bounds.height - totalSpacing) / CGFloat(mappedLines.count)
        )
        let lineStep = lineHeight + spacing
        let lineIndex = min(
            mappedLines.count - 1,
            max(0, Int((location.y / max(1, lineStep)).rounded(.down)))
        )
        let lineOriginY = CGFloat(lineIndex) * lineStep
        guard location.y >= lineOriginY - spacing / 2,
              location.y <= lineOriginY + lineHeight + spacing / 2,
              let sourceLineRange = mappedLines[lineIndex].sourceRange,
              !mappedLines[lineIndex].text.isEmpty else {
            return nil
        }

        let paragraph = NSMutableParagraphStyle()
        paragraph.alignment = textAlignment
        let storage = NSTextStorage(
            attributedString: NSAttributedString(
                string: mappedLines[lineIndex].text,
                attributes: [
                    .font: font,
                    .paragraphStyle: paragraph
                ]
            )
        )
        let layout = NSLayoutManager()
        let container = NSTextContainer(
            size: CGSize(width: view.bounds.width, height: lineHeight)
        )
        container.lineFragmentPadding = 0
        container.maximumNumberOfLines = 1
        container.lineBreakMode = .byTruncatingTail
        layout.addTextContainer(container)
        storage.addLayoutManager(layout)
        layout.ensureLayout(for: container)

        let usedRect = layout.usedRect(for: container)
        let renderedOffsetY = lineOriginY
            + max(0, (lineHeight - usedRect.height) / 2)
            - usedRect.minY
        let renderedUsedRect = usedRect.offsetBy(dx: 0, dy: renderedOffsetY)
        guard renderedUsedRect.insetBy(dx: -2, dy: -2).contains(location) else {
            return nil
        }
        let localLocation = CGPoint(
            x: location.x,
            y: location.y - renderedOffsetY
        )
        var fraction: CGFloat = 0
        let glyphIndex = layout.glyphIndex(
            for: localLocation,
            in: container,
            fractionOfDistanceThroughGlyph: &fraction
        )
        guard glyphIndex < layout.numberOfGlyphs else { return nil }
        let glyphRect = layout.boundingRect(
            forGlyphRange: NSRange(location: glyphIndex, length: 1),
            in: container
        ).offsetBy(dx: 0, dy: renderedOffsetY)
        guard glyphRect.insetBy(dx: -2, dy: -2).contains(location) else {
            return nil
        }
        let localCharacterIndex = layout.characterIndexForGlyph(at: glyphIndex)
        let characterIndex = sourceLineRange.location + localCharacterIndex
        guard let wordRange = SubtitleProofreadingPolicy.wordRange(
            containingUTF16Offset: characterIndex,
            in: sourceText
        ) else {
            return nil
        }
        let visibleWordRange = NSIntersectionRange(wordRange, sourceLineRange)
        guard visibleWordRange.length > 0 else { return nil }
        let localWordRange = NSRange(
            location: visibleWordRange.location - sourceLineRange.location,
            length: visibleWordRange.length
        )
        let wordGlyphRange = layout.glyphRange(
            forCharacterRange: localWordRange,
            actualCharacterRange: nil
        )
        let localAnchor = layout.boundingRect(
            forGlyphRange: wordGlyphRange,
            in: container
        )
            .offsetBy(dx: 0, dy: renderedOffsetY)
            .insetBy(dx: -2, dy: -1)
        return SubtitleProofreadingRequest(
            segmentID: segmentID,
            sourceText: sourceText,
            sourceRevision: sourceRevision,
            wordRange: wordRange,
            anchorScreenRect: view.convert(localAnchor, to: nil)
        )
    }

    static func mappedDisplayLines(
        sourceText: String,
        displayLines: [String]
    ) -> [SubtitleProofreadingMappedDisplayLine] {
        let source = sourceText as NSString
        let marker = SubtitleEditorLineWrappingPolicy.explicitLineBreakMarker
        let markerSuffix = " \(marker)"
        var cursor = 0

        return displayLines.map { displayLine in
            var visibleText = displayLine == " " ? "" : displayLine
            var endsAtExplicitBreak = false
            if visibleText == marker {
                visibleText = ""
                endsAtExplicitBreak = true
            } else if visibleText.hasSuffix(markerSuffix) {
                let searchRange = NSRange(
                    location: cursor,
                    length: max(0, source.length - cursor)
                )
                let exactRange = source.range(
                    of: visibleText,
                    options: [],
                    range: searchRange
                )
                let newlineRange = source.range(
                    of: "\n",
                    options: [],
                    range: searchRange
                )
                if exactRange.location == NSNotFound
                    || (newlineRange.location != NSNotFound
                        && newlineRange.location < exactRange.location) {
                    visibleText = (visibleText as NSString).substring(
                        to: (visibleText as NSString).length
                            - (markerSuffix as NSString).length
                    )
                    endsAtExplicitBreak = true
                }
            }

            let sourceRange: NSRange? = {
                guard !visibleText.isEmpty, cursor <= source.length else {
                    return nil
                }
                let range = source.range(
                    of: visibleText,
                    options: [],
                    range: NSRange(
                        location: cursor,
                        length: max(0, source.length - cursor)
                    )
                )
                guard range.location != NSNotFound else { return nil }
                cursor = NSMaxRange(range)
                return range
            }()

            if endsAtExplicitBreak, cursor <= source.length {
                let newlineRange = source.range(
                    of: "\n",
                    options: [],
                    range: NSRange(
                        location: cursor,
                        length: max(0, source.length - cursor)
                    )
                )
                if newlineRange.location != NSNotFound {
                    cursor = NSMaxRange(newlineRange)
                }
            }
            return SubtitleProofreadingMappedDisplayLine(
                text: visibleText,
                sourceRange: sourceRange
            )
        }
    }
}
