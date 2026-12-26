import CoreGraphics
import Foundation
import TaptionSubtitlePolicy

/// One structured reason a subtitle row shows its warning triangle.
///
/// Title and detail remain separate catalog sources so every presentation can
/// preserve the same semantic hierarchy without parsing localized text.
nonisolated struct SubtitleWarningDetail: Equatable, Sendable {
    let isAdjacentDuplicate: Bool
    let titleSource: String
    let titleReplacements: [String: String]
    let detailSource: String
    let detailReplacements: [String: String]

    init(
        isAdjacentDuplicate: Bool = false,
        titleSource: String,
        titleReplacements: [String: String] = [:],
        detailSource: String,
        detailReplacements: [String: String] = [:]
    ) {
        self.isAdjacentDuplicate = isAdjacentDuplicate
        self.titleSource = titleSource
        self.titleReplacements = titleReplacements
        self.detailSource = detailSource
        self.detailReplacements = detailReplacements
    }

    var englishTitle: String {
        applying(titleReplacements, to: titleSource)
    }

    var englishDetail: String {
        applying(detailReplacements, to: detailSource)
    }

    /// Status and automation logs preserve the same title-before-detail order
    /// as the visible diagnostic without localizing the log payload.
    var englishText: String {
        "\(englishTitle)\n\(englishDetail)"
    }

    @MainActor
    func localizedTitle(using localization: AppUILocalization) -> String {
        localization.text(
            titleSource,
            replacements: localized(titleReplacements, for: localization.language)
        )
    }

    @MainActor
    func localizedDetail(using localization: AppUILocalization) -> String {
        localization.text(
            detailSource,
            replacements: localized(detailReplacements, for: localization.language)
        )
    }

    private func applying(_ replacements: [String: String], to source: String) -> String {
        replacements.reduce(source) { partial, entry in
            partial.replacingOccurrences(of: entry.key, with: entry.value)
        }
    }

    private func localized(
        _ replacements: [String: String],
        for language: HelpLanguage
    ) -> [String: String] {
        replacements.mapValues { value in
            guard let numericValue = Double(value) else { return value }
            let formatter = NumberFormatter()
            formatter.locale = Locale(identifier: language.rawValue)
            formatter.numberStyle = .decimal
            formatter.usesGroupingSeparator = false
            formatter.minimumFractionDigits = 0
            formatter.maximumFractionDigits = value.contains(".") ? 2 : 0
            return formatter.string(from: NSNumber(value: numericValue)) ?? value
        }
    }
}

/// Turns a lint finding into the owner-requested "why is this flagged" text.
///
/// Every branch names the measured value AND the limit it broke, because the
/// owner's complaint about the old copy was that "too fast" did not say how
/// fast or how fast is allowed. The limits are not constants here: they travel
/// on the finding, so a user whose learned packaging policy differs from the
/// built-in `WhisperSubtitlePackagingProfile` sees their own numbers.
nonisolated enum SubtitleWarningDetailFactory {
    static func detail(for finding: SubtitleLintFinding) -> SubtitleWarningDetail {
        switch finding.kind {
        case .tooLong:
            return SubtitleWarningDetail(
                titleSource: AppUIStrings.subtitleWarningTooLongTitle,
                detailSource: AppUIStrings.subtitleWarningDetailTooLongTemplate,
                detailReplacements: [
                    "{observed}": integer(finding.observed),
                    "{limit}": integer(finding.limit),
                    "{excess}": integer(max(0, finding.observed - finding.limit))
                ]
            )
        case .tooFast:
            return SubtitleWarningDetail(
                titleSource: AppUIStrings.subtitleWarningTooFastTitle,
                detailSource: AppUIStrings.subtitleWarningDetailTooFastTemplate,
                detailReplacements: [
                    "{observed}": decimal(finding.observed),
                    "{limit}": decimal(finding.limit)
                ]
            )
        case .tooShortDuration:
            return SubtitleWarningDetail(
                titleSource: AppUIStrings.subtitleWarningTooShortDurationTitle,
                detailSource: AppUIStrings.subtitleWarningDetailTooShortDurationTemplate,
                detailReplacements: [
                    "{observed}": decimal(finding.observed),
                    "{limit}": decimal(finding.limit),
                    "{excess}": decimal(max(0, finding.limit - finding.observed))
                ]
            )
        case .tooManyLines:
            return SubtitleWarningDetail(
                titleSource: AppUIStrings.subtitleWarningTooManyLinesTitle,
                detailSource: AppUIStrings.subtitleWarningDetailTooManyLinesTemplate,
                detailReplacements: [
                    "{observed}": integer(finding.observed),
                    "{limit}": integer(finding.limit),
                    "{excess}": integer(max(0, finding.observed - finding.limit))
                ]
            )
        case .wrapsOnCanvas:
            return SubtitleWarningDetail(
                titleSource: AppUIStrings.subtitleWarningWrapsOnCanvasTitle,
                detailSource: AppUIStrings.subtitleWarningDetailWrapsOnCanvasTemplate,
                detailReplacements: ["{observed}": integer(finding.observed)]
            )
        case .repeatedPhrase:
            return SubtitleWarningDetail(
                titleSource: AppUIStrings.subtitleWarningRepeatedPhraseTitle,
                detailSource: AppUIStrings.subtitleWarningDetailRepeatedPhraseTemplate
            )
        case .adjacentDuplicate:
            return SubtitleWarningDetail(
                isAdjacentDuplicate: true,
                titleSource: AppUIStrings.subtitleWarningAdjacentDuplicateTitle,
                detailSource: AppUIStrings.subtitleWarningDetailAdjacentDuplicateTemplate
            )
        case .bracketUsage:
            return SubtitleWarningDetail(
                titleSource: AppUIStrings.subtitleWarningBracketUsageTitle,
                detailSource: AppUIStrings.subtitleWarningDetailBracketUsageTemplate
            )
        case .speakerDashFormat:
            return SubtitleWarningDetail(
                titleSource: AppUIStrings.subtitleWarningSpeakerDashFormatTitle,
                detailSource: AppUIStrings.subtitleWarningDetailSpeakerDashFormatTemplate
            )
        case .lowConfidence:
            return SubtitleWarningDetail(
                titleSource: AppUIStrings.subtitleWarningLowConfidenceTitle,
                detailSource: AppUIStrings.subtitleWarningDetailLowConfidenceTemplate,
                detailReplacements: ["{limit}": decimal(finding.limit)]
            )
        case .possibleMisspelling:
            guard let detail = finding.detail, !detail.isEmpty else {
                return SubtitleWarningDetail(
                    titleSource: AppUIStrings.subtitleWarningPossibleMisspellingTitle,
                    detailSource: AppUIStrings.subtitleWarningDetailPossibleMisspellingTemplate,
                    detailReplacements: ["{count}": integer(max(1, finding.observed))]
                )
            }
            return SubtitleWarningDetail(
                titleSource: AppUIStrings.subtitleWarningPossibleMisspellingTitle,
                detailSource: AppUIStrings.subtitleWarningDetailPossibleMisspellingWordsTemplate,
                detailReplacements: [
                    "{count}": integer(max(1, finding.observed)),
                    "{detail}": detail
                ]
            )
        case .possibleRecognitionError:
            guard let detail = finding.detail, !detail.isEmpty else {
                return SubtitleWarningDetail(
                    titleSource: AppUIStrings.subtitleWarningPossibleRecognitionErrorTitle,
                    detailSource: AppUIStrings.subtitleWarningDetailPossibleRecognitionErrorTemplate
                )
            }
            return SubtitleWarningDetail(
                titleSource: AppUIStrings.subtitleWarningPossibleRecognitionErrorTitle,
                detailSource: AppUIStrings.subtitleWarningDetailPossibleRecognitionErrorReasonTemplate,
                detailReplacements: ["{detail}": detail]
            )
        case .truncatedEnding, .anomalousWord, .spellingError:
            return linguisticDetail(for: finding)
        }
    }

    /// Owner (build 38): each linguistic signal gets its own sentence. A single
    /// "something is wrong with this text" line would have been unusable —
    /// a broken syllable, a stuttered word and a wrong 맞춤법 need different
    /// fixes, so the evidence selects the template and the offending fragment
    /// travels beside it as `{detail}`.
    private static func linguisticDetail(for finding: SubtitleLintFinding) -> SubtitleWarningDetail {
        let sample = finding.detail ?? ""
        switch finding.evidence {
        case .midWordCut:
            return SubtitleWarningDetail(
                titleSource: AppUIStrings.subtitleWarningTruncatedEndingMidWordTitle,
                detailSource: AppUIStrings.subtitleWarningDetailTruncatedEndingMidWordTemplate,
                detailReplacements: ["{detail}": sample]
            )
        case .hangingParticle:
            return SubtitleWarningDetail(
                titleSource: AppUIStrings.subtitleWarningTruncatedEndingHangingParticleTitle,
                detailSource: AppUIStrings.subtitleWarningDetailTruncatedEndingHangingParticleTemplate,
                detailReplacements: ["{detail}": sample]
            )
        case .brokenSyllable:
            return SubtitleWarningDetail(
                titleSource: AppUIStrings.subtitleWarningAnomalousWordBrokenSyllableTitle,
                detailSource: AppUIStrings.subtitleWarningDetailAnomalousWordBrokenSyllableTemplate,
                detailReplacements: ["{detail}": sample]
            )
        case .repeatedCharacters:
            return SubtitleWarningDetail(
                titleSource: AppUIStrings.subtitleWarningAnomalousWordRepeatedCharactersTitle,
                detailSource: AppUIStrings.subtitleWarningDetailAnomalousWordRepeatedCharactersTemplate,
                detailReplacements: ["{detail}": sample]
            )
        case .mixedScript:
            return SubtitleWarningDetail(
                titleSource: AppUIStrings.subtitleWarningAnomalousWordMixedScriptTitle,
                detailSource: AppUIStrings.subtitleWarningDetailAnomalousWordMixedScriptTemplate,
                detailReplacements: ["{detail}": sample]
            )
        case .nonwordRun:
            return SubtitleWarningDetail(
                titleSource: AppUIStrings.subtitleWarningAnomalousWordNonwordRunTitle,
                detailSource: AppUIStrings.subtitleWarningDetailAnomalousWordNonwordRunTemplate,
                detailReplacements: ["{detail}": sample]
            )
        case .koreanConfusable:
            return SubtitleWarningDetail(
                titleSource: AppUIStrings.subtitleWarningSpellingTitle,
                detailSource: AppUIStrings.subtitleWarningDetailSpellingKoreanTemplate,
                detailReplacements: ["{detail}": sample]
            )
        case .dictionary, .none:
            return SubtitleWarningDetail(
                titleSource: AppUIStrings.subtitleWarningSpellingTitle,
                detailSource: AppUIStrings.subtitleWarningDetailSpellingDictionaryTemplate,
                detailReplacements: [
                    "{count}": integer(max(1, finding.observed)),
                    "{detail}": sample
                ]
            )
        }
    }

    static func integer(_ value: Double) -> String {
        guard value.isFinite else { return "0" }
        return String(Int(value.rounded()))
    }

    static func decimal(_ value: Double) -> String {
        guard value.isFinite else { return "0" }
        // Trailing zeros read as noise in a sentence ("0.30s"), so 2 decimals
        // are formatted and then trimmed back to what actually varies.
        var text = String(format: "%.2f", value)
        while text.contains("."), text.hasSuffix("0") {
            text.removeLast()
        }
        if text.hasSuffix(".") {
            text.removeLast()
        }
        return text
    }
}

/// Owner (07-29) 2: placement contract for the subtitle warning popup.
///
/// Before this change the popup hung off the 14pt warning triangle and opened
/// to its trailing side, which put it outside the row the user was reading.
/// The owner fixed it to the highlighted subtitle itself, directly above, with
/// right-aligned text.
nonisolated enum SubtitleEditorRowWarningPopoverPlacement {
    /// Which view the popover's attachment anchor is taken from.
    nonisolated enum Anchor: String, Equatable, Sendable {
        /// The whole subtitle row — i.e. the highlighted caption.
        case highlightedRow
        /// The legacy anchor: the small trailing warning triangle.
        case warningTriangle
    }

    /// Anchor edge the popover's arrow attaches to. `.top` opens the popup
    /// above the anchor.
    nonisolated enum ArrowEdge: String, Equatable, Sendable {
        case top
        case bottom
        case leading
        case trailing
    }

    nonisolated enum ContentAlignment: String, Equatable, Sendable {
        case leading
        case trailing
    }

    static let anchor: Anchor = .highlightedRow
    static let arrowEdge: ArrowEdge = .top
    static let alignment: ContentAlignment = .trailing

    /// The owner allows a long popup but it must fit one screen. The reason
    /// list is therefore height-bounded and scrolls inside the bound instead
    /// of growing the popover past the display.
    static let maximumReasonListHeight: CGFloat = 260
}
