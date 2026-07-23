import SwiftUI

// SwiftUI surface for the Subtitle Learning menu. Logic lives in
// SubtitleLearningViewModel + the pure status model.
struct SubtitleLearningView: View {
    @Environment(\.appUILocalization) private var appUILocalization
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
        List {
            Section(appUILocalization.text("Word Correction Note")) {
                Button(action: onEditCorrectionNote) {
                    HStack {
                        Text(appUILocalization.text("Correction Rules"))
                        Spacer()
                        Text("\(model.correctionRuleCount)").foregroundStyle(.secondary)
                    }
                }
                .accessibilityIdentifier("button.subtitle_learning.correction_note")
            }

            Section(appUILocalization.text("Subtitle Learning by Language")) {
                ForEach(model.statuses) { status in
                    languageRow(status)
                        .disabled(model.isTraining(status.language))
                }
            }

            if let message = model.lastMessage {
                Section { Text(appUILocalization.text(message)).font(.footnote).foregroundStyle(.secondary) }
            }
        }
        .navigationTitle(appUILocalization.text("Subtitle Learning"))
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
            .font(.footnote)
            .foregroundStyle(.secondary)
        }
        .padding(.vertical, 4)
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
                Text(Self.sourceLabel(resolved)).font(.caption).foregroundStyle(.secondary)
            }
            if customTrained {
                Toggle("Use My Training", isOn: Binding(get: { customActive }, set: setCustomEnabled))
                    .font(.caption)
            }
            if canDisableBuiltin {
                Toggle("Use Built-in Policy", isOn: Binding(get: { useBuiltin }, set: setUseBuiltin))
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
