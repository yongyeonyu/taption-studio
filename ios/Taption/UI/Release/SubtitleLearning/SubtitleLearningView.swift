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
            VStack(alignment: .leading, spacing: 10) {
                Button(action: onEditCorrectionNote) {
                    HStack {
                        VStack(alignment: .leading, spacing: 3) {
                            Text(appUILocalization.text("Word Correction Note"))
                                .font(.system(
                                    size: TaptionTypographyMetrics.panelTitleFontSize,
                                    weight: .semibold
                                ))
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
                    .padding(12)
                    .background(editorInterfaceSettings.palette.chromeWash(0.035))
                    .clipShape(
                        RoundedRectangle(
                            cornerRadius: TaptionDesignMetrics.cardCornerRadius,
                            style: .continuous
                        )
                    )
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("button.subtitle_learning.correction_note")

                Text(appUILocalization.text("Subtitle Learning by Language"))
                    .font(.system(
                        size: TaptionTypographyMetrics.panelTitleFontSize,
                        weight: .semibold
                    ))
                    .foregroundStyle(editorInterfaceSettings.palette.primaryText)

                ForEach(model.statuses) { status in
                    languageRow(status)
                        .disabled(model.isTraining(status.language))
                }

                if let message = model.lastMessage {
                    Text(appUILocalization.text(message))
                        .font(.system(
                            size: TaptionTypographyMetrics.metadataFontSize,
                            weight: .regular
                        ))
                        .foregroundStyle(editorInterfaceSettings.palette.mutedText)
                        .padding(10)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(editorInterfaceSettings.palette.chromeWash(0.025))
                        .clipShape(
                            RoundedRectangle(
                                cornerRadius: TaptionDesignMetrics.cardCornerRadius,
                                style: .continuous
                            )
                        )
                }
            }
            .padding(.vertical, 2)
        }
        .background(
            editorInterfaceSettings.palette.scrollSurface(replacingDark: Color.clear)
        )
        .accessibilityIdentifier("screen.subtitle_learning")
        .onAppear { model.observeSourceRevision(sourceRevision) }
        .onChange(of: sourceRevision) { _, revision in
            model.observeSourceRevision(revision)
        }
    }

    @ViewBuilder
    private func languageRow(_ status: SubtitleLearningLanguageStatus) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(status.language.uppercased()).font(.headline)
                Spacer()
                Button(appUILocalization.text("Train")) {
                    model.observeSourceRevision(sourceRevision)
                    model.trainLora(
                        language: status.language,
                        from: captionsForTraining(status.language),
                        expectedSourceRevision: sourceRevision
                    )
                }
                .buttonStyle(.borderedProminent)
                .accessibilityIdentifier("button.subtitle_learning.train.\(status.language)")
            }
            kindRow(
                title: appUILocalization.text("Segmentation (LoRA)"),
                resolved: status.resolvedLora,
                customTrained: status.customLoraTrained,
                customActive: status.customLoraActive,
                canDisableBuiltin: status.canDisableBuiltinLora,
                useBuiltin: status.useBuiltinLora,
                setCustomEnabled: { model.setCustomEnabled($0, language: status.language, kind: .lora) },
                setUseBuiltin: { model.setUseBuiltin($0, language: status.language, kind: .lora) }
            )
            kindRow(
                title: appUILocalization.text("Timing (DL)"),
                resolved: status.resolvedDL,
                customTrained: status.customDLTrained,
                customActive: status.customDLActive,
                canDisableBuiltin: status.canDisableBuiltinDL,
                useBuiltin: status.useBuiltinDL,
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
        .padding(12)
        .background(editorInterfaceSettings.palette.chromeWash(0.035))
        .clipShape(
            RoundedRectangle(
                cornerRadius: TaptionDesignMetrics.cardCornerRadius,
                style: .continuous
            )
        )
    }

    @ViewBuilder
    private func kindRow(
        title: String,
        resolved: ResolvedPolicySource,
        customTrained: Bool,
        customActive: Bool,
        canDisableBuiltin: Bool,
        useBuiltin: Bool,
        setCustomEnabled: @escaping (Bool) -> Void,
        setUseBuiltin: @escaping (Bool) -> Void
    ) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack {
                Text(title).font(.subheadline)
                Spacer()
                Text(appUILocalization.text(Self.sourceLabel(resolved)))
                    .font(.caption)
                    .foregroundStyle(editorInterfaceSettings.palette.mutedText)
            }
            if customTrained {
                Toggle(
                    appUILocalization.text("Use My Training"),
                    isOn: Binding(get: { customActive }, set: setCustomEnabled)
                )
                .toggleStyle(.taptionStandard)
                .font(.caption)
            }
            if canDisableBuiltin {
                Toggle(
                    appUILocalization.text("Use Built-in Policy"),
                    isOn: Binding(get: { useBuiltin }, set: setUseBuiltin)
                )
                .toggleStyle(.taptionStandard)
                .font(.caption)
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
