import SwiftUI

// SwiftUI editor for the versioned Word Correction Note.
struct WordCorrectionNoteEditorView: View {
    @Environment(\.appUILocalization) private var appUILocalization
    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings
    @ObservedObject private var model: WordCorrectionNoteEditorViewModel
    @State private var newFrom = ""
    @State private var newTo = ""
    @State private var newMatch: WordCorrectionRule.Match = .word

    init(model: WordCorrectionNoteEditorViewModel) {
        self.model = model
    }

    var body: some View {
        let _ = logKeyboardLifecycleFunction()
        List {
            Section(appUILocalization.text("Automatic Application")) {
                Toggle(
                    appUILocalization.text("Apply enabled rules after Auto Caption"),
                    isOn: Binding(
                        get: { model.autoApplyAfterRecognition },
                        set: model.setAutoApplyAfterRecognition
                    )
                )
                .toggleStyle(.taptionStandard)
                .accessibilityIdentifier("toggle.word_correction.auto_apply")
                Text(appUILocalization.text("This changes subtitle text only after recognition completes. Timing and frame boundaries are never changed."))
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }

            if !model.suggestions.isEmpty {
                Section(appUILocalization.text("Suggested Rules")) {
                    ForEach(model.suggestions) { rule in
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(appUILocalization.text("Add rule?"))
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                Text("\(rule.from) → \(rule.to)")
                            }
                            Spacer()
                            Button(appUILocalization.text("Dismiss")) { model.dismissSuggestion(rule) }
                                .buttonStyle(.borderless)
                            Button(appUILocalization.text("Add")) { model.acceptSuggestion(rule) }
                                .buttonStyle(.borderedProminent)
                        }
                    }
                }
            }

            Section(appUILocalization.text("New Correction Rule")) {
                TextField(appUILocalization.text("Recognized or incorrect text"), text: $newFrom)
                TextField(appUILocalization.text("Preferred text"), text: $newTo)
                Picker(appUILocalization.text("Match"), selection: $newMatch) {
                    Text(appUILocalization.text("Whole Word")).tag(WordCorrectionRule.Match.word)
                    Text(appUILocalization.text("Exact")).tag(WordCorrectionRule.Match.exact)
                    Text(appUILocalization.text("Contains")).tag(WordCorrectionRule.Match.contains)
                }
                Button(appUILocalization.text("Add")) {
                    model.addRule(from: newFrom, to: newTo, match: newMatch)
                    newFrom = ""; newTo = ""
                }
                .disabled(newFrom.trimmingCharacters(in: .whitespaces).isEmpty)
            }

            Section(appUILocalization.text("Rules (\(model.rules.count))")) {
                ForEach(model.rules) { rule in
                    HStack {
                        VStack(alignment: .leading) {
                            Text(
                                "\(rule.from) → \(rule.to.isEmpty ? appUILocalization.text("(Delete)") : rule.to)"
                            )
                            Text(appUILocalization.text(Self.matchLabel(rule.match)) + (rule.scopeLanguage.map { " · \($0.uppercased())" } ?? ""))
                                .font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer()
                        Toggle("", isOn: Binding(
                            get: { rule.enabled },
                            set: { model.setEnabled($0, ruleID: rule.id) }
                        ))
                        .labelsHidden()
                        .toggleStyle(.taptionStandard)
                    }
                }
                .onDelete(perform: model.deleteRules)
            }

            if let message = model.lastMessage {
                Section { Text(appUILocalization.text(message)).font(.footnote).foregroundStyle(.secondary) }
            }
        }
        .scrollContentBackground(.hidden)
        .background(editorInterfaceSettings.palette.popupBackground)
        .tint(editorInterfaceSettings.palette.accentPrimary)
        .navigationTitle(appUILocalization.text("Word Correction Note"))
        .navigationBarTitleDisplayMode(.inline)
        .accessibilityIdentifier("screen.word_correction_note")
    }

    private static func matchLabel(_ match: WordCorrectionRule.Match) -> String {
        switch match {
        case .word: return "Whole Word"
        case .exact: return "Exact"
        case .contains: return "Contains"
        }
    }
}
