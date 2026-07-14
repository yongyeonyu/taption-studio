import SwiftUI

// SwiftUI scaffold for the 단어교정노트 editor (build-unverified on this analysis
// branch — Dex compiles/gates on merge). Logic is in the view model; import/
// export document plumbing (file picker / share sheet) is a merge-time hook.
public struct WordCorrectionNoteEditorView: View {
    @ObservedObject private var model: WordCorrectionNoteEditorViewModel
    @State private var newFrom = ""
    @State private var newTo = ""
    @State private var newMatch: WordCorrectionRule.Match = .word

    public init(model: WordCorrectionNoteEditorViewModel) {
        self.model = model
    }

    public var body: some View {
        List {
            Section("새 교정 규칙") {
                TextField("들은/틀린 표기", text: $newFrom)
                TextField("올바른 표기", text: $newTo)
                Picker("일치", selection: $newMatch) {
                    Text("단어").tag(WordCorrectionRule.Match.word)
                    Text("정확히").tag(WordCorrectionRule.Match.exact)
                    Text("포함").tag(WordCorrectionRule.Match.contains)
                }
                Button("추가") {
                    model.addRule(from: newFrom, to: newTo, match: newMatch)
                    newFrom = ""; newTo = ""
                }
                .disabled(newFrom.trimmingCharacters(in: .whitespaces).isEmpty)
            }

            Section("규칙 (\(model.rules.count))") {
                ForEach(model.rules) { rule in
                    HStack {
                        VStack(alignment: .leading) {
                            Text("\(rule.from) → \(rule.to.isEmpty ? "(삭제)" : rule.to)")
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
        .navigationTitle("단어교정노트")
    }

    private static func matchLabel(_ match: WordCorrectionRule.Match) -> String {
        switch match {
        case .word: return "단어"
        case .exact: return "정확히"
        case .contains: return "포함"
        }
    }
}
