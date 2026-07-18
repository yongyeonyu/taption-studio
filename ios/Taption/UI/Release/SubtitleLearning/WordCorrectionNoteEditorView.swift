import SwiftUI

// SwiftUI editor for the versioned Word Correction Note.
struct WordCorrectionNoteEditorView: View {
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
            Section("Automatic Application") {
                Toggle(
                    "Apply enabled rules after Auto Caption",
                    isOn: Binding(
                        get: { model.autoApplyAfterRecognition },
                        set: model.setAutoApplyAfterRecognition
                    )
                )
                .accessibilityIdentifier("toggle.word_correction.auto_apply")
                Text("This changes subtitle text only after recognition completes. Timing and frame boundaries are never changed.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }

            if !model.suggestions.isEmpty {
                Section("Suggested Rules") {
                    ForEach(model.suggestions) { rule in
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Add rule?")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                Text("\(rule.from) → \(rule.to)")
                            }
                            Spacer()
                            Button("Dismiss") { model.dismissSuggestion(rule) }
                                .buttonStyle(.borderless)
                            Button("Add") { model.acceptSuggestion(rule) }
                                .buttonStyle(.borderedProminent)
                        }
                    }
                }
            }

            Section("New Correction Rule") {
                TextField("Recognized or incorrect text", text: $newFrom)
                TextField("Preferred text", text: $newTo)
                Picker("Match", selection: $newMatch) {
                    Text("Whole Word").tag(WordCorrectionRule.Match.word)
                    Text("Exact").tag(WordCorrectionRule.Match.exact)
                    Text("Contains").tag(WordCorrectionRule.Match.contains)
                }
                Button("Add") {
                    model.addRule(from: newFrom, to: newTo, match: newMatch)
                    newFrom = ""; newTo = ""
                }
                .disabled(newFrom.trimmingCharacters(in: .whitespaces).isEmpty)
            }

            Section("Rules (\(model.rules.count))") {
                ForEach(model.rules) { rule in
                    HStack {
                        VStack(alignment: .leading) {
                            Text("\(rule.from) → \(rule.to.isEmpty ? "(Delete)" : rule.to)")
                            Text(Self.matchLabel(rule.match) + (rule.scopeLanguage.map { " · \($0.uppercased())" } ?? ""))
                                .font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer()
                        Toggle("", isOn: Binding(
                            get: { rule.enabled },
                            set: { model.setEnabled($0, ruleID: rule.id) }
                        )).labelsHidden()
                    }
                }
                .onDelete(perform: model.deleteRules)
            }

            if let message = model.lastMessage {
                Section { Text(message).font(.footnote).foregroundStyle(.secondary) }
            }
        }
        .navigationTitle("Word Correction Note")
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
