import SwiftUI

// SwiftUI scaffold for the 자막학습 menu (build-unverified on this analysis
// branch — Dex compiles/gates on merge). Structure and bindings are real; the
// logic lives in SubtitleLearningViewModel + the pure status model. Wiring the
// train action to the current document's captions is a merge-time hook.
public struct SubtitleLearningView: View {
    @ObservedObject private var model: SubtitleLearningViewModel
    /// Supplies the current document's captions for a given language when the
    /// user taps train (injected by the host so this view stays document-free).
    private let captionsForTraining: (String) -> [SubtitleSegment]
    private let onEditCorrectionNote: () -> Void

    public init(
        model: SubtitleLearningViewModel,
        captionsForTraining: @escaping (String) -> [SubtitleSegment],
        onEditCorrectionNote: @escaping () -> Void
    ) {
        self.model = model
        self.captionsForTraining = captionsForTraining
        self.onEditCorrectionNote = onEditCorrectionNote
    }

    public var body: some View {
        List {
            Section("단어교정노트") {
                Button(action: onEditCorrectionNote) {
                    HStack {
                        Text("교정 규칙")
                        Spacer()
                        Text("\(model.correctionRuleCount)개").foregroundStyle(.secondary)
                    }
                }
            }

            Section("자막학습 (언어별)") {
                ForEach(model.statuses) { status in
                    languageRow(status)
                }
            }

            if let message = model.lastMessage {
                Section { Text(message).font(.footnote).foregroundStyle(.secondary) }
            }
        }
        .navigationTitle("자막학습")
    }

    @ViewBuilder
    private func languageRow(_ status: SubtitleLearningLanguageStatus) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(status.language.uppercased()).font(.headline)
                Spacer()
                Button("학습") {
                    model.trainLora(language: status.language, from: captionsForTraining(status.language))
                }
                .buttonStyle(.borderedProminent)
            }
            kindRow(
                title: "분할 (LoRA)",
                resolved: status.resolvedLora,
                customTrained: status.customLoraTrained,
                customActive: status.customLoraActive,
                canDisableBuiltin: status.canDisableBuiltinLora,
                useBuiltin: status.useBuiltinLora,
                setCustomEnabled: { model.setCustomEnabled($0, language: status.language, kind: .lora) },
                setUseBuiltin: { model.setUseBuiltin($0, language: status.language, kind: .lora) }
            )
            kindRow(
                title: "타이밍 (DL)",
                resolved: status.resolvedDL,
                customTrained: status.customDLTrained,
                customActive: status.customDLActive,
                canDisableBuiltin: status.canDisableBuiltinDL,
                useBuiltin: status.useBuiltinDL,
                setCustomEnabled: { model.setCustomEnabled($0, language: status.language, kind: .dl) },
                setUseBuiltin: { model.setUseBuiltin($0, language: status.language, kind: .dl) }
            )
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
                Toggle("내 학습 사용", isOn: Binding(get: { customActive }, set: setCustomEnabled))
                    .font(.caption)
            }
            if canDisableBuiltin {
                Toggle("기본 제공 사용", isOn: Binding(get: { useBuiltin }, set: setUseBuiltin))
                    .font(.caption)
            }
        }
    }

    private static func sourceLabel(_ source: ResolvedPolicySource) -> String {
        switch source {
        case .custom: return "내 학습"
        case .builtin: return "기본 제공"
        case .generic: return "일반"
        }
    }
}
