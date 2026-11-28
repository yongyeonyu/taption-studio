import Foundation
import Testing
import UIKit
@testable import Taption
import TaptionSubtitlePolicy

private actor SubtitleProofreadingSentenceProbe {
    typealias Result = (
        availability: SubtitleProofreadingSentenceAvailability,
        candidates: [String]
    )

    private var continuations: [String: CheckedContinuation<Result, Never>] = [:]

    func value(for text: String) async -> Result {
        await withCheckedContinuation { continuation in
            continuations[text] = continuation
        }
    }

    func waitUntilRequested(_ text: String) async {
        while continuations[text] == nil {
            await Task.yield()
        }
    }

    func resume(_ text: String, with result: Result) {
        continuations.removeValue(forKey: text)?.resume(returning: result)
    }
}

@MainActor
struct SubtitleProofreadingCoordinatorTests {
    @Test func beginsImmediateWordSessionAndInvalidatesOnRevisionChange() throws {
        let coordinator = SubtitleProofreadingCoordinator()
        let text = "이렇게 하면 되요"
        let range = try #require(
            SubtitleProofreadingPolicy.wordRange(
                containingUTF16Offset: (text as NSString).range(of: "되요").location,
                in: text
            )
        )
        let protectedTextRect = CGRect(x: 8, y: 20, width: 240, height: 52)
        coordinator.begin(
            SubtitleProofreadingRequest(
                segmentID: UUID(),
                sourceText: text,
                sourceRevision: 7,
                wordRange: range,
                anchorScreenRect: CGRect(x: 20, y: 30, width: 40, height: 20),
                protectedTextScreenRect: protectedTextRect
            )
        )
        #expect(coordinator.session?.wordSuggestions.contains("돼요") == true)
        #expect(coordinator.session?.protectedTextScreenRect == protectedTextRect)
        #expect(coordinator.wordReplacement("돼요")?.1 == "이렇게 하면 돼요")

        coordinator.invalidate(sourceRevision: 8)
        #expect(coordinator.session == nil)
    }

    @Test func dismissalCancelsAndClearsTransientSession() throws {
        let coordinator = SubtitleProofreadingCoordinator()
        let text = "teh word"
        let range = try #require(
            SubtitleProofreadingPolicy.wordRange(
                containingUTF16Offset: 1,
                in: text
            )
        )
        coordinator.begin(
            SubtitleProofreadingRequest(
                segmentID: UUID(),
                sourceText: text,
                sourceRevision: 1,
                wordRange: range,
                anchorScreenRect: .zero
            )
        )
        coordinator.dismiss()
        #expect(coordinator.session == nil)
    }

    @Test func unknownLanguageKeepsSentenceSuggestionsHonestlyUnavailable() async {
        let missing = await SubtitleProofreadingRuntime.sentenceSuggestions(
            for: "Text without a recognized language",
            language: nil
        )
        let empty = await SubtitleProofreadingRuntime.sentenceSuggestions(
            for: "Text without a recognized language",
            language: "   "
        )
        let unsupported = await SubtitleProofreadingRuntime.sentenceSuggestions(
            for: "Text without a supported language",
            language: "zxx"
        )

        #expect(missing.availability == .languageUnavailable)
        #expect(missing.candidates.isEmpty)
        #expect(empty.availability == .languageUnavailable)
        #expect(empty.candidates.isEmpty)
        #expect(unsupported.availability == .languageUnavailable)
        #expect(unsupported.candidates.isEmpty)
    }

    @Test func targetRowChangeDismissesOnlyAMismatchedSession() throws {
        let coordinator = SubtitleProofreadingCoordinator()
        let segmentID = UUID()
        let text = "되요"
        let range = try #require(
            SubtitleProofreadingPolicy.wordRange(
                containingUTF16Offset: 0,
                in: text
            )
        )
        coordinator.begin(
            SubtitleProofreadingRequest(
                segmentID: segmentID,
                sourceText: text,
                sourceRevision: 1,
                wordRange: range,
                anchorScreenRect: .zero
            )
        )

        coordinator.invalidate(targetSegmentID: segmentID)
        #expect(coordinator.session?.segmentID == segmentID)

        coordinator.invalidate(targetSegmentID: UUID())
        #expect(coordinator.session == nil)
    }

    @Test func activeDraftChangeDismissesAStaleProofreadingSession() throws {
        let segmentID = UUID()
        let coordinator = SubtitleProofreadingCoordinator(
            sentenceSuggestionProvider: { _, _ in (.available, []) }
        )
        coordinator.begin(try request(text: "되요", segmentID: segmentID))

        coordinator.invalidate(segmentID: segmentID, sourceText: "되요")
        #expect(coordinator.session != nil)

        coordinator.invalidate(segmentID: segmentID, sourceText: "돼요")
        #expect(coordinator.session == nil)
    }

    @Test func staleSentenceResponseCannotReplaceANewerRequest() async throws {
        let probe = SubtitleProofreadingSentenceProbe()
        let coordinator = SubtitleProofreadingCoordinator { text, _ in
            await probe.value(for: text)
        }
        let firstText = "첫 번째 문장"
        let secondText = "두 번째 문장"
        let firstID = UUID()
        let secondID = UUID()

        coordinator.begin(try request(text: firstText, segmentID: firstID))
        await probe.waitUntilRequested(firstText)
        coordinator.begin(try request(text: secondText, segmentID: secondID))
        await probe.waitUntilRequested(secondText)

        await probe.resume(
            firstText,
            with: (.available, ["폐기되어야 하는 응답"])
        )
        await probe.resume(
            secondText,
            with: (.available, ["두 번째 교정 문장"])
        )
        for _ in 0..<200 where coordinator.session?.sentenceSuggestions.isEmpty == true {
            await Task.yield()
        }

        #expect(coordinator.session?.segmentID == secondID)
        #expect(coordinator.session?.sentenceSuggestions == ["두 번째 교정 문장"])
        #expect(coordinator.session?.sentenceSuggestions.contains("폐기되어야 하는 응답") == false)
    }

    @Test func actualGlyphMappingCoversKoreanEnglishMultilineRTLAndLargeText() throws {
        try assertMappedWord(
            "자막",
            in: "한글 자막 검사",
            font: .systemFont(ofSize: 17),
            alignment: .left,
            size: CGSize(width: 240, height: 60)
        )
        try assertMappedWord(
            "world",
            in: "hello world",
            font: .systemFont(ofSize: 17),
            alignment: .center,
            size: CGSize(width: 240, height: 60)
        )
        try assertMappedWord(
            "둘째",
            in: "first line\n둘째 줄",
            font: .systemFont(ofSize: 20),
            alignment: .left,
            size: CGSize(width: 140, height: 100)
        )
        try assertMappedWord(
            "بالعالم",
            in: "مرحبا بالعالم",
            font: .systemFont(ofSize: 20),
            alignment: .right,
            size: CGSize(width: 260, height: 70)
        )
        try assertMappedWord(
            "큰글자",
            in: "동적 타입 큰글자 검사",
            font: .systemFont(ofSize: 38),
            alignment: .left,
            size: CGSize(width: 260, height: 180)
        )
    }

    @Test func emojiAndPunctuationGlyphsDoNotRetargetNearbyWords() throws {
        let source = "hello 👋, world"
        let font = UIFont.systemFont(ofSize: 20)
        let size = CGSize(width: 260, height: 70)
        let displayLines = [source]
        for token in ["👋", ","] {
            let range = (source as NSString).range(of: token)
            let point = try #require(
                tapPoint(
                    for: range,
                    sourceText: source,
                    font: font,
                    alignment: .left,
                    size: size,
                    displayLines: displayLines
                )
            )
            let view = UIView(frame: CGRect(origin: .zero, size: size))
            #expect(
                SubtitleProofreadingTextHitLayout.request(
                    segmentID: UUID(),
                    sourceText: source,
                    sourceRevision: 1,
                    displayLines: displayLines,
                    font: font,
                    textAlignment: .left,
                    lineSpacing: 0,
                    location: point,
                    in: view
                ) == nil
            )
        }
    }

    @Test func normalAndActiveRoutesShareRequestAndKeepRowChromeActions() throws {
        let iosRoot = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let rowComponents = try String(
            contentsOf: iosRoot.appendingPathComponent(
                "Taption/UI/Release/SubtitleEditorRowComponents.swift"
            ),
            encoding: .utf8
        )
        let multiline = try String(
            contentsOf: iosRoot.appendingPathComponent(
                "Taption/UI/Release/SubtitleMultilineTextInputView.swift"
            ),
            encoding: .utf8
        )
        let row = try String(
            contentsOf: iosRoot.appendingPathComponent(
                "Taption/UI/Release/SubtitleEditorRowView.swift"
            ),
            encoding: .utf8
        )
        let panel = try String(
            contentsOf: iosRoot.appendingPathComponent(
                "Taption/UI/Release/SubtitleEditorPanelView.swift"
            ),
            encoding: .utf8
        )

        #expect(rowComponents.contains("SubtitleProofreadingTextHitLayout.request("))
        #expect(rowComponents.components(separatedBy: "SubtitleProofreadingRequest(").count >= 2)
        #expect(multiline.contains("onDoubleTapSelection?("))
        #expect(multiline.contains("validating: textView.selectedRange"))
        #expect(multiline.contains("textView.convert(textView.bounds, to: nil)"))
        #expect(rowComponents.contains("protectedTextScreenRect: globalFrame"))
        #expect(panel.contains("protectedTextScreenRect: session.protectedTextScreenRect"))
        #expect(row.contains("applyTapIntent("))
        #expect(row.contains("onRequestProofreading"))
        #expect(row.contains("SubtitleProofreadingPendingCommitCancellation.name"))
        let cancellation = try #require(
            panel.range(of: "SubtitleProofreadingPendingCommitCancellation.post")
        )
        let mutation = try #require(
            panel.range(of: "onEditText(replacement.0, replacement.1)")
        )
        #expect(cancellation.lowerBound < mutation.lowerBound)
        #expect(row.contains(".onTapGesture(count: 2)"))
        #expect(!row.contains(".simultaneousGesture(\n            TapGesture(count: 2)"))
    }

    @Test func displayLineMappingPreservesWrappedDuplicateAndExplicitBreakRanges() throws {
        let source = "alpha beta alpha\n둘째 단어"
        let displayLines = ["alpha beta", "alpha ⏎", "둘째 단어"]
        let mapped = SubtitleProofreadingTextHitLayout.mappedDisplayLines(
            sourceText: source,
            displayLines: displayLines
        )

        #expect(mapped.map(\.text) == ["alpha beta", "alpha", "둘째 단어"])
        #expect(mapped[0].sourceRange == NSRange(location: 0, length: 10))
        #expect(mapped[1].sourceRange == NSRange(location: 11, length: 5))
        #expect(mapped[2].sourceRange == NSRange(location: 17, length: 5))

        let font = UIFont.systemFont(ofSize: 20)
        let size = CGSize(width: 220, height: 90)
        let expectedRange = try #require(mapped[1].sourceRange)
        let point = try #require(
            tapPoint(
                for: expectedRange,
                sourceText: source,
                font: font,
                alignment: .left,
                size: size,
                displayLines: displayLines,
                lineSpacing: 4
            )
        )
        let view = UIView(frame: CGRect(origin: .zero, size: size))
        let request = try #require(
            SubtitleProofreadingTextHitLayout.request(
                segmentID: UUID(),
                sourceText: source,
                sourceRevision: 1,
                displayLines: displayLines,
                font: font,
                textAlignment: .left,
                lineSpacing: 4,
                location: point,
                in: view
            )
        )
        #expect(request.wordRange == expectedRange)
    }

    @Test func popupUsesBoundedSemanticChromeAndStableReadingOrder() throws {
        let iosRoot = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let popup = try String(
            contentsOf: iosRoot.appendingPathComponent(
                "Taption/UI/Release/Features/SubtitleProofreading/SubtitleProofreadingPopupView.swift"
            ),
            encoding: .utf8
        )
        let word = try #require(popup.range(of: "subtitleProofreadingWordSuggestionsTitle"))
        let sentence = try #require(
            popup.range(of: "subtitleProofreadingSentenceSuggestionsTitle")
        )

        #expect(popup.contains("SettingsPopupCard"))
        #expect(
            popup.contains(
                ".fill(editorInterfaceSettings.palette.floatingPopupSurface)"
            )
        )
        #expect(popup.contains("ScrollView(.vertical)"))
        #expect(popup.contains("maximumHeight"))
        #expect(popup.contains(".taptionPopupTextStyle("))
        #expect(popup.contains("TaptionPopupTextRole.body.font"))
        #expect(popup.contains("editorInterfaceSettings.palette.secondaryText"))
        #expect(popup.contains("popup.subtitle_proofreading"))
        #expect(popup.contains("button.subtitle_proofreading.close"))
        #expect(
            popup.contains(
                "section.subtitle_proofreading.\\(prefix)_suggestions"
            )
        )
        #expect(
            popup.contains(
                "section.subtitle_proofreading.sentence_suggestions"
            )
        )
        #expect(popup.contains("subtitleProofreadingLanguageUnavailableMessage"))
        #expect(popup.contains("subtitleProofreadingRequestFailedMessage"))
        #expect(word.lowerBound < sentence.lowerBound)
        #expect(!popup.contains(".fixedSize()"))
    }

    @Test func compactPopupMovesAboveTheEditorAndRegularPopupStaysInsideIt() {
        let compactPanel = CGRect(x: 0, y: 460, width: 375, height: 84)
        let compactAnchor = CGRect(x: 210, y: 470, width: 42, height: 24)
        let compact = SubtitleProofreadingPopupPlacement.resolve(
            panelFrame: compactPanel,
            anchorScreenRect: compactAnchor,
            placesAboveOnCompactWidth: true
        )

        #expect(compact.width == 320)
        #expect(compact.maximumHeight == 320)
        #expect(compactPanel.minY + compact.y + compact.maximumHeight
            <= compactAnchor.minY - TaptionDesignMetrics.compactSpacing)
        #expect(compactPanel.minY + compact.y >= 8)

        let regularPanel = CGRect(x: 0, y: 100, width: 600, height: 400)
        let regularAnchor = CGRect(x: 180, y: 140, width: 60, height: 24)
        let regular = SubtitleProofreadingPopupPlacement.resolve(
            panelFrame: regularPanel,
            anchorScreenRect: regularAnchor,
            placesAboveOnCompactWidth: false
        )

        #expect(regular.y >= 8)
        #expect(regular.y + regular.maximumHeight
            <= regularPanel.height - 8)
        #expect(regularPanel.minY + regular.y >= regularAnchor.maxY)
    }

    @Test func regularPopupDoesNotCoverTheCompleteSubtitleTextRect() {
        let panel = CGRect(x: 40, y: 100, width: 600, height: 400)
        let protectedText = CGRect(x: 100, y: 370, width: 480, height: 80)
        let anchor = CGRect(x: 240, y: 410, width: 60, height: 24)
        let placement = SubtitleProofreadingPopupPlacement.resolve(
            panelFrame: panel,
            anchorScreenRect: anchor,
            protectedTextScreenRect: protectedText,
            placesAboveOnCompactWidth: false
        )
        let popup = CGRect(
            x: panel.minX + placement.x,
            y: panel.minY + placement.y,
            width: placement.width,
            height: placement.maximumHeight
        )

        #expect(!popup.intersects(protectedText))
        #expect(
            popup.maxY
                <= protectedText.minY - TaptionDesignMetrics.compactSpacing
        )

        let topText = CGRect(x: 100, y: 125, width: 480, height: 80)
        let topAnchor = CGRect(x: 240, y: 145, width: 60, height: 24)
        let below = SubtitleProofreadingPopupPlacement.resolve(
            panelFrame: panel,
            anchorScreenRect: topAnchor,
            protectedTextScreenRect: topText,
            placesAboveOnCompactWidth: false
        )
        let belowPopup = CGRect(
            x: panel.minX + below.x,
            y: panel.minY + below.y,
            width: below.width,
            height: below.maximumHeight
        )

        #expect(!belowPopup.intersects(topText))
        #expect(
            belowPopup.minY
                >= topText.maxY + TaptionDesignMetrics.compactSpacing
        )
    }

    private func request(
        text: String,
        segmentID: UUID
    ) throws -> SubtitleProofreadingRequest {
        let range = try #require(
            SubtitleProofreadingPolicy.wordRange(
                containingUTF16Offset: 0,
                in: text
            )
        )
        return SubtitleProofreadingRequest(
            segmentID: segmentID,
            sourceText: text,
            sourceRevision: 1,
            wordRange: range,
            anchorScreenRect: .zero
        )
    }

    private func assertMappedWord(
        _ expectedWord: String,
        in source: String,
        font: UIFont,
        alignment: NSTextAlignment,
        size: CGSize
    ) throws {
        let expectedRange = (source as NSString).range(of: expectedWord)
        let displayLines = SubtitleEditorLineWrappingPolicy.displayLines(
            for: source,
            width: size.width,
            fontSize: font.pointSize,
            maxLines: 4
        )
        let point = try #require(
            tapPoint(
                for: expectedRange,
                sourceText: source,
                font: font,
                alignment: alignment,
                size: size,
                displayLines: displayLines
            )
        )
        let view = UIView(frame: CGRect(origin: .zero, size: size))
        let request = try #require(
            SubtitleProofreadingTextHitLayout.request(
                segmentID: UUID(),
                sourceText: source,
                sourceRevision: 1,
                displayLines: displayLines,
                font: font,
                textAlignment: alignment,
                lineSpacing: 0,
                location: point,
                in: view
            )
        )
        #expect(request.wordRange == expectedRange)
    }

    private func tapPoint(
        for characterRange: NSRange,
        sourceText: String,
        font: UIFont,
        alignment: NSTextAlignment,
        size: CGSize,
        displayLines: [String],
        lineSpacing: CGFloat = 0
    ) -> CGPoint? {
        let mappedLines = SubtitleProofreadingTextHitLayout.mappedDisplayLines(
            sourceText: sourceText,
            displayLines: displayLines
        )
        guard let lineIndex = mappedLines.firstIndex(where: { line in
            guard let sourceRange = line.sourceRange else { return false }
            return NSIntersectionRange(characterRange, sourceRange).length > 0
        }),
        let sourceRange = mappedLines[lineIndex].sourceRange else {
            return nil
        }
        let localCharacterRange = NSRange(
            location: characterRange.location - sourceRange.location,
            length: min(characterRange.length, sourceRange.length)
        )
        let paragraph = NSMutableParagraphStyle()
        paragraph.alignment = alignment
        let storage = NSTextStorage(
            attributedString: NSAttributedString(
                string: mappedLines[lineIndex].text,
                attributes: [.font: font, .paragraphStyle: paragraph]
            )
        )
        let layout = NSLayoutManager()
        let totalSpacing = max(0, lineSpacing)
            * CGFloat(max(0, mappedLines.count - 1))
        let lineHeight = max(
            1,
            (size.height - totalSpacing) / CGFloat(mappedLines.count)
        )
        let container = NSTextContainer(
            size: CGSize(width: size.width, height: lineHeight)
        )
        container.lineFragmentPadding = 0
        container.maximumNumberOfLines = 1
        container.lineBreakMode = .byTruncatingTail
        layout.addTextContainer(container)
        storage.addLayoutManager(layout)
        layout.ensureLayout(for: container)
        let glyphRange = layout.glyphRange(
            forCharacterRange: localCharacterRange,
            actualCharacterRange: nil
        )
        guard glyphRange.length > 0 else { return nil }
        let rect = layout.boundingRect(forGlyphRange: glyphRange, in: container)
        let usedRect = layout.usedRect(for: container)
        let renderedOffsetY = CGFloat(lineIndex) * (lineHeight + lineSpacing)
            + max(0, (lineHeight - usedRect.height) / 2)
            - usedRect.minY
        return CGPoint(x: rect.midX, y: rect.midY + renderedOffsetY)
    }
}
