import SwiftUI

/// Sound descriptions in the AI settings Providers tab (`FEAT-028` Phase 3,
/// ADR `BYOA1213P3`): on-device detection first, then the summary before each
/// send, progress, and a checklist of proposed cues.
struct ExternalAISoundDescriptionSectionView: View {
    let session: ExternalAISoundDescriptionSession
    let document: ExternalAISoundDescriptionSession.Document
    let hasStoredKey: Bool

    @ObservedObject private var coordinator: ExternalAISoundDescriptionSession.Coordinator
    @State private var excludedIDs = Set<UUID>()
    @ObservedObject private var detection: ExternalAISoundDescriptionSession.Detection
    @Environment(\.subtitleBulkTextEdit) private var subtitleBulkTextEdit
    @Environment(\.soundEventAudioSource) private var soundEventAudioSource
    @Environment(\.appUILocalization) private var appUILocalization
    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings

    init(
        session: ExternalAISoundDescriptionSession,
        document: ExternalAISoundDescriptionSession.Document,
        hasStoredKey: Bool
    ) {
        self.session = session
        self.document = document
        self.hasStoredKey = hasStoredKey
        _coordinator = ObservedObject(wrappedValue: session.coordinator)
        _detection = ObservedObject(wrappedValue: session.detection)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: EditorSettingsPopupView.Metrics.rowSpacing) {
            SettingsPopupSectionLabel(title: text(AppUIStrings.settingsAISoundTitle))
            SettingsPopupCard {
                VStack(alignment: .leading, spacing: TaptionPopupMetrics.rowSpacing) {
                    message(AppUIStrings.settingsAISoundDetail)
                    stateContent
                }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("section.settings.ai.sound")
        .onAppear(perform: refreshDocument)
        .onChange(of: document.revision) { _, _ in refreshDocument() }
        .onChange(of: document.projectID) { _, _ in refreshDocument() }
        .onDisappear {
            if case .running = coordinator.state { coordinator.cancel() }
            session.cancelDetection()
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
                message(AppUIStrings.settingsAISoundRunningTemplate, [completed, total])
                Spacer(minLength: 0)
                button(AppUIStrings.commonCancelTitle, id: "cancel", action: coordinator.cancel)
            }
        case .proposalReady(let proposal):
            proposalContent(proposal)
        case .applied(let count):
            message(AppUIStrings.settingsAISoundAppliedTemplate, [count])
            prepareRow
        case .failed(let failure):
            message(failure.settingsMessageSource, isError: true)
            prepareRow
        case .stale:
            message(AppUIStrings.settingsAIPolishStaleMessage, isError: true)
            prepareRow
        case .cancelled:
            message(AppUIStrings.settingsAISoundCancelledMessage)
            prepareRow
        }
    }

    /// Step 1 on the device, then step 2 once sounds sit next to subtitles.
    @ViewBuilder
    private var prepareRow: some View {
        switch detection.state {
        case .detecting:
            HStack(spacing: TaptionPopupMetrics.rowSpacing) {
                ProgressView().accessibilityHidden(true)
                message(AppUIStrings.settingsAISoundFindingMessage)
                Spacer(minLength: 0)
                button(AppUIStrings.commonCancelTitle, id: "find_cancel", action: session.cancelDetection)
            }
        case .found(let events, _):
            if let snapshot = session.snapshot {
                if snapshot.items.isEmpty {
                    message(AppUIStrings.settingsAISoundNoneFoundMessage)
                    findRow
                } else {
                    message(AppUIStrings.settingsAISoundFoundTemplate, [events.count, snapshot.items.count])
                    let isEnabled = hasStoredKey && subtitleBulkTextEdit.isAvailable
                    HStack(spacing: TaptionPopupMetrics.rowSpacing) {
                        button(AppUIStrings.settingsAIPolishPrepareTitle, id: "prepare") {
                            refreshDocument()
                            coordinator.prepare()
                        }
                        .disabled(!isEnabled)
                        .taptionDisabledAppearance(!isEnabled)
                        Spacer(minLength: 0)
                    }
                }
            } else {
                findRow
            }
        case .failed:
            message(AppUIStrings.settingsAISoundFailedMessage, isError: true)
            findRow
        case .idle:
            findRow
        }
    }

    private var findRow: some View {
        let isEnabled = soundEventAudioSource.asset() != nil
        return button(AppUIStrings.settingsAISoundFindTitle, id: "find") {
            refreshDocument()
            session.findSounds()
        }
        .disabled(!isEnabled)
        .taptionDisabledAppearance(!isEnabled)
    }

    @ViewBuilder
    private func proposalContent(_ proposal: ExternalAISoundDescriptionSession.Coordinator.Proposal) -> some View {
        if proposal.stoppedBy != nil {
            message(
                AppUIStrings.settingsAIPolishPartialTemplate,
                [proposal.completedChunks, proposal.totalChunks]
            )
        }
        if proposal.changes.isEmpty {
            message(AppUIStrings.settingsAISoundNoChangesMessage)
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

    private func changeRow(_ change: ExternalAISoundDescriptionChange) -> some View {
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
                    Text(verbatim: change.after)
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
        .accessibilityIdentifier("row.settings.ai.sound.change")
    }

    private func refreshDocument() {
        var current = document
        current.bulkEdit = subtitleBulkTextEdit
        current.audio = soundEventAudioSource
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
            accessibilityID: "button.settings.ai.sound.\(id)",
            isProminent: isProminent,
            action: action
        )
    }
}
