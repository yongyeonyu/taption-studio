import CoreGraphics
import Foundation

/// Owner (07-29) 2: one user-visible reason a subtitle row shows its warning
/// triangle, plus the numbers that produced it.
///
/// The reason is carried as a catalog *source template* together with its
/// substitutions instead of a finished sentence. A sentence with a number
/// already interpolated into it ("Caption is too long (52/39 characters).")
/// can never be found in `Language/screens/*.json`, so the previous shape was
/// structurally unlocalizable. Keeping the template and the values apart lets
/// the popup call `AppUILocalization.text(_:replacements:)` and still show the
/// measured value next to the limit that was exceeded.
nonisolated struct SubtitleWarningDetail: Equatable, Sendable {
    let source: String
    let replacements: [String: String]

    init(_ source: String, _ replacements: [String: String] = [:]) {
        self.source = source
        self.replacements = replacements
    }

    /// English rendering. Used for the status line and automation logs, which
    /// are not localized surfaces.
    var englishText: String {
        replacements.reduce(source) { partial, entry in
            partial.replacingOccurrences(of: entry.key, with: entry.value)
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
                AppUIStrings.subtitleWarningDetailTooLongTemplate,
                [
                    "{observed}": integer(finding.observed),
                    "{limit}": integer(finding.limit),
                    "{excess}": integer(max(0, finding.observed - finding.limit))
                ]
            )
        case .tooFast:
            return SubtitleWarningDetail(
                AppUIStrings.subtitleWarningDetailTooFastTemplate,
                [
                    "{observed}": decimal(finding.observed),
                    "{limit}": decimal(finding.limit)
                ]
            )
        case .tooShortDuration:
            return SubtitleWarningDetail(
                AppUIStrings.subtitleWarningDetailTooShortDurationTemplate,
                [
                    "{observed}": decimal(finding.observed),
                    "{limit}": decimal(finding.limit),
                    "{excess}": decimal(max(0, finding.limit - finding.observed))
                ]
            )
        case .tooManyLines:
            return SubtitleWarningDetail(
                AppUIStrings.subtitleWarningDetailTooManyLinesTemplate,
                [
                    "{observed}": integer(finding.observed),
                    "{limit}": integer(finding.limit),
                    "{excess}": integer(max(0, finding.observed - finding.limit))
                ]
            )
        case .wrapsOnCanvas:
            return SubtitleWarningDetail(
                AppUIStrings.subtitleWarningDetailWrapsOnCanvasTemplate,
                ["{observed}": integer(finding.observed)]
            )
        case .repeatedPhrase:
            return SubtitleWarningDetail(
                AppUIStrings.subtitleWarningDetailRepeatedPhraseTemplate
            )
        case .adjacentDuplicate:
            return SubtitleWarningDetail(
                AppUIStrings.subtitleWarningDetailAdjacentDuplicateTemplate
            )
        case .bracketUsage:
            return SubtitleWarningDetail(
                AppUIStrings.subtitleWarningDetailBracketUsageTemplate
            )
        case .speakerDashFormat:
            return SubtitleWarningDetail(
                AppUIStrings.subtitleWarningDetailSpeakerDashFormatTemplate
            )
        case .lowConfidence:
            return SubtitleWarningDetail(
                AppUIStrings.subtitleWarningDetailLowConfidenceTemplate,
                ["{limit}": decimal(finding.limit)]
            )
        case .possibleMisspelling:
            guard let detail = finding.detail, !detail.isEmpty else {
                return SubtitleWarningDetail(
                    AppUIStrings.subtitleWarningDetailPossibleMisspellingTemplate,
                    ["{count}": integer(max(1, finding.observed))]
                )
            }
            return SubtitleWarningDetail(
                AppUIStrings.subtitleWarningDetailPossibleMisspellingWordsTemplate,
                [
                    "{count}": integer(max(1, finding.observed)),
                    "{detail}": detail
                ]
            )
        case .possibleRecognitionError:
            guard let detail = finding.detail, !detail.isEmpty else {
                return SubtitleWarningDetail(
                    AppUIStrings.subtitleWarningDetailPossibleRecognitionErrorTemplate
                )
            }
            return SubtitleWarningDetail(
                AppUIStrings.subtitleWarningDetailPossibleRecognitionErrorReasonTemplate,
                ["{detail}": detail]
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
                AppUIStrings.subtitleWarningDetailTruncatedEndingMidWordTemplate,
                ["{detail}": sample]
            )
        case .hangingParticle:
            return SubtitleWarningDetail(
                AppUIStrings.subtitleWarningDetailTruncatedEndingHangingParticleTemplate,
                ["{detail}": sample]
            )
        case .brokenSyllable:
            return SubtitleWarningDetail(
                AppUIStrings.subtitleWarningDetailAnomalousWordBrokenSyllableTemplate,
                ["{detail}": sample]
            )
        case .repeatedCharacters:
            return SubtitleWarningDetail(
                AppUIStrings.subtitleWarningDetailAnomalousWordRepeatedCharactersTemplate,
                ["{detail}": sample]
            )
        case .mixedScript:
            return SubtitleWarningDetail(
                AppUIStrings.subtitleWarningDetailAnomalousWordMixedScriptTemplate,
                ["{detail}": sample]
            )
        case .nonwordRun:
            return SubtitleWarningDetail(
                AppUIStrings.subtitleWarningDetailAnomalousWordNonwordRunTemplate,
                ["{detail}": sample]
            )
        case .koreanConfusable:
            return SubtitleWarningDetail(
                AppUIStrings.subtitleWarningDetailSpellingKoreanTemplate,
                ["{detail}": sample]
            )
        case .dictionary, .none:
            return SubtitleWarningDetail(
                AppUIStrings.subtitleWarningDetailSpellingDictionaryTemplate,
                [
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
