import Foundation
import Testing

@testable import Taption

/// Owner (07-29) popup batch:
/// 1. the marker preview popup closes when a timeline drag scrubs the playhead
///    past the subtitle it is pinned to,
/// 2. the subtitle warning popup opens directly above the highlighted caption,
///    right-aligned, and explains WHY each warning was raised.
struct SubtitlePopupOwner0729Tests {

    // MARK: - Owner instruction 1: marker preview dismissal during a drag

    private static let anchorID = UUID()
    private static let otherID = UUID()

    @Test
    func markerPreviewDismissesWhenScrubLeavesAnchoredSubtitle() {
        #expect(
            SubtitleEditorMarkerPreviewPopupPolicy.dismissesDuringScrub(
                anchoredSubtitleID: Self.anchorID,
                scrubActiveSubtitleID: Self.otherID
            )
        )
        // Scrubbing into a gap (no active subtitle) is also "past" it.
        #expect(
            SubtitleEditorMarkerPreviewPopupPolicy.dismissesDuringScrub(
                anchoredSubtitleID: Self.anchorID,
                scrubActiveSubtitleID: nil
            )
        )
    }

    @Test
    func markerPreviewSurvivesDragThatNeverLeavesAnchoredSubtitle() {
        #expect(
            !SubtitleEditorMarkerPreviewPopupPolicy.dismissesDuringScrub(
                anchoredSubtitleID: Self.anchorID,
                scrubActiveSubtitleID: Self.anchorID
            )
        )
        // No anchor at all: nothing to dismiss, and never a spurious write.
        #expect(
            !SubtitleEditorMarkerPreviewPopupPolicy.dismissesDuringScrub(
                anchoredSubtitleID: nil,
                scrubActiveSubtitleID: Self.otherID
            )
        )
    }

    @Test
    func markerPreviewRearmsOnlyWhenReleaseLandsBackInsideTheAnchor() {
        #expect(
            SubtitleEditorMarkerPreviewPopupPolicy.rearmsOnScrubEnd(
                anchoredSubtitleID: Self.anchorID,
                finalScrubSubtitleID: Self.anchorID
            )
        )
        #expect(
            !SubtitleEditorMarkerPreviewPopupPolicy.rearmsOnScrubEnd(
                anchoredSubtitleID: Self.anchorID,
                finalScrubSubtitleID: Self.otherID
            )
        )
        #expect(
            !SubtitleEditorMarkerPreviewPopupPolicy.rearmsOnScrubEnd(
                anchoredSubtitleID: nil,
                finalScrubSubtitleID: nil
            )
        )
    }

    @Test
    func dismissedMarkerPreviewIsHiddenEvenWhileTheRowStaysHighlighted() {
        // The shipping list stays frozen during a normal-mode drag, so the
        // popup would otherwise still see a highlighted subtitle and markers.
        #expect(
            SubtitleEditorMarkerPreviewPopupPolicy.showsPopup(
                usesEditModeRowPresentation: false,
                hasHighlightedSubtitle: true,
                markerCount: 2,
                isDismissedByScrub: false
            )
        )
        #expect(
            !SubtitleEditorMarkerPreviewPopupPolicy.showsPopup(
                usesEditModeRowPresentation: false,
                hasHighlightedSubtitle: true,
                markerCount: 2,
                isDismissedByScrub: true
            )
        )
    }

    @Test
    func panelFeedsEveryNormalModeScrubFrameThroughTheDismissalGate() throws {
        let panelSource = try Self.source("Taption/UI/Release/SubtitleEditorPanelView.swift")
        // The dismissal must be evaluated inside the normal-mode scrub branch,
        // which returns before `playbackBusOverride` is refreshed.
        #expect(panelSource.contains("updateMarkerPreviewScrubDismissal(for: transaction)"))
        #expect(panelSource.contains("isDismissedByScrub: markerPreviewIsDismissedByScrub"))
        #expect(panelSource.contains("@State private var markerPreviewScrubDismissedAnchorID: UUID?"))
        // Cheap mode guard first. The popup may now be warning-only, so marker
        // emptiness cannot skip the shared scrub-dismissal gate.
        #expect(
            panelSource.contains(
                "guard !usesEditModeRowPresentation else { return }"
            )
        )
    }

    // MARK: - Owner instruction 2: warning popup placement and alignment

    @Test
    func warningPopupOpensAboveTheHighlightedCaptionRightAligned() {
        #expect(SubtitleEditorRowWarningPopoverPlacement.anchor == .highlightedRow)
        #expect(SubtitleEditorRowWarningPopoverPlacement.arrowEdge == .top)
        #expect(SubtitleEditorRowWarningPopoverPlacement.alignment == .trailing)
        #expect(SubtitleEditorRowWarningPopoverPlacement.maximumReasonListHeight > 0)
    }

    @Test
    func compactMarkerPreviewStaysInsideThePanelAndRegularKeepsTheOuterAnchor() {
        #expect(
            SubtitleEditorMarkerPreviewPopupPolicy.horizontalContainerWidth(
                panelWidth: 375,
                staysInsidePanel: true
            ) == 373
        )
        #expect(
            SubtitleEditorMarkerPreviewPopupPolicy.horizontalOffset(
                panelWidth: 375,
                staysInsidePanel: true
            ) == 1
        )
        #expect(
            SubtitleEditorMarkerPreviewPopupPolicy.horizontalContainerWidth(
                panelWidth: 375,
                staysInsidePanel: false
            ) == nil
        )
        #expect(
            SubtitleEditorMarkerPreviewPopupPolicy.horizontalOffset(
                panelWidth: 375,
                staysInsidePanel: false
            ) == 376
        )
    }

    @Test
    func longMarkerWarningPreviewKeepsItsTopAnchorAndScrollsInsideTheSafeViewport() throws {
        let preview = try Self.source("Taption/UI/Release/SubtitleEditorMarkerPreviewPopupView.swift")
        let panel = try Self.source("Taption/UI/Release/SubtitleEditorPanelView.swift")
        let palette = try Self.source("Taption/UX/Common/EditorChromePalette.swift")
        let policy = try Self.source(
            "Taption/Core/Engine/Policy/SubtitleEditorRowPresentationPolicy.swift"
        )
        let warningPopover = try Self.source(
            "Taption/UI/Release/SubtitleEditorRowComponents.swift"
        )
        let warningPopoverBody = try #require(
            warningPopover.components(
                separatedBy: "struct SubtitleEditorRowWarningPopover: View"
            ).last?.components(
                separatedBy: "private struct SubtitleEditorCircularDeleteButton"
            ).first
        )

        #expect(preview.contains("SubtitleEditorMarkerPreviewContentHeightKey"))
        #expect(preview.contains("resolvedContentViewportHeight"))
        #expect(preview.contains("requiresInternalScroll"))
        #expect(preview.contains("ScrollView(.vertical, showsIndicators: requiresInternalScroll)"))
        #expect(preview.contains(".lineLimit(nil)"))
        #expect(preview.contains("maximumPopupWidth"))
        #expect(!preview.contains(".frame(width: SubtitleEditorMarkerPreviewPopupPolicy"))
        #expect(preview.contains(".frame(height: contentViewportHeight"))
        // The content viewport already applies the safe cap. A second flexible
        // max-height frame lets ScrollView occupy the full remaining panel.
        #expect(!preview.contains(".frame(maxHeight: maximumContentHeight"))
        #expect(preview.contains("warningPreviewDimmedBackground"))
        #expect(panel.contains("maximumContentHeight: max("))
        #expect(panel.contains("scrollViewportHeight"))
        // Text can size itself, but its leading edge remains one point beyond
        // the measured panel edge instead of moving with every message.
        #expect(panel.contains("GeometryReader { panelProxy in"))
        #expect(policy.contains("panelTrailingAnchorX(panelWidth: panelWidth)"))
        #expect(panel.contains("panelWidth: panelProxy.size.width"))
        #expect(panel.contains("horizontalSizeClass == .compact"))
        #expect(panel.contains("horizontalContainerWidth("))
        #expect(panel.contains("horizontalOffset("))
        #expect(!panel.contains(".alignmentGuide(.trailing)"))
        #expect(panel.contains("y: max(0, topOffset)"))
        #expect(palette.contains("var warningPreviewDimmedBackground"))
        #expect(palette.contains("popupBackground.opacity(0.70)"))
        #expect(!policy.contains("fieldLabel("))
        #expect(!policy.contains("fieldLabelColumnWidth"))
        #expect(policy.contains("verticalContentInset"))
        #expect(policy.contains("minimumContentViewportHeight"))
        #expect(preview.contains("@ScaledMetric(relativeTo: .caption2)"))
        #expect(warningPopoverBody.contains("@ScaledMetric(relativeTo: .caption)"))
        #expect(
            warningPopoverBody.contains(
                "maxWidth: SubtitleEditorRowWarningPresentation.maximumPopoverWidth"
            )
        )
        #expect(
            !warningPopoverBody.contains(
                "width: SubtitleEditorRowWarningPresentation.maximumPopoverWidth"
            )
        )
    }

    @Test
    func warningPopupIsAttachedToTheRowNotToTheTriangle() throws {
        let rowSource = try Self.source("Taption/UI/Release/SubtitleEditorRowView.swift")
        let componentsSource = try Self.source(
            "Taption/UI/Release/SubtitleEditorRowComponents.swift"
        )
        #expect(rowSource.contains("isPresented: $isWarningPopoverPresented"))
        #expect(rowSource.contains("attachmentAnchor: warningPopoverAttachmentAnchor"))
        #expect(rowSource.contains("arrowEdge: warningPopoverArrowEdge"))
        // The triangle button no longer owns the popup.
        #expect(!componentsSource.contains("isPresented: $isWarningPopoverPresented"))
        // Right alignment is driven by the placement policy, not a literal.
        #expect(
            componentsSource.contains(
                "SubtitleEditorRowWarningPopoverPlacement.alignment == .trailing"
            )
        )
        #expect(componentsSource.contains("popover.subtitle_warning"))
    }

    // MARK: - Owner instruction 2: every warning explains itself

    @Test
    func everyLintKindProducesALocalizableReasonWithItsMeasuredValues() {
        // Threshold-carrying kinds must name BOTH the measurement and the limit.
        let tooLong = SubtitleWarningDetailFactory.detail(
            for: SubtitleLintFinding(kind: .tooLong, observed: 52, limit: 39)
        )
        #expect(tooLong.titleSource == AppUIStrings.subtitleWarningTooLongTitle)
        #expect(tooLong.detailSource == AppUIStrings.subtitleWarningDetailTooLongTemplate)
        #expect(tooLong.englishText.contains("52"))
        #expect(tooLong.englishText.contains("39"))
        #expect(tooLong.englishText.contains("13"))  // excess

        let tooFast = SubtitleWarningDetailFactory.detail(
            for: SubtitleLintFinding(kind: .tooFast, observed: 17.25, limit: 10)
        )
        #expect(tooFast.titleSource == AppUIStrings.subtitleWarningTooFastTitle)
        #expect(tooFast.detailSource == AppUIStrings.subtitleWarningDetailTooFastTemplate)
        #expect(tooFast.englishText.contains("17.25"))
        #expect(tooFast.englishText.contains("10"))

        let tooShort = SubtitleWarningDetailFactory.detail(
            for: SubtitleLintFinding(kind: .tooShortDuration, observed: 0.12, limit: 0.3)
        )
        #expect(tooShort.titleSource == AppUIStrings.subtitleWarningTooShortDurationTitle)
        #expect(
            tooShort.detailSource == AppUIStrings.subtitleWarningDetailTooShortDurationTemplate
        )
        #expect(tooShort.englishText.contains("0.12"))
        #expect(tooShort.englishText.contains("0.3"))
        #expect(tooShort.englishText.contains("0.18"))

        let tooManyLines = SubtitleWarningDetailFactory.detail(
            for: SubtitleLintFinding(kind: .tooManyLines, observed: 4, limit: 2)
        )
        #expect(tooManyLines.titleSource == AppUIStrings.subtitleWarningTooManyLinesTitle)
        #expect(
            tooManyLines.detailSource == AppUIStrings.subtitleWarningDetailTooManyLinesTemplate
        )
        #expect(tooManyLines.englishText.contains("4"))
        #expect(tooManyLines.englishText.contains("2"))

        let wraps = SubtitleWarningDetailFactory.detail(
            for: SubtitleLintFinding(kind: .wrapsOnCanvas, observed: 3, limit: 1)
        )
        #expect(wraps.titleSource == AppUIStrings.subtitleWarningWrapsOnCanvasTitle)
        #expect(wraps.detailSource == AppUIStrings.subtitleWarningDetailWrapsOnCanvasTemplate)
        #expect(wraps.englishText.contains("3"))

        let lowConfidence = SubtitleWarningDetailFactory.detail(
            for: SubtitleLintFinding(kind: .lowConfidence, observed: 0, limit: 0.64)
        )
        #expect(lowConfidence.titleSource == AppUIStrings.subtitleWarningLowConfidenceTitle)
        #expect(
            lowConfidence.detailSource == AppUIStrings.subtitleWarningDetailLowConfidenceTemplate
        )
        #expect(lowConfidence.englishText.contains("0.64"))
    }

    @Test
    func detailCarryingKindsQuoteTheOffendingWordsWhenTheEngineSuppliedThem() {
        let withWords = SubtitleWarningDetailFactory.detail(
            for: SubtitleLintFinding(
                kind: .possibleMisspelling,
                observed: 2,
                limit: 0,
                detail: "recieve, teh"
            )
        )
        #expect(
            withWords.detailSource
                == AppUIStrings.subtitleWarningDetailPossibleMisspellingWordsTemplate
        )
        #expect(withWords.englishText.contains("recieve, teh"))
        #expect(withWords.englishText.contains("2"))

        let withoutWords = SubtitleWarningDetailFactory.detail(
            for: SubtitleLintFinding(kind: .possibleMisspelling, observed: 1, limit: 0)
        )
        #expect(
            withoutWords.detailSource
                == AppUIStrings.subtitleWarningDetailPossibleMisspellingTemplate
        )

        let withReason = SubtitleWarningDetailFactory.detail(
            for: SubtitleLintFinding(
                kind: .possibleRecognitionError,
                observed: 1,
                limit: 0,
                detail: "the sentence has no verb"
            )
        )
        #expect(
            withReason.detailSource
                == AppUIStrings.subtitleWarningDetailPossibleRecognitionErrorReasonTemplate
        )
        #expect(withReason.englishText.contains("the sentence has no verb"))

        let withoutReason = SubtitleWarningDetailFactory.detail(
            for: SubtitleLintFinding(kind: .possibleRecognitionError, observed: 1, limit: 0)
        )
        #expect(
            withoutReason.detailSource
                == AppUIStrings.subtitleWarningDetailPossibleRecognitionErrorTemplate
        )
    }

    @Test
    func ruleOnlyKindsStillStateTheConditionThatTriggeredThem() {
        // These kinds have no numeric threshold, so the copy has to spell the
        // rule out instead. Each must name the concrete condition.
        let repeated = SubtitleWarningDetailFactory.detail(
            for: SubtitleLintFinding(kind: .repeatedPhrase, observed: 1, limit: 0)
        )
        #expect(repeated.titleSource == AppUIStrings.subtitleWarningRepeatedPhraseTitle)
        #expect(repeated.detailSource == AppUIStrings.subtitleWarningDetailRepeatedPhraseTemplate)
        #expect(repeated.englishText.contains("3 or more"))
        #expect(repeated.englishText.contains("8 or more"))

        let duplicate = SubtitleWarningDetailFactory.detail(
            for: SubtitleLintFinding(kind: .adjacentDuplicate, observed: 1, limit: 0)
        )
        #expect(duplicate.titleSource == AppUIStrings.subtitleWarningAdjacentDuplicateTitle)
        #expect(
            duplicate.detailSource == AppUIStrings.subtitleWarningDetailAdjacentDuplicateTemplate
        )
        #expect(duplicate.englishText.lowercased().contains("punctuation"))

        let bracket = SubtitleWarningDetailFactory.detail(
            for: SubtitleLintFinding(kind: .bracketUsage, observed: 1, limit: 0)
        )
        #expect(bracket.titleSource == AppUIStrings.subtitleWarningBracketUsageTitle)
        #expect(bracket.detailSource == AppUIStrings.subtitleWarningDetailBracketUsageTemplate)
        #expect(bracket.englishText.lowercased().contains("curly"))

        let dash = SubtitleWarningDetailFactory.detail(
            for: SubtitleLintFinding(kind: .speakerDashFormat, observed: 1, limit: 0)
        )
        #expect(dash.titleSource == AppUIStrings.subtitleWarningSpeakerDashFormatTitle)
        #expect(dash.detailSource == AppUIStrings.subtitleWarningDetailSpeakerDashFormatTemplate)
        #expect(dash.englishText.lowercased().contains("two or more"))
    }

    @Test
    func reasonTemplatesStayCatalogResolvableInsteadOfPreFormattedSentences() {
        // The whole point of the template + replacements shape: the string the
        // popup looks up must still be the catalog source, with the numbers
        // supplied separately. A pre-interpolated sentence would never match.
        let finding = SubtitleLintFinding(kind: .tooFast, observed: 17.25, limit: 10)
        let detail = SubtitleWarningDetailFactory.detail(for: finding)
        #expect(!detail.titleSource.contains("{observed}"))
        #expect(detail.detailSource.contains("{observed}"))
        #expect(detail.detailSource.contains("{limit}"))
        #expect(!detail.detailSource.contains("17.25"))
        #expect(detail.detailReplacements["{observed}"] == "17.25")
        #expect(detail.detailReplacements["{limit}"] == "10")
    }

    @MainActor
    @Test
    func koreanPopupCopyResolvesFromTheCatalogAndKeepsTheMeasuredValues() {
        let detail = SubtitleWarningDetailFactory.detail(
            for: SubtitleLintFinding(kind: .tooFast, observed: 11.48, limit: 10)
        )
        let localization = AppUILocalization(language: .korean)
        let koreanTitle = detail.localizedTitle(using: localization)
        let koreanDetail = detail.localizedDetail(using: localization)
        #expect(koreanTitle == "읽는 속도가 너무 빠릅니다")
        #expect(
            koreanDetail
                == "초당 11.48자로, 허용 한도는 초당 10자입니다. "
                + "자막을 더 오래 띄우거나 글자를 줄여 다 읽을 수 있게 하세요."
        )
        #expect(!koreanTitle.contains("—"))
        #expect(!koreanDetail.contains("—"))
        #expect(!koreanDetail.contains("{observed}"))
        #expect(!koreanDetail.contains("{limit}"))
    }

    @MainActor
    @Test
    func localizedDiagnosticsUseTheSelectedUILanguagesDecimalSeparator() {
        let detail = SubtitleWarningDetailFactory.detail(
            for: SubtitleLintFinding(kind: .tooFast, observed: 11.48, limit: 10)
        )
        let german = detail.localizedDetail(
            using: AppUILocalization(language: .german)
        )
        #expect(german.contains("11,48"))
        #expect(german.contains("10"))
    }

    @Test
    func numberFormattingDropsNoiseZerosButKeepsRealPrecision() {
        #expect(SubtitleWarningDetailFactory.decimal(0.3) == "0.3")
        #expect(SubtitleWarningDetailFactory.decimal(10) == "10")
        #expect(SubtitleWarningDetailFactory.decimal(17.25) == "17.25")
        #expect(SubtitleWarningDetailFactory.integer(39) == "39")
    }

    @Test
    func unsavedEditAndOverlapReasonsAlsoExplainThemselves() {
        // These four never come from the lint engine, so they are asserted
        // against the catalog templates the panel inserts directly.
        #expect(
            AppUIStrings.subtitleWarningDetailTimingOverlapTemplate
                .lowercased().contains("overlap")
        )
        #expect(
            AppUIStrings.subtitleWarningDetailTimingOverlapTemplate.count
                > AppUIStrings.subtitleWarningTimingOverlap.count
        )
        #expect(
            AppUIStrings.subtitleWarningDetailTextChangedTemplate.count
                > AppUIStrings.subtitleWarningTextChanged.count
        )
        #expect(
            AppUIStrings.subtitleWarningDetailTimingChangedTemplate.count
                > AppUIStrings.subtitleWarningTimingChanged.count
        )
        #expect(
            AppUIStrings.subtitleWarningDetailTextAndTimingChangedTemplate.count
                > AppUIStrings.subtitleWarningTextAndTimingChanged.count
        )
    }

    // MARK: - Helpers

    private static func source(_ relativePath: String) throws -> String {
        let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()  // UX/
            .deletingLastPathComponent()  // TaptionTests/
            .deletingLastPathComponent()  // ios/
        return try String(
            contentsOf: root.appendingPathComponent(relativePath),
            encoding: .utf8
        )
    }
}
