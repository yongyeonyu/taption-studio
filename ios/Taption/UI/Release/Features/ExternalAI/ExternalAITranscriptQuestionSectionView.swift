import SwiftUI

/// Transcript Q&A in the AI settings Providers tab (`FEAT-028` Phase 4): a
/// question field, the summary before the send, then result rows that move
/// the playhead to their subtitle. Nothing in the document changes.
struct ExternalAITranscriptQuestionSectionView: View {
    let session: ExternalAITranscriptQuestionSession
    let document: ExternalAITranscriptQuestionSession.Document
    let hasStoredKey: Bool

    @ObservedObject private var coordinator: ExternalAITranscriptQuestionSession.Coordinator
    @State private var question = ""
    @State private var missingRowNotice = false
    @Environment(\.proposedChapterMarkers) private var proposedChapterMarkers
    @Environment(\.appUILocalization) private var appUILocalization
    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings

    init(
        session: ExternalAITranscriptQuestionSession,
        document: ExternalAITranscriptQuestionSession.Document,
        hasStoredKey: Bool
    ) {
        self.session = session
        self.document = document
        self.hasStoredKey = hasStoredKey
        _coordinator = ObservedObject(wrappedValue: session.coordinator)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: EditorSettingsPopupView.Metrics.rowSpacing) {
            SettingsPopupSectionLabel(title: text(AppUIStrings.settingsAIQuestionTitle))
            SettingsPopupCard {
                VStack(alignment: .leading, spacing: TaptionPopupMetrics.rowSpacing) {
                    message(AppUIStrings.settingsAIQuestionDetail)
                    questionField
                    stateContent
                }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("section.settings.ai.question")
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
                    missingRowNotice = false
                    refreshDocument()
                    coordinator.confirmSend()
                }
                button(AppUIStrings.commonCancelTitle, id: "cancel", action: coordinator.cancel)
                Spacer(minLength: 0)
            }
        case .running(let completed, let total):
            HStack(spacing: TaptionPopupMetrics.rowSpacing) {
                ProgressView().accessibilityHidden(true)
                message(AppUIStrings.settingsAIQuestionRunningMessage)
                Spacer(minLength: 0)
                button(AppUIStrings.commonCancelTitle, id: "cancel", action: coordinator.cancel)
            }
        case .proposalReady(let proposal):
            proposalContent(proposal)
        case .applied:
            prepareRow
        case .failed(let failure):
            message(failure.settingsMessageSource, isError: true)
            prepareRow
        case .stale:
            message(AppUIStrings.settingsAIPolishStaleMessage, isError: true)
            prepareRow
        case .cancelled:
            message(AppUIStrings.settingsAIQuestionCancelledMessage)
            prepareRow
        }
    }

    private var prepareRow: some View {
        let isEnabled = hasStoredKey && proposedChapterMarkers.isAvailable
            && !document.captions.isEmpty
            && !question.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && question.count <= ExternalAITranscriptQuestionTask.maximumQuestionLength
        return button(AppUIStrings.settingsAIQuestionAskTitle, id: "ask") {
            refreshDocument()
            coordinator.prepare()
        }
        .disabled(!isEnabled)
        .taptionDisabledAppearance(!isEnabled)
    }

    @ViewBuilder
    private func proposalContent(_ proposal: ExternalAITranscriptQuestionSession.Coordinator.Proposal) -> some View {
        if proposal.stoppedBy != nil {
            message(
                AppUIStrings.settingsAIPolishPartialTemplate,
                [proposal.completedChunks, proposal.totalChunks]
            )
        }
        if proposal.changes.isEmpty {
            message(AppUIStrings.settingsAIQuestionNoMatchesMessage)
            prepareRow
        } else {
            if missingRowNotice {
                message(AppUIStrings.settingsAIQuestionMissingMessage, isError: true)
            }
            ScrollView(.vertical) {
                LazyVStack(alignment: .leading, spacing: 0) {
                    ForEach(proposal.changes) { changeRow($0) }
                }
            }
            .frame(maxHeight: 320)
            HStack(spacing: TaptionPopupMetrics.rowSpacing) {
                button(AppUIStrings.settingsAIQuestionCloseTitle, id: "close", action: coordinator.cancel)
                Spacer(minLength: 0)
            }
        }
    }

    private func changeRow(_ change: ExternalAITranscriptMatch) -> some View {
        Button {
            refreshDocument()
            missingRowNotice = !session.jump(to: change)
        } label: {
            HStack(alignment: .top, spacing: TaptionPopupMetrics.rowSpacing) {
                Image(systemName: "arrow.right.to.line")
                    .font(.system(size: TaptionTypographyMetrics.standardIconSize))
                    .foregroundStyle(editorInterfaceSettings.palette.accentPrimary)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: TaptionDesignMetrics.microSpacing) {
                    Text(verbatim: clock(change.start))
                        .foregroundStyle(editorInterfaceSettings.palette.mutedText)
                    Text(verbatim: change.text)
                        .foregroundStyle(editorInterfaceSettings.palette.primaryText)
                        .lineLimit(2)
                    Text(verbatim: change.note)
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
        .accessibilityHint(text(AppUIStrings.settingsAIQuestionJumpHint))
        .accessibilityIdentifier("row.settings.ai.question.match")
    }

    private func refreshDocument() {
        var current = document
        current.question = question
        current.navigation = proposedChapterMarkers
        session.document = current
    }

    private var questionField: some View {
        TextField(text(AppUIStrings.settingsAIQuestionPlaceholder), text: $question)
            .font(.system(size: TaptionTypographyMetrics.bodyFontSize))
            .foregroundStyle(editorInterfaceSettings.palette.primaryText)
            .submitLabel(.search)
            .onSubmit {
                guard !question.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
                refreshDocument()
                coordinator.prepare()
            }
            .padding(.horizontal, TaptionDesignMetrics.compactSpacing)
            .frame(minHeight: TaptionControlMetrics.minimumTouchTargetHeight)
            .background(editorInterfaceSettings.palette.subtleControlFill)
            .clipShape(RoundedRectangle(cornerRadius: TaptionDesignMetrics.controlCornerRadius))
            .accessibilityIdentifier("field.settings.ai.question")
    }

    private func clock(_ time: TimeInterval) -> String {
        let seconds = Int(time)
        return seconds >= 3_600
            ? String(format: "%d:%02d:%02d", seconds / 3_600, seconds / 60 % 60, seconds % 60)
            : String(format: "%d:%02d", seconds / 60, seconds % 60)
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
            accessibilityID: "button.settings.ai.question.\(id)",
            isProminent: isProminent,
            action: action
        )
    }
}
