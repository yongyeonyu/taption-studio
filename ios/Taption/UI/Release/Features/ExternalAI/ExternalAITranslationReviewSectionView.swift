import SwiftUI

/// Translation review in the subtitle translation tab (`FEAT-028` Phase 3):
/// summary before each send, progress, then a checklist of proposed rewrites.
struct ExternalAITranslationReviewSectionView: View {
    let session: ExternalAITranslationReviewSession
    let state: SubtitleTranslationProjectState

    @ObservedObject private var coordinator: ExternalAITranslationReviewCoordinator
    @State private var excludedIDs = Set<UUID>()
    @State private var hasStoredKey = false
    @Environment(\.subtitleTranslationReview) private var bridge
    @Environment(\.appUILocalization) private var appUILocalization
    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings

    init(session: ExternalAITranslationReviewSession, state: SubtitleTranslationProjectState) {
        self.session = session
        self.state = state
        _coordinator = ObservedObject(wrappedValue: session.coordinator)
    }

    var body: some View {
        SettingsPopupCard {
            VStack(alignment: .leading, spacing: TaptionPopupMetrics.rowSpacing) {
                SettingsPopupSectionLabel(title: text(AppUIStrings.autoTranslationAIReviewTitle))
                message(AppUIStrings.autoTranslationAIReviewDetail)
                stateContent
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("section.auto_caption_menu.translation.ai_review")
        .onAppear {
            hasStoredKey = session.hasStoredKey
            refreshDocument()
        }
        .onChange(of: state) { _, _ in refreshDocument() }
        .onChange(of: bridge.projectURL) { _, _ in refreshDocument() }
        .onDisappear {
            // Nothing more is sent once the user leaves this screen.
            if case .running = coordinator.state { coordinator.cancel() }
        }
    }

    @ViewBuilder
    private var stateContent: some View {
        switch coordinator.state {
        case .idle:
            prepareRow
        case .consentRequired:
            message(AppUIStrings.autoTranslationAIReviewConsentMessage, isError: true)
            prepareRow
        case .confirming(let cues, let characters):
            message(AppUIStrings.autoTranslationAIReviewSummaryTemplate, [cues, characters])
            HStack(spacing: TaptionPopupMetrics.rowSpacing) {
                button(AppUIStrings.settingsAIPolishSendTitle, id: "send", isProminent: true) {
                    excludedIDs = []
                    refreshDocument()
                    coordinator.confirmSend()
                }
                button(AppUIStrings.commonCancelTitle, id: "cancel", action: coordinator.cancel)
                Spacer(minLength: 0)
            }
        case .running(let completed, let total):
            HStack(spacing: TaptionPopupMetrics.rowSpacing) {
                ProgressView().accessibilityHidden(true)
                message(AppUIStrings.autoTranslationAIReviewRunningTemplate, [completed, total])
                Spacer(minLength: 0)
                button(AppUIStrings.commonCancelTitle, id: "cancel", action: coordinator.cancel)
            }
        case .proposalReady(let proposal):
            proposalContent(proposal)
        case .applied(let count):
            message(AppUIStrings.autoTranslationAIReviewAppliedTemplate, [count])
            prepareRow
        case .failed(let failure):
            message(failure.settingsMessageSource, isError: true)
            prepareRow
        case .stale:
            message(AppUIStrings.autoTranslationAIReviewStaleMessage, isError: true)
            prepareRow
        case .cancelled:
            message(AppUIStrings.autoTranslationAIReviewCancelledMessage)
            prepareRow
        }
    }

    private var prepareRow: some View {
        let isEnabled = hasStoredKey && bridge.isAvailable && session.snapshot != nil
        return button(AppUIStrings.autoTranslationAIReviewPrepareTitle, id: "prepare") {
            hasStoredKey = session.hasStoredKey
            refreshDocument()
            coordinator.prepare()
        }
        .disabled(!isEnabled)
        .taptionDisabledAppearance(!isEnabled)
    }

    @ViewBuilder
    private func proposalContent(_ proposal: ExternalAITranslationReviewCoordinator.Proposal) -> some View {
        if proposal.stoppedBy != nil {
            message(
                AppUIStrings.autoTranslationAIReviewPartialTemplate,
                [proposal.completedChunks, proposal.totalChunks]
            )
        }
        if proposal.changes.isEmpty {
            message(AppUIStrings.autoTranslationAIReviewNoChangesMessage)
            prepareRow
        } else {
            let accepted = Set(proposal.changes.map(\.id)).subtracting(excludedIDs)
            ScrollView(.vertical) {
                LazyVStack(alignment: .leading, spacing: 0) {
                    ForEach(proposal.changes) { changeRow($0) }
                }
            }
            .frame(maxHeight: 320)
            HStack(spacing: TaptionPopupMetrics.rowSpacing) {
                button(
                    AppUIStrings.autoTranslationAIReviewApplyTemplate, [accepted.count],
                    id: "apply", isProminent: true
                ) {
                    refreshDocument()
                    coordinator.accept(accepted)
                }
                .disabled(accepted.isEmpty)
                .taptionDisabledAppearance(accepted.isEmpty)
                button(AppUIStrings.commonCancelTitle, id: "cancel", action: coordinator.cancel)
                Spacer(minLength: 0)
            }
        }
    }

    private func changeRow(_ change: ExternalAIPolishChange) -> some View {
        let isChecked = !excludedIDs.contains(change.id)
        return Button {
            excludedIDs.formSymmetricDifference([change.id])
        } label: {
            HStack(alignment: .top, spacing: TaptionPopupMetrics.rowSpacing) {
                Image(systemName: isChecked ? "checkmark.square.fill" : "square")
                    .font(.system(size: TaptionTypographyMetrics.standardIconSize))
                    .foregroundStyle(
                        isChecked
                            ? editorInterfaceSettings.palette.accentPrimary
                            : editorInterfaceSettings.palette.secondaryText
                    )
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: TaptionDesignMetrics.microSpacing) {
                    Text(verbatim: change.before)
                        .strikethrough()
                        .foregroundStyle(editorInterfaceSettings.palette.secondaryText)
                    Text(verbatim: change.after)
                        .foregroundStyle(editorInterfaceSettings.palette.primaryText)
                }
                .font(.system(size: TaptionTypographyMetrics.bodyFontSize))
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.vertical, TaptionDesignMetrics.compactSpacing)
            .frame(minHeight: TaptionControlMetrics.minimumTouchTargetHeight)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isChecked ? .isSelected : [])
        .accessibilityIdentifier("row.auto_caption_menu.translation.ai_review.change")
    }

    private func refreshDocument() {
        session.update(state: state, bridge: bridge)
    }

    private func text(_ source: String, _ values: [Int] = []) -> String {
        var replacements: [String: String] = [:]
        for (index, value) in values.enumerated() {
            replacements["value\(index + 1)"] = value.formatted()
        }
        return appUILocalization.text(source, replacements: replacements)
    }

    private func message(_ source: String, _ values: [Int] = [], isError: Bool = false) -> some View {
        Text(text(source, values))
            .font(.system(size: TaptionTypographyMetrics.metadataFontSize))
            .foregroundStyle(
                isError
                    ? editorInterfaceSettings.palette.destructiveAccent
                    : editorInterfaceSettings.palette.mutedText
            )
            .fixedSize(horizontal: false, vertical: true)
    }

    private func button(
        _ source: String, _ values: [Int] = [], id: String,
        isProminent: Bool = false, action: @escaping () -> Void
    ) -> some View {
        SettingsPopupFooterActionButton(
            title: text(source, values),
            accessibilityID: "button.auto_caption_menu.translation.ai_review.\(id)",
            isProminent: isProminent,
            action: action
        )
    }
}
