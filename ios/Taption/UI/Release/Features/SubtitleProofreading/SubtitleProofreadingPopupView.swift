import SwiftUI

nonisolated struct SubtitleProofreadingPopupPlacement: Equatable {
    let width: CGFloat
    let maximumHeight: CGFloat
    let x: CGFloat
    let y: CGFloat

    static func resolve(
        panelFrame: CGRect,
        anchorScreenRect: CGRect,
        placesAboveOnCompactWidth: Bool
    ) -> Self {
        let anchor = anchorScreenRect.offsetBy(
            dx: -panelFrame.minX,
            dy: -panelFrame.minY
        )
        let width = min(320, max(160, panelFrame.width - 16))
        let spacing = TaptionDesignMetrics.compactSpacing
        let maximumHeight: CGFloat
        if placesAboveOnCompactWidth {
            maximumHeight = min(
                320,
                max(120, anchorScreenRect.minY - 8 - spacing)
            )
        } else {
            maximumHeight = min(320, max(120, panelFrame.height - 16))
        }
        let x = min(
            max(8, anchor.midX - width / 2),
            max(8, panelFrame.width - width - 8)
        )
        let y: CGFloat
        if placesAboveOnCompactWidth {
            let globalTopLimit = 8 - panelFrame.minY
            y = max(
                globalTopLimit,
                anchor.minY - maximumHeight - spacing
            )
        } else {
            y = min(
                max(8, anchor.maxY + spacing),
                max(8, panelFrame.height - maximumHeight - 8)
            )
        }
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
    let onDismiss: () -> Void
    @Environment(\.appUILocalization) private var appUILocalization
    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings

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
        .shadow(color: .black.opacity(0.22), radius: 12, y: 4)
        .accessibilityElement(children: .contain)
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
