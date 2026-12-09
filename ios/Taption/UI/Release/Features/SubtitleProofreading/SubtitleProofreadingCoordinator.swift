import Combine
import SwiftUI
import TaptionSubtitlePolicy
import UIKit

nonisolated struct SubtitleProofreadingRequest: Equatable {
    let segmentID: UUID
    let sourceText: String
    let sourceRevision: Int
    let wordRange: NSRange
    let anchorScreenRect: CGRect
    let protectedTextScreenRect: CGRect
    var seedWordSuggestions: [String]
    /// Opens the popup on a whole-line proposal instead of word suggestions.
    var lineProposal: String?

    init(
        segmentID: UUID,
        sourceText: String,
        sourceRevision: Int,
        wordRange: NSRange,
        anchorScreenRect: CGRect,
        protectedTextScreenRect: CGRect? = nil,
        seedWordSuggestions: [String] = [],
        lineProposal: String? = nil
    ) {
        self.segmentID = segmentID
        self.sourceText = sourceText
        self.sourceRevision = sourceRevision
        self.wordRange = wordRange
        self.anchorScreenRect = anchorScreenRect
        self.protectedTextScreenRect = protectedTextScreenRect ?? anchorScreenRect
        self.seedWordSuggestions = seedWordSuggestions
        self.lineProposal = lineProposal
    }
}

nonisolated struct SubtitleProofreadingSession: Equatable, Identifiable {
    let id: UUID
    let segmentID: UUID
    let sourceText: String
    let sourceRevision: Int
    let wordRange: NSRange
    let anchorScreenRect: CGRect
    let protectedTextScreenRect: CGRect
    let language: String?
    var wordSuggestions: [String]
    var sentenceSuggestions: [String]
    var sentenceAvailability: SubtitleProofreadingSentenceAvailability
    /// The proposed replacement of the whole line, when the session shows one.
    var lineProposal: String? = nil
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
        if let lineProposal = request.lineProposal {
            // A line proposal is complete as it is: nothing else is asked.
            sentenceTask = nil
            session = SubtitleProofreadingSession(
                id: generation,
                segmentID: request.segmentID,
                sourceText: request.sourceText,
                sourceRevision: request.sourceRevision,
                wordRange: request.wordRange,
                anchorScreenRect: request.anchorScreenRect,
                protectedTextScreenRect: request.protectedTextScreenRect,
                language: language,
                wordSuggestions: [],
                sentenceSuggestions: [],
                sentenceAvailability: .available,
                lineProposal: lineProposal
            )
            return
        }
        var seenWordSuggestions: Set<String> = []
        let wordSuggestions = (
            request.seedWordSuggestions
                + SubtitleProofreadingRuntime.wordSuggestions(
                    text: request.sourceText,
                    range: request.wordRange,
                    language: language
                )
        ).filter {
            !$0.isEmpty && seenWordSuggestions.insert($0).inserted
        }
        session = SubtitleProofreadingSession(
            id: generation,
            segmentID: request.segmentID,
            sourceText: request.sourceText,
            sourceRevision: request.sourceRevision,
            wordRange: request.wordRange,
            anchorScreenRect: request.anchorScreenRect,
            protectedTextScreenRect: request.protectedTextScreenRect,
            language: language,
            wordSuggestions: wordSuggestions,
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

nonisolated struct SubtitleProofreadingMarkedWordLayout: Equatable, Identifiable {
    nonisolated struct ID: Equatable, Hashable {
        let findingID: SubtitleProofreadingFinding.ID
        let fragmentIndex: Int
    }

    let finding: SubtitleProofreadingFinding
    let rect: CGRect
    let fragmentIndex: Int

    var id: ID {
        ID(findingID: finding.id, fragmentIndex: fragmentIndex)
    }
}

nonisolated enum SubtitleProofreadingUnderlineGeometry {
    static let amplitude: CGFloat = 1.15
    static let wavelength: CGFloat = 4
    static let lineWidth: CGFloat = 1.25
    /// Whole-line proposals use a straight dotted line, so the two kinds of
    /// mark differ by shape and not only by colour.
    static let lineProposalDash: [CGFloat] = [2, 3]

    static func lineProposalPath(under rect: CGRect) -> CGPath {
        let path = CGMutablePath()
        guard rect.width > 0, rect.height > 0 else { return path }
        let baseline = rect.maxY + amplitude
        path.move(to: CGPoint(x: rect.minX, y: baseline))
        path.addLine(to: CGPoint(x: rect.maxX, y: baseline))
        return path
    }

    static func path(under rect: CGRect) -> CGPath {
        let path = CGMutablePath()
        guard rect.width > 0, rect.height > 0 else { return path }
        let baseline = rect.maxY + amplitude
        path.move(to: CGPoint(x: rect.minX, y: baseline))
        var x = rect.minX + 0.5
        while x < rect.maxX {
            let phase = (x - rect.minX) / wavelength * .pi * 2
            path.addLine(
                to: CGPoint(
                    x: x,
                    y: baseline + sin(phase) * amplitude
                )
            )
            x += 0.5
        }
        path.addLine(to: CGPoint(x: rect.maxX, y: baseline))
        return path
    }
}

@MainActor
enum SubtitleProofreadingTextHitLayout {
    private struct PreparedLineLayout {
        let storage: NSTextStorage
        let layout: NSLayoutManager
        let container: NSTextContainer
        let renderedOffsetY: CGFloat
        let renderedUsedRect: CGRect
    }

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

        let prepared = prepareLineLayout(
            text: mappedLines[lineIndex].text,
            font: font,
            textAlignment: textAlignment,
            width: view.bounds.width,
            lineHeight: lineHeight,
            lineOriginY: lineOriginY
        )
        guard prepared.renderedUsedRect.insetBy(dx: -2, dy: -2).contains(location) else {
            return nil
        }
        let localLocation = CGPoint(
            x: location.x,
            y: location.y - prepared.renderedOffsetY
        )
        var fraction: CGFloat = 0
        let glyphIndex = prepared.layout.glyphIndex(
            for: localLocation,
            in: prepared.container,
            fractionOfDistanceThroughGlyph: &fraction
        )
        guard glyphIndex < prepared.layout.numberOfGlyphs else { return nil }
        let glyphRect = prepared.layout.boundingRect(
            forGlyphRange: NSRange(location: glyphIndex, length: 1),
            in: prepared.container
        ).offsetBy(dx: 0, dy: prepared.renderedOffsetY)
        guard glyphRect.insetBy(dx: -2, dy: -2).contains(location) else {
            return nil
        }
        let localCharacterIndex = prepared.layout.characterIndexForGlyph(at: glyphIndex)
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
        let wordGlyphRange = prepared.layout.glyphRange(
            forCharacterRange: localWordRange,
            actualCharacterRange: nil
        )
        let localAnchor = prepared.layout.boundingRect(
            forGlyphRange: wordGlyphRange,
            in: prepared.container
        )
            .offsetBy(dx: 0, dy: prepared.renderedOffsetY)
            .insetBy(dx: -2, dy: -1)
        return SubtitleProofreadingRequest(
            segmentID: segmentID,
            sourceText: sourceText,
            sourceRevision: sourceRevision,
            wordRange: wordRange,
            anchorScreenRect: view.convert(localAnchor, to: nil),
            protectedTextScreenRect: view.convert(view.bounds, to: nil)
        )
    }

    static func markedWordLayouts(
        sourceText: String,
        displayLines: [String],
        findings: [SubtitleProofreadingFinding],
        font: UIFont,
        textAlignment: NSTextAlignment,
        lineSpacing: CGFloat,
        lineHeight: CGFloat,
        size: CGSize
    ) -> [SubtitleProofreadingMarkedWordLayout] {
        guard !sourceText.isEmpty,
              !displayLines.isEmpty,
              !findings.isEmpty,
              size.width > 1,
              size.height > 1 else {
            return []
        }
        let mappedLines = mappedDisplayLines(
            sourceText: sourceText,
            displayLines: displayLines
        )
        let spacing = max(0, lineSpacing)
        let lineHeight = max(1, lineHeight)
        var layouts: [SubtitleProofreadingMarkedWordLayout] = []
        var fragmentIndex = 0
        for (lineIndex, mappedLine) in mappedLines.enumerated() {
            guard let sourceRange = mappedLine.sourceRange,
                  !mappedLine.text.isEmpty else {
                continue
            }
            let prepared = prepareLineLayout(
                text: mappedLine.text,
                font: font,
                textAlignment: textAlignment,
                width: size.width,
                lineHeight: lineHeight,
                lineOriginY: CGFloat(lineIndex) * (lineHeight + spacing)
            )
            for finding in findings
            where finding.sourceText == sourceText
                && finding.wordRange.location != NSNotFound {
                let visibleRange = NSIntersectionRange(
                    finding.wordRange,
                    sourceRange
                )
                guard visibleRange.length > 0 else { continue }
                let localRange = NSRange(
                    location: visibleRange.location - sourceRange.location,
                    length: visibleRange.length
                )
                let glyphRange = prepared.layout.glyphRange(
                    forCharacterRange: localRange,
                    actualCharacterRange: nil
                )
                guard glyphRange.length > 0 else { continue }
                let rect = prepared.layout.boundingRect(
                    forGlyphRange: glyphRange,
                    in: prepared.container
                ).offsetBy(dx: 0, dy: prepared.renderedOffsetY)
                guard rect.width > 0, rect.intersects(CGRect(origin: .zero, size: size)) else {
                    continue
                }
                layouts.append(
                    SubtitleProofreadingMarkedWordLayout(
                        finding: finding,
                        rect: rect,
                        fragmentIndex: fragmentIndex
                    )
                )
                fragmentIndex += 1
            }
        }
        return layouts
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

    private static func prepareLineLayout(
        text: String,
        font: UIFont,
        textAlignment: NSTextAlignment,
        width: CGFloat,
        lineHeight: CGFloat,
        lineOriginY: CGFloat
    ) -> PreparedLineLayout {
        let paragraph = NSMutableParagraphStyle()
        paragraph.alignment = textAlignment
        let storage = NSTextStorage(
            attributedString: NSAttributedString(
                string: text,
                attributes: [
                    .font: font,
                    .paragraphStyle: paragraph
                ]
            )
        )
        let layout = NSLayoutManager()
        let container = NSTextContainer(
            size: CGSize(width: width, height: lineHeight)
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
        return PreparedLineLayout(
            storage: storage,
            layout: layout,
            container: container,
            renderedOffsetY: renderedOffsetY,
            renderedUsedRect: usedRect.offsetBy(dx: 0, dy: renderedOffsetY)
        )
    }
}

extension SubtitleProofreadingCoordinator {
    /// Key paths of every `@Published` property, built at launch by
    /// `PublishedKeyPathPrewarm` (generated, REL1116ALL).
    static func publishedKeyPathsForPrewarm() -> [AnyKeyPath] {
        [
            \SubtitleProofreadingCoordinator.session,
            \SubtitleProofreadingCoordinator._session
        ]
    }
}
