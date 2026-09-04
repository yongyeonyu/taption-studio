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
        VStack(alignment: .leading, spacing: TaptionPopupMetrics.sectionSpacing) {
                SettingsPopupSectionLabel(
                    title: appUILocalization.text("Automatic Application")
                )
                SettingsPopupCard {
                    HStack(alignment: .center, spacing: TaptionDesignMetrics.compactSpacing) {
                        VStack(alignment: .leading, spacing: TaptionDesignMetrics.compactSpacing) {
                            Text(appUILocalization.text("Apply enabled rules after Auto Caption"))
                                .font(.system(
                                    size: TaptionTypographyMetrics.bodyFontSize,
                                    weight: .semibold
                                ))
                                .foregroundStyle(editorInterfaceSettings.palette.primaryText)
                            Text(appUILocalization.text("This changes subtitle text only after recognition completes. Timing and frame boundaries are never changed."))
                                .font(.system(
                                    size: TaptionTypographyMetrics.metadataFontSize,
                                    weight: .regular
                                ))
                                .foregroundStyle(editorInterfaceSettings.palette.mutedText)
                        }
                        Spacer(minLength: TaptionDesignMetrics.compactSpacing)
                        SettingsPopupToggleControl(
                            title: appUILocalization.text("Apply enabled rules after Auto Caption"),
                            detail: appUILocalization.text("This changes subtitle text only after recognition completes. Timing and frame boundaries are never changed."),
                            isOn: model.autoApplyAfterRecognition,
                            isEnabled: true,
                            accessibilityID: "toggle.word_correction.auto_apply"
                        ) {
                            model.setAutoApplyAfterRecognition(!model.autoApplyAfterRecognition)
                        }
                    }
                }

                if !model.suggestions.isEmpty {
                    SettingsPopupSectionLabel(
                        title: appUILocalization.text("Suggested Rules")
                    )
                    ForEach(model.suggestions) { rule in
                        SettingsPopupCard {
                            VStack(alignment: .leading, spacing: TaptionDesignMetrics.compactSpacing) {
                                Text(appUILocalization.text("Add rule?"))
                                    .font(.system(
                                        size: TaptionTypographyMetrics.metadataFontSize,
                                        weight: .regular
                                    ))
                                    .foregroundStyle(editorInterfaceSettings.palette.mutedText)
                                Text("\(rule.from) → \(rule.to)")
                                    .foregroundStyle(editorInterfaceSettings.palette.primaryText)
                                HStack(spacing: TaptionDesignMetrics.compactSpacing) {
                                    Spacer(minLength: 0)
                                    SettingsPopupFooterActionButton(
                                        title: appUILocalization.text("Dismiss"),
                                        accessibilityID: "button.word_correction.suggestion.dismiss.\(rule.id)",
                                        isProminent: false
                                    ) {
                                        model.dismissSuggestion(rule)
                                    }
                                    SettingsPopupFooterActionButton(
                                        title: appUILocalization.text("Add"),
                                        accessibilityID: "button.word_correction.suggestion.add.\(rule.id)",
                                        isProminent: true
                                    ) {
                                        model.acceptSuggestion(rule)
                                    }
                                }
                            }
                        }
                    }
                }

                SettingsPopupSectionLabel(
                    title: appUILocalization.text("New Correction Rule")
                )
                SettingsPopupCard {
                    VStack(alignment: .leading, spacing: TaptionDesignMetrics.compactSpacing) {
                        TextField(
                            appUILocalization.text("Recognized or incorrect text"),
                            text: $newFrom
                        )
                        .padding(.horizontal, TaptionDesignMetrics.compactSpacing)
                        .font(.system(size: TaptionTypographyMetrics.bodyFontSize))
                        .foregroundStyle(editorInterfaceSettings.palette.primaryText)
                        .settingsPopupValueChrome()
                        .accessibilityIdentifier("field.word_correction.from")

                        TextField(
                            appUILocalization.text("Preferred text"),
                            text: $newTo
                        )
                        .padding(.horizontal, TaptionDesignMetrics.compactSpacing)
                        .font(.system(size: TaptionTypographyMetrics.bodyFontSize))
                        .foregroundStyle(editorInterfaceSettings.palette.primaryText)
                        .settingsPopupValueChrome()
                        .accessibilityIdentifier("field.word_correction.to")

                        Picker(appUILocalization.text("Match"), selection: $newMatch) {
                            Text(appUILocalization.text("Whole Word")).tag(WordCorrectionRule.Match.word)
                            Text(appUILocalization.text("Exact")).tag(WordCorrectionRule.Match.exact)
                            Text(appUILocalization.text("Contains")).tag(WordCorrectionRule.Match.contains)
                        }
                        .pickerStyle(.menu)
                        .font(.system(size: TaptionTypographyMetrics.bodyFontSize))
                        .foregroundStyle(editorInterfaceSettings.palette.primaryText)
                        .settingsPopupValueChrome()
                        .accessibilityIdentifier("picker.word_correction.match")

                        SettingsPopupFooterActionButton(
                            title: appUILocalization.text("Add"),
                            accessibilityID: "button.word_correction.add",
                            isProminent: true
                        ) {
                            if model.addRule(from: newFrom, to: newTo, match: newMatch) {
                                newFrom = ""
                                newTo = ""
                            }
                        }
                        .disabled(
                            newFrom.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                        )
                    }
                }

                SettingsPopupSectionLabel(
                    title: appUILocalization.text("Rules (\(model.rules.count))")
                )
                ForEach(model.rules) { rule in
                    SettingsPopupCard {
                        VStack(alignment: .leading, spacing: TaptionDesignMetrics.compactSpacing) {
                            Text(
                                "\(rule.from) → \(rule.to.isEmpty ? appUILocalization.text("(Delete)") : rule.to)"
                            )
                            .font(.system(
                                size: TaptionTypographyMetrics.bodyFontSize,
                                weight: .medium
                            ))
                            .foregroundStyle(editorInterfaceSettings.palette.primaryText)
                            Text(appUILocalization.text(Self.matchLabel(rule.match)) + (rule.scopeLanguage.map { " · \($0.uppercased())" } ?? ""))
                                .font(.system(
                                    size: TaptionTypographyMetrics.metadataFontSize,
                                    weight: .regular
                                ))
                                .foregroundStyle(editorInterfaceSettings.palette.mutedText)
                            HStack(spacing: TaptionDesignMetrics.compactSpacing) {
                                Spacer(minLength: 0)
                                SettingsPopupToggleControl(
                                    title: "\(rule.from) → \(rule.to)",
                                    detail: nil,
                                    isOn: rule.enabled,
                                    isEnabled: true,
                                    accessibilityID: "toggle.word_correction.rule.\(rule.id)"
                                ) {
                                    model.setEnabled(!rule.enabled, ruleID: rule.id)
                                }
                                SettingsPopupFooterActionButton(
                                    title: appUILocalization.text(AppUIStrings.segmentSelectionActionDeleteTitle),
                                    accessibilityID: "button.word_correction.delete.\(rule.id)",
                                    isProminent: false
                                ) {
                                    guard let currentIndex = model.rules.firstIndex(where: { $0.id == rule.id }) else {
                                        return
                                    }
                                    model.deleteRules(at: IndexSet(integer: currentIndex))
                                }
                            }
                        }
                    }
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
        .tint(editorInterfaceSettings.palette.accentPrimary)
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
