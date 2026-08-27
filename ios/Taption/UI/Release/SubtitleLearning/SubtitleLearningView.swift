import SwiftUI

// SwiftUI surface for the Subtitle Learning menu. Logic lives in
// SubtitleLearningViewModel + the pure status model.
struct SubtitleLearningView: View {
    @Environment(\.appUILocalization) private var appUILocalization
    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings
    @ObservedObject private var model: SubtitleLearningViewModel
    /// Supplies the current document's captions for a given language when the
    /// user taps train (injected by the host so this view stays document-free).
    private let captionsForTraining: (String) -> [SubtitleSegment]
    private let onEditCorrectionNote: () -> Void
    private let sourceRevision: Int

    init(
        model: SubtitleLearningViewModel,
        captionsForTraining: @escaping (String) -> [SubtitleSegment],
        sourceRevision: Int,
        onEditCorrectionNote: @escaping () -> Void
    ) {
        self.model = model
        self.captionsForTraining = captionsForTraining
        self.sourceRevision = sourceRevision
        self.onEditCorrectionNote = onEditCorrectionNote
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: TaptionDesignMetrics.standardSpacing) {
                Button(action: onEditCorrectionNote) {
                    SettingsPopupCard {
                        HStack {
                            VStack(alignment: .leading, spacing: TaptionDesignMetrics.compactSpacing) {
                                SettingsPopupSectionLabel(
                                    title: appUILocalization.text("Word Correction Note")
                                )
                                Text(appUILocalization.text("Correction Rules"))
                                    .font(.system(
                                        size: TaptionTypographyMetrics.metadataFontSize,
                                        weight: .regular
                                    ))
                                    .foregroundStyle(editorInterfaceSettings.palette.mutedText)
                            }
                            Spacer()
                            Text("\(model.correctionRuleCount)")
                                .font(.system(
                                    size: TaptionTypographyMetrics.metadataFontSize,
                                    weight: .semibold
                                ))
                                .foregroundStyle(editorInterfaceSettings.palette.mutedText)
                            Image(systemName: "chevron.right")
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(editorInterfaceSettings.palette.mutedText)
                        }
                        .foregroundStyle(editorInterfaceSettings.palette.primaryText)
                    }
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("button.subtitle_learning.correction_note")

                SettingsPopupSectionLabel(
                    title: appUILocalization.text("Subtitle Learning by Language")
                )

                ForEach(model.statuses) { status in
                    languageRow(status)
                        .disabled(model.isTraining(status.language))
                }

                if let message = model.lastMessage {
                    SettingsPopupCard {
                        Text(appUILocalization.text(message))
                            .font(.system(
                                size: TaptionTypographyMetrics.metadataFontSize,
                                weight: .regular
                            ))
                            .foregroundStyle(editorInterfaceSettings.palette.mutedText)
                    }
                }
            }
            .padding(.vertical, 2)
        }
        .background(
            editorInterfaceSettings.palette.cardBackground
        )
        .accessibilityIdentifier("screen.subtitle_learning")
        .onAppear { model.observeSourceRevision(sourceRevision) }
        .onChange(of: sourceRevision) { _, revision in
            model.observeSourceRevision(revision)
        }
    }

    @ViewBuilder
    private func languageRow(_ status: SubtitleLearningLanguageStatus) -> some View {
        SettingsPopupCard {
            VStack(alignment: .leading, spacing: TaptionDesignMetrics.compactSpacing) {
                HStack {
                    SettingsPopupSectionLabel(title: status.language.uppercased())
                    Spacer()
                    SettingsPopupFooterActionButton(
                        title: appUILocalization.text("Train"),
                        accessibilityID: "button.subtitle_learning.train.\(status.language)",
                        isProminent: true
                    ) {
                        model.observeSourceRevision(sourceRevision)
                        model.trainLora(
                            language: status.language,
                            from: captionsForTraining(status.language),
                            expectedSourceRevision: sourceRevision
                        )
                    }
                }
                kindRow(
                    title: appUILocalization.text("Segmentation (LoRA)"),
                    accessibilityID: "\(status.language).lora",
                    resolved: status.resolvedLora,
                    customTrained: status.customLoraTrained,
                    customActive: status.customLoraActive,
                    canDisableBuiltin: status.canDisableBuiltinLora,
                    useBuiltin: status.useBuiltinLora,
                    isEnabled: !model.isTraining(status.language),
                    setCustomEnabled: { model.setCustomEnabled($0, language: status.language, kind: .lora) },
                    setUseBuiltin: { model.setUseBuiltin($0, language: status.language, kind: .lora) }
                )
                kindRow(
                    title: appUILocalization.text("Timing (DL)"),
                    accessibilityID: "\(status.language).dl",
                    resolved: status.resolvedDL,
                    customTrained: status.customDLTrained,
                    customActive: status.customDLActive,
                    canDisableBuiltin: status.canDisableBuiltinDL,
                    useBuiltin: status.useBuiltinDL,
                    isEnabled: !model.isTraining(status.language),
                    setCustomEnabled: { model.setCustomEnabled($0, language: status.language, kind: .dl) },
                    setUseBuiltin: { model.setUseBuiltin($0, language: status.language, kind: .dl) }
                )
                Text(
                    LearningGuidance.explain(
                        targets: captionsForTraining(status.language).learningTimedTexts
                    ).detail
                )
                .font(.system(
                    size: TaptionTypographyMetrics.metadataFontSize,
                    weight: .regular
                ))
                .foregroundStyle(editorInterfaceSettings.palette.mutedText)
            }
        }
    }

    @ViewBuilder
    private func kindRow(
        title: String,
        accessibilityID: String,
        resolved: ResolvedPolicySource,
        customTrained: Bool,
        customActive: Bool,
        canDisableBuiltin: Bool,
        useBuiltin: Bool,
        isEnabled: Bool,
        setCustomEnabled: @escaping (Bool) -> Void,
        setUseBuiltin: @escaping (Bool) -> Void
    ) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack {
                SettingsPopupSectionLabel(title: title)
                Spacer()
                Text(appUILocalization.text(Self.sourceLabel(resolved)))
                    .font(.caption)
                    .foregroundStyle(editorInterfaceSettings.palette.mutedText)
            }
            if customTrained {
                SettingsPopupToggleControl(
                    title: appUILocalization.text("Use My Training"),
                    detail: nil,
                    isOn: customActive,
                    isEnabled: isEnabled,
                    accessibilityID: "toggle.subtitle_learning.custom.\(accessibilityID)"
                ) {
                    setCustomEnabled(!customActive)
                }
                .frame(maxWidth: .infinity, alignment: .trailing)
            }
            if canDisableBuiltin {
                SettingsPopupToggleControl(
                    title: appUILocalization.text("Use Built-in Policy"),
                    detail: nil,
                    isOn: useBuiltin,
                    isEnabled: isEnabled,
                    accessibilityID: "toggle.subtitle_learning.builtin.\(accessibilityID)"
                ) {
                    setUseBuiltin(!useBuiltin)
                }
                .frame(maxWidth: .infinity, alignment: .trailing)
            }
        }
    }

    private static func sourceLabel(_ source: ResolvedPolicySource) -> String {
        switch source {
        case .custom: return "My Training"
        case .builtin: return "Built-in"
        case .generic: return "Generic"
        }
    }
}
