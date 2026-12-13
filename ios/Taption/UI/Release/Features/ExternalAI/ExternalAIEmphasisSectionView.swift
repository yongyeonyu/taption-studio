import SwiftUI

/// Emphasis proposals in the AI settings Providers tab (`EMPHDS1213` stage 3):
/// summary before each send, progress, then a checklist of captions with the
/// words the AI would emphasise.
struct ExternalAIEmphasisSectionView: View {
    let session: ExternalAIEmphasisSession
    let document: ExternalAIEmphasisSession.Document
    let hasStoredKey: Bool

    @ObservedObject private var coordinator: ExternalAIEmphasisSession.Coordinator
    @State private var excludedIDs = Set<UUID>()
    @Environment(\.proposedChapterMarkers) private var proposedChapterMarkers
    @Environment(\.appUILocalization) private var appUILocalization
    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings

    init(
        session: ExternalAIEmphasisSession,
        document: ExternalAIEmphasisSession.Document,
        hasStoredKey: Bool
    ) {
        self.session = session
        self.document = document
        self.hasStoredKey = hasStoredKey
        _coordinator = ObservedObject(wrappedValue: session.coordinator)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: EditorSettingsPopupView.Metrics.rowSpacing) {
            SettingsPopupSectionLabel(title: text(AppUIStrings.settingsAIEmphasisTitle))
            SettingsPopupCard {
                VStack(alignment: .leading, spacing: TaptionPopupMetrics.rowSpacing) {
                    message(AppUIStrings.settingsAIEmphasisDetail)
                    stateContent
                }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("section.settings.ai.emphasis")
        .onAppear(perform: refreshDocument)
        .onChange(of: document.revision) { _, _ in refreshDocument() }
        .onChange(of: document.projectID) { _, _ in refreshDocument() }
        .onDisappear {
            if case .running = coordinator.state { coordinator.cancel() }
        }
    }

    @ViewBuilder
    private var stateContent: some View {
        switch coordinator.state {
        case .idle:
            prepareRow
        case .consentRequired:
            message(AppUIStrings.settingsAIPolishConsentMessage, isError: true)
            prepareRow
        case .confirming(let summary):
            message(AppUIStrings.settingsAIPolishSummaryTemplate, [summary.items, summary.characters])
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
                message(AppUIStrings.settingsAIEmphasisRunningTemplate, [completed, total])
                Spacer(minLength: 0)
                button(AppUIStrings.commonCancelTitle, id: "cancel", action: coordinator.cancel)
            }
        case .proposalReady(let proposal):
            proposalContent(proposal)
        case .applied(let count):
            message(AppUIStrings.settingsAIEmphasisAppliedTemplate, [count])
            prepareRow
        case .failed(let failure):
            message(failure.settingsMessageSource, isError: true)
            prepareRow
        case .stale:
            message(AppUIStrings.settingsAIPolishStaleMessage, isError: true)
            prepareRow
        case .cancelled:
            message(AppUIStrings.settingsAIEmphasisCancelledMessage)
            prepareRow
        }
    }

    private var prepareRow: some View {
        let isEnabled = hasStoredKey && proposedChapterMarkers.isAvailable && session.snapshot != nil
        return button(AppUIStrings.settingsAIPolishPrepareTitle, id: "prepare") {
            refreshDocument()
            coordinator.prepare()
        }
        .disabled(!isEnabled)
        .taptionDisabledAppearance(!isEnabled)
    }

    @ViewBuilder
    private func proposalContent(_ proposal: ExternalAIEmphasisSession.Coordinator.Proposal) -> some View {
        if proposal.stoppedBy != nil {
            message(
                AppUIStrings.settingsAIPolishPartialTemplate,
                [proposal.completedChunks, proposal.totalChunks]
            )
        }
        if proposal.changes.isEmpty {
            message(AppUIStrings.settingsAIEmphasisNoChangesMessage)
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
                    AppUIStrings.settingsAIPolishApplyTemplate, [accepted.count],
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

    private func changeRow(_ change: ExternalAIEmphasisChange) -> some View {
        let isChecked = !excludedIDs.contains(change.id)
        let summary = change.spans
            .map { "\(styleName($0.style)): \($0.phrase)" }
            .joined(separator: " · ")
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
                    Text(verbatim: summary)
                        .foregroundStyle(editorInterfaceSettings.palette.primaryText)
                    Text(verbatim: change.text)
                        .foregroundStyle(editorInterfaceSettings.palette.secondaryText)
                        .lineLimit(3)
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
        .accessibilityIdentifier("row.settings.ai.emphasis.change")
    }

    private func styleName(_ style: SubtitleEmphasisStyle) -> String {
        switch style {
        case .bold: text(AppUIStrings.settingsAIEmphasisStyleBold)
        case .italic: text(AppUIStrings.settingsAIEmphasisStyleItalic)
        case .underline: text(AppUIStrings.settingsAIEmphasisStyleUnderline)
        case .color: text(AppUIStrings.settingsAIEmphasisStyleColor)
        }
    }

    private func refreshDocument() {
        var current = document
        current.markers = proposedChapterMarkers
        session.document = current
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
            accessibilityID: "button.settings.ai.emphasis.\(id)",
            isProminent: isProminent,
            action: action
        )
    }
}
