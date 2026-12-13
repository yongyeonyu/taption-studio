import SwiftUI

/// Glossary proposals in the AI settings Providers tab (`FEAT-028` Phase 3, ADR
/// `BYOA1213P3`): summary before each send, progress, then a checklist of
/// proposed terms that go to the correction note.
struct ExternalAIGlossarySectionView: View {
    let session: ExternalAIGlossarySession
    let document: ExternalAIGlossarySession.Document
    let hasStoredKey: Bool

    @ObservedObject private var coordinator: ExternalAIGlossarySession.Coordinator
    @State private var excludedIDs = Set<UUID>()
    @Environment(\.appUILocalization) private var appUILocalization
    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings

    init(
        session: ExternalAIGlossarySession,
        document: ExternalAIGlossarySession.Document,
        hasStoredKey: Bool
    ) {
        self.session = session
        self.document = document
        self.hasStoredKey = hasStoredKey
        _coordinator = ObservedObject(wrappedValue: session.coordinator)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: EditorSettingsPopupView.Metrics.rowSpacing) {
            SettingsPopupSectionLabel(title: text(AppUIStrings.settingsAIGlossaryTitle))
            SettingsPopupCard {
                VStack(alignment: .leading, spacing: TaptionPopupMetrics.rowSpacing) {
                    message(AppUIStrings.settingsAIGlossaryDetail)
                    stateContent
                }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("section.settings.ai.glossary")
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
                message(AppUIStrings.settingsAIGlossaryRunningTemplate, [completed, total])
                Spacer(minLength: 0)
                button(AppUIStrings.commonCancelTitle, id: "cancel", action: coordinator.cancel)
            }
        case .proposalReady(let proposal):
            proposalContent(proposal)
        case .applied(let count):
            message(AppUIStrings.settingsAIGlossaryAppliedTemplate, [count])
            prepareRow
        case .failed(let failure):
            message(failure.settingsMessageSource, isError: true)
            prepareRow
        case .stale:
            message(AppUIStrings.settingsAIPolishStaleMessage, isError: true)
            prepareRow
        case .cancelled:
            message(AppUIStrings.settingsAIGlossaryCancelledMessage)
            prepareRow
        }
    }

    private var prepareRow: some View {
        let isEnabled = hasStoredKey && document.addGlossary != nil && session.snapshot != nil
        return button(AppUIStrings.settingsAIPolishPrepareTitle, id: "prepare") {
            refreshDocument()
            coordinator.prepare()
        }
        .disabled(!isEnabled)
        .taptionDisabledAppearance(!isEnabled)
    }

    @ViewBuilder
    private func proposalContent(_ proposal: ExternalAIGlossarySession.Coordinator.Proposal) -> some View {
        if proposal.stoppedBy != nil {
            message(
                AppUIStrings.settingsAIPolishPartialTemplate,
                [proposal.completedChunks, proposal.totalChunks]
            )
        }
        if proposal.changes.isEmpty {
            message(AppUIStrings.settingsAIGlossaryNoChangesMessage)
            prepareRow
        } else {
            let changes = ExternalAIGlossarySession.uniqueChanges(proposal.changes)
            let accepted = Set(changes.map(\.id)).subtracting(excludedIDs)
            ScrollView(.vertical) {
                LazyVStack(alignment: .leading, spacing: 0) {
                    ForEach(changes) { changeRow($0) }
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

    private func changeRow(_ change: ExternalAIGlossaryChange) -> some View {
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
                    Text(verbatim: "\(change.from) → \(change.to)")
                        .foregroundStyle(editorInterfaceSettings.palette.primaryText)
                    Text(text(AppUIStrings.settingsAIGlossaryOccurrencesTemplate, [change.occurrences]))
                        .foregroundStyle(editorInterfaceSettings.palette.mutedText)
                    Text(verbatim: change.example)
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
        .accessibilityIdentifier("row.settings.ai.glossary.change")
    }

    private func refreshDocument() {
        session.document = document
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
            accessibilityID: "button.settings.ai.glossary.\(id)",
            isProminent: isProminent,
            action: action
        )
    }
}
