import SwiftUI

nonisolated struct SubtitleProofreadingPopupPlacement: Equatable {
    let width: CGFloat
    let maximumHeight: CGFloat
    let x: CGFloat
    let y: CGFloat

    static func resolve(
        panelFrame: CGRect,
        anchorScreenRect: CGRect,
        protectedTextScreenRect: CGRect? = nil,
        placesAboveOnCompactWidth: Bool
    ) -> Self {
        let anchor = anchorScreenRect.offsetBy(
            dx: -panelFrame.minX,
            dy: -panelFrame.minY
        )
        let protectedScreenRect: CGRect
        if let protectedTextScreenRect,
           protectedTextScreenRect.width > 0,
           protectedTextScreenRect.height > 0 {
            protectedScreenRect = protectedTextScreenRect.union(anchorScreenRect)
        } else {
            protectedScreenRect = anchorScreenRect
        }
        let protectedText = protectedScreenRect.offsetBy(
            dx: -panelFrame.minX,
            dy: -panelFrame.minY
        )
        let width = min(320, max(160, panelFrame.width - 16))
        let spacing = TaptionDesignMetrics.compactSpacing
        let topLimit = placesAboveOnCompactWidth ? 8 - panelFrame.minY : 8
        let bottomLimit = panelFrame.height - 8
        let availableAbove = max(
            0,
            protectedText.minY - spacing - topLimit
        )
        let availableBelow = max(
            0,
            bottomLimit - protectedText.maxY - spacing
        )
        let placesAbove = placesAboveOnCompactWidth
            || availableAbove > availableBelow
        let maximumHeight = min(
            320,
            max(1, placesAbove ? availableAbove : availableBelow)
        )
        let x = min(
            max(8, anchor.midX - width / 2),
            max(8, panelFrame.width - width - 8)
        )
        let y = placesAbove
            ? protectedText.minY - spacing - maximumHeight
            : protectedText.maxY + spacing
        return Self(
            width: width,
            maximumHeight: maximumHeight,
            x: x,
            y: y
        )
    }
}

struct SubtitleProofreadingPopupView: View {
    let session: SubtitleProofreadingSession
    let width: CGFloat
    let maximumHeight: CGFloat
    let fillsMaximumHeight: Bool
    let onSelectWord: (String) -> Void
    let onSelectSentence: (String) -> Void
    var onIgnoreLineProposal: () -> Void = {}
    let onDismiss: () -> Void
    @Environment(\.appUILocalization) private var appUILocalization
    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings
    @State private var localModelNotice = LocalLLMProofreadingNotice.none

    var body: some View {
        SettingsPopupCard {
            ScrollView(.vertical) {
                VStack(
                    alignment: .leading,
                    spacing: TaptionPopupMetrics.rowSpacing
                ) {
                    HStack(spacing: TaptionPopupMetrics.rowSpacing) {
                        Text(appUILocalization.text(
                            AppUIStrings.subtitleProofreadingTitle
                        ))
                            .taptionPopupTextStyle(
                                .title,
                                palette: editorInterfaceSettings.palette
                            )
                        Spacer(minLength: 12)
                        Button(action: onDismiss) {
                            Image(systemName: "xmark")
                                .frame(
                                    width: TaptionControlMetrics
                                        .minimumTouchTargetHeight,
                                    height: TaptionControlMetrics
                                        .minimumTouchTargetHeight
                                )
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(appUILocalization.text(
                            AppUIStrings.subtitleProofreadingCloseTitle
                        ))
                        .accessibilityIdentifier(
                            "button.subtitle_proofreading.close"
                        )
                    }

                    if let lineProposal = session.lineProposal {
                        lineProposalContent(lineProposal)
                    } else {
                        suggestionSection(
                            title: appUILocalization.text(
                                AppUIStrings.subtitleProofreadingWordSuggestionsTitle
                            ),
                            candidates: session.wordSuggestions,
                            prefix: "word",
                            action: onSelectWord
                        )

                        SettingsPopupSectionLabel(
                            title: appUILocalization.text(
                                AppUIStrings
                                    .subtitleProofreadingSentenceSuggestionsTitle
                            )
                        )
                        .accessibilityIdentifier(
                            "section.subtitle_proofreading.sentence_suggestions"
                        )
                        sentenceContent
                    }
                    localModelNoticeContent
                }
            }
            .task {
                localModelNotice = await Task.detached { LocalLLMProofreadingNotice.current }.value
            }
            .frame(
                maxHeight: max(
                    80,
                    maximumHeight
                        - EditorSettingsPopupView.Metrics.panelPadding * 2
                )
            )
        }
        .frame(width: width)
        .frame(
            minHeight: fillsMaximumHeight ? maximumHeight : nil,
            maxHeight: maximumHeight
        )
        .background(
            RoundedRectangle(
                cornerRadius: TaptionDesignMetrics.cardCornerRadius,
                style: .continuous
            )
            .fill(editorInterfaceSettings.palette.floatingPopupSurface)
        )
        .shadow(color: .black.opacity(0.22), radius: 12, y: 4)
        .accessibilityElement(children: .contain)
        // CMP015C-D A11Y-13: a modal card that the escape gesture dismisses.
        .accessibilityAddTraits(.isModal)
        .accessibilityAction(.escape) {
            onDismiss()
        }
        .accessibilityIdentifier("popup.subtitle_proofreading")
    }

    @ViewBuilder
    private func suggestionSection(
        title: String,
        candidates: [String],
        prefix: String,
        action: @escaping (String) -> Void
    ) -> some View {
        SettingsPopupSectionLabel(title: title)
            .accessibilityIdentifier(
                "section.subtitle_proofreading.\(prefix)_suggestions"
            )
        if candidates.isEmpty {
            unavailableText(AppUIStrings.subtitleProofreadingNoSuggestionsMessage)
        } else {
            ForEach(Array(candidates.enumerated()), id: \.offset) { index, candidate in
                suggestionButton(
                    candidate,
                    accessibilityID: "button.subtitle_proofreading.\(prefix).\(index)",
                    action: { action(candidate) }
                )
            }
        }
    }

    @ViewBuilder
    private var sentenceContent: some View {
        switch session.sentenceAvailability {
        case .loading:
            HStack(spacing: TaptionDesignMetrics.compactSpacing) {
                ProgressView()
                unavailableText(AppUIStrings.subtitleProofreadingLoadingMessage)
            }
        case .unavailable:
            unavailableText(AppUIStrings.subtitleProofreadingUnavailableMessage)
        case .languageUnavailable:
            unavailableText(
                AppUIStrings.subtitleProofreadingLanguageUnavailableMessage
            )
        case .failed:
            unavailableText(AppUIStrings.subtitleProofreadingRequestFailedMessage)
        case .available:
            if session.sentenceSuggestions.isEmpty {
                unavailableText(AppUIStrings.subtitleProofreadingNoSuggestionsMessage)
            } else {
                ForEach(Array(session.sentenceSuggestions.enumerated()), id: \.offset) { index, candidate in
                    suggestionButton(
                        candidate,
                        accessibilityID: "button.subtitle_proofreading.sentence.\(index)",
                        action: { onSelectSentence(candidate) }
                    )
                }
            }
        }
    }

    /// A whole-line proposal: the original and the proposed line one above
    /// the other, then Accept and Ignore. Nothing changes before Accept.
    @ViewBuilder
    private func lineProposalContent(_ proposal: String) -> some View {
        SettingsPopupSectionLabel(
            title: appUILocalization.text(AppUIStrings.subtitleProofreadingLineSuggestionTitle)
        )
        .accessibilityIdentifier("section.subtitle_proofreading.line_suggestion")
        lineText(
            title: AppUIStrings.subtitleProofreadingLineOriginalTitle,
            text: session.sourceText,
            color: editorInterfaceSettings.palette.secondaryText,
            identifier: "label.subtitle_proofreading.line.original"
        )
        lineText(
            title: AppUIStrings.subtitleProofreadingLineSuggestedTitle,
            text: proposal,
            color: editorInterfaceSettings.palette.primaryText,
            identifier: "label.subtitle_proofreading.line.suggested"
        )
        HStack(spacing: TaptionPopupMetrics.rowSpacing) {
            SettingsPopupFooterActionButton(
                title: appUILocalization.text(AppUIStrings.subtitleProofreadingLineAcceptTitle),
                accessibilityID: "button.subtitle_proofreading.line.accept",
                isProminent: true,
                action: { onSelectSentence(proposal) }
            )
            SettingsPopupFooterActionButton(
                title: appUILocalization.text(AppUIStrings.subtitleProofreadingLineIgnoreTitle),
                accessibilityID: "button.subtitle_proofreading.line.ignore",
                isProminent: false,
                action: onIgnoreLineProposal
            )
            Spacer(minLength: 0)
        }
    }

    private func lineText(
        title: String,
        text: String,
        color: Color,
        identifier: String
    ) -> some View {
        VStack(alignment: .leading, spacing: TaptionDesignMetrics.microSpacing) {
            Text(appUILocalization.text(title))
                .font(.system(size: TaptionTypographyMetrics.metadataFontSize, weight: .semibold))
                .foregroundStyle(editorInterfaceSettings.palette.mutedText)
            Text(verbatim: text)
                .font(TaptionPopupTextRole.body.font)
                .foregroundStyle(color)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier(identifier)
    }

    @ViewBuilder
    private var localModelNoticeContent: some View {
        switch localModelNotice {
        case .none:
            EmptyView()
        case .downloadAvailable:
            unavailableText(AppUIStrings.subtitleProofreadingLocalModelDownloadMessage)
                .accessibilityIdentifier("label.subtitle_proofreading.local_model.download")
        case .active:
            unavailableText(AppUIStrings.subtitleProofreadingLocalModelActiveMessage)
                .accessibilityIdentifier("label.subtitle_proofreading.local_model.active")
        }
    }

    private func suggestionButton(
        _ candidate: String,
        accessibilityID: String,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Text(candidate)
                .font(TaptionPopupTextRole.body.font)
                .foregroundStyle(editorInterfaceSettings.palette.primaryText)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, TaptionPopupMetrics.rowSpacing)
                .padding(.vertical, TaptionPopupMetrics.rowSpacing)
                .frame(minHeight: TaptionPopupMetrics.rowHeight, alignment: .leading)
                .background(editorInterfaceSettings.palette.badgeBackground)
                .clipShape(
                    RoundedRectangle(
                        cornerRadius: TaptionDesignMetrics.microCornerRadius,
                        style: .continuous
                    )
                )
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(accessibilityID)
    }

    private func unavailableText(_ source: String) -> some View {
        Text(appUILocalization.text(source))
            .font(TaptionPopupTextRole.body.font)
            .foregroundStyle(editorInterfaceSettings.palette.secondaryText)
            .fixedSize(horizontal: false, vertical: true)
    }
}
