import SwiftUI
import UniformTypeIdentifiers

// SwiftUI editor for the versioned Word Correction Note.
struct WordCorrectionNoteEditorView: View {
    @Environment(\.appUILocalization) private var appUILocalization
    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings
    @ObservedObject private var model: WordCorrectionNoteEditorViewModel
    @State private var newFrom = ""
    @State private var newTo = ""
    @State private var isGlossaryImporterPresented = false
    @State private var isGlossaryExporterPresented = false
    @State private var glossaryExport: WordCorrectionGlossary.Export?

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
                    HStack(alignment: .center) {
                        SettingsPopupSectionLabel(
                            title: appUILocalization.text("Suggested Rules")
                        )
                        Spacer(minLength: TaptionDesignMetrics.compactSpacing)
                        SettingsPopupFooterActionButton(
                            title: appUILocalization.text("Dismiss All"),
                            accessibilityID: "button.word_correction.suggestion.dismiss_all",
                            isProminent: false
                        ) {
                            model.dismissAllSuggestions()
                        }
                    }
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
                    ViewThatFits(in: .horizontal) {
                        HStack(spacing: TaptionDesignMetrics.compactSpacing) {
                            fromField
                            toField
                            addRuleButton
                        }
                        VStack(alignment: .leading, spacing: TaptionDesignMetrics.compactSpacing) {
                            fromField
                            HStack(spacing: TaptionDesignMetrics.compactSpacing) {
                                toField
                                addRuleButton
                            }
                        }
                    }
                }

                glossarySection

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
                            Text(ruleMetadata(rule))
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
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("screen.word_correction_note")
    }

    // MARK: - Glossary import / export (CMP-008)

    private func glossaryText(_ key: String, _ source: String, _ replacements: [String: String] = [:]) -> String {
        replacements.reduce(appUILocalization.text(key: "cmp.c.glossary.\(key)", source: source)) {
            $0.replacingOccurrences(of: $1.key, with: $1.value)
        }
    }

    @ViewBuilder
    private var glossarySection: some View {
        SettingsPopupSectionLabel(title: glossaryText("title", "Glossary"))
        SettingsPopupCard {
            VStack(alignment: .leading, spacing: TaptionDesignMetrics.compactSpacing) {
                Text(glossaryText("help", "Import or export a CSV or TXT file with one \"wrong word,preferred word\" pair per line. Imported rules are whole-word rules. Phrases and partial-word rules are not added."))
                    .font(.system(size: TaptionTypographyMetrics.metadataFontSize, weight: .regular))
                    .foregroundStyle(editorInterfaceSettings.palette.mutedText)
                    .fixedSize(horizontal: false, vertical: true)
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: TaptionDesignMetrics.compactSpacing) {
                        importGlossaryButton
                        exportGlossaryButton
                        Spacer(minLength: 0)
                    }
                    VStack(alignment: .leading, spacing: TaptionDesignMetrics.compactSpacing) {
                        importGlossaryButton
                        exportGlossaryButton
                    }
                }
                if let status = model.glossaryStatus {
                    Text(glossaryStatusText(status))
                        .font(.system(size: TaptionTypographyMetrics.metadataFontSize, weight: .regular))
                        .foregroundStyle(editorInterfaceSettings.palette.mutedText)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityIdentifier("label.word_correction.glossary.status")
                }
            }
        }
        .background(
            Color.clear
                .fileImporter(
                    isPresented: $isGlossaryImporterPresented,
                    allowedContentTypes: [.commaSeparatedText, .plainText],
                    allowsMultipleSelection: false
                ) { result in
                    switch result {
                    case .success(let urls):
                        if let url = urls.first { model.beginGlossaryImport(from: url) }
                    case .failure(let error):
                        if (error as? CocoaError)?.code != .userCancelled {
                            model.failGlossaryImport(.unreadable)
                        }
                    }
                }
        )
        .background(
            Color.clear
                .fileExporter(
                    isPresented: $isGlossaryExporterPresented,
                    document: WordCorrectionGlossaryDocument(data: glossaryExport?.data ?? Data()),
                    contentType: .commaSeparatedText,
                    defaultFilename: WordCorrectionGlossary.fileName
                ) { result in
                    defer { glossaryExport = nil }
                    guard let export = glossaryExport else { return }
                    if case .failure(let error) = result, (error as? CocoaError)?.code == .userCancelled {
                        return
                    }
                    model.finishGlossaryExport(export, succeeded: (try? result.get()) != nil)
                }
        )
        if let preview = model.glossaryPreview {
            glossaryPreviewCard(preview)
        }
    }

    private var importGlossaryButton: some View {
        SettingsPopupFooterActionButton(
            title: glossaryText("import", "Import Glossary"),
            accessibilityID: "button.word_correction.glossary.import",
            isProminent: false
        ) {
            model.cancelGlossaryImport()
            isGlossaryImporterPresented = true
        }
        .accessibilityHint(glossaryText("import_hint", "Chooses a CSV or TXT file and shows a preview before anything is added."))
    }

    private var exportGlossaryButton: some View {
        SettingsPopupFooterActionButton(
            title: glossaryText("export", "Export Glossary"),
            accessibilityID: "button.word_correction.glossary.export",
            isProminent: false
        ) {
            guard let export = model.makeGlossaryExport() else { return }
            glossaryExport = export
            isGlossaryExporterPresented = true
        }
        .accessibilityHint(glossaryText("export_hint", "Saves this note's whole-word rules as a CSV file."))
    }

    private func glossaryPreviewCard(_ preview: WordCorrectionGlossary.Preview) -> some View {
        let summary = glossaryText(
            "preview_summary",
            "{added} new, {duplicates} duplicate, {rejected} rejected",
            [
                "{added}": "\(preview.accepted.count)",
                "{duplicates}": "\(preview.duplicates.count)",
                "{rejected}": "\(preview.rejections.count)"
            ]
        )
        return SettingsPopupCard {
            VStack(alignment: .leading, spacing: TaptionDesignMetrics.compactSpacing) {
                Text(glossaryText("preview_title", "Import Preview"))
                    .font(.system(size: TaptionTypographyMetrics.bodyFontSize, weight: .semibold))
                    .foregroundStyle(editorInterfaceSettings.palette.primaryText)
                    .accessibilityAddTraits(.isHeader)
                Text(summary)
                    .font(.system(size: TaptionTypographyMetrics.bodyFontSize, weight: .regular))
                    .foregroundStyle(editorInterfaceSettings.palette.primaryText)
                    .accessibilityIdentifier("label.word_correction.glossary.preview_summary")
                glossaryLines(
                    title: glossaryText("new_rules", "New rules"),
                    lines: preview.accepted.map { "\($0.from) → \($0.to)" }
                )
                glossaryLines(
                    title: glossaryText("duplicates", "Skipped duplicates"),
                    lines: preview.duplicates.map {
                        "\(glossaryLineLabel($0.lineNumber)): \($0.from) → \($0.to)"
                    }
                )
                glossaryLines(
                    title: glossaryText("rejected", "Rejected lines"),
                    lines: preview.rejections.map {
                        "\(glossaryLineLabel($0.lineNumber)): \($0.text) — \(rejectionText($0.reason))"
                    }
                )
                Text(glossaryText("prompt_note", "Speech recognition uses at most 48 terms from this note. Other rules still correct text after recognition."))
                    .font(.system(size: TaptionTypographyMetrics.metadataFontSize, weight: .regular))
                    .foregroundStyle(editorInterfaceSettings.palette.mutedText)
                    .fixedSize(horizontal: false, vertical: true)
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: TaptionDesignMetrics.compactSpacing) {
                        Spacer(minLength: 0)
                        cancelGlossaryButton
                        confirmGlossaryButton(preview)
                    }
                    VStack(alignment: .trailing, spacing: TaptionDesignMetrics.compactSpacing) {
                        confirmGlossaryButton(preview)
                        cancelGlossaryButton
                    }
                }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("card.word_correction.glossary.preview")
    }

    private var cancelGlossaryButton: some View {
        SettingsPopupFooterActionButton(
            title: appUILocalization.text(AppUIStrings.commonCancelTitle),
            accessibilityID: "button.word_correction.glossary.cancel",
            isProminent: false
        ) {
            model.cancelGlossaryImport()
        }
    }

    private func confirmGlossaryButton(_ preview: WordCorrectionGlossary.Preview) -> some View {
        SettingsPopupFooterActionButton(
            title: glossaryText("add", "Add {count} Rules", ["{count}": "\(preview.accepted.count)"]),
            accessibilityID: "button.word_correction.glossary.confirm",
            isProminent: true
        ) {
            model.confirmGlossaryImport()
        }
        .disabled(preview.accepted.isEmpty)
    }

    /// Lists at most `limit` lines so a large file cannot grow the Settings popup.
    @ViewBuilder
    private func glossaryLines(title: String, lines: [String], limit: Int = 8) -> some View {
        if !lines.isEmpty {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: TaptionTypographyMetrics.metadataFontSize, weight: .semibold))
                    .foregroundStyle(editorInterfaceSettings.palette.mutedText)
                    .accessibilityAddTraits(.isHeader)
                ForEach(Array(lines.prefix(limit).enumerated()), id: \.offset) { _, line in
                    Text(line)
                        .font(.system(size: TaptionTypographyMetrics.metadataFontSize, weight: .regular))
                        .foregroundStyle(editorInterfaceSettings.palette.primaryText)
                        .fixedSize(horizontal: false, vertical: true)
                }
                if lines.count > limit {
                    Text(glossaryText("more", "and {count} more", ["{count}": "\(lines.count - limit)"]))
                        .font(.system(size: TaptionTypographyMetrics.metadataFontSize, weight: .regular))
                        .foregroundStyle(editorInterfaceSettings.palette.mutedText)
                }
            }
            .accessibilityElement(children: .combine)
        }
    }

    private func glossaryLineLabel(_ number: Int) -> String {
        glossaryText("line", "Line {number}", ["{number}": "\(number)"])
    }

    private func rejectionText(_ reason: WordCorrectionGlossary.RejectionReason) -> String {
        switch reason {
        case .malformed:
            return glossaryText("reason.malformed", "Needs a wrong word and a preferred word")
        case .emptyReplacement:
            return glossaryText("reason.empty_replacement", "Deleting words is not supported")
        case .phrase:
            return glossaryText("reason.phrase", "Phrases are not supported")
        case .notSingleWord:
            return glossaryText("reason.not_single_word", "Only single words are supported")
        case .sameWord:
            return glossaryText("reason.same_word", "Both words are the same")
        case .substringRule:
            return glossaryText("reason.substring", "Partial-word rules are not supported")
        case .invalidLanguage:
            return glossaryText("reason.invalid_language", "Unknown language code")
        case .conflict:
            return glossaryText("reason.conflict", "Conflicts with an existing rule")
        case .noteFull:
            return glossaryText("reason.note_full", "The note has reached its rule limit")
        }
    }

    private func glossaryStatusText(_ status: WordCorrectionNoteEditorViewModel.GlossaryStatus) -> String {
        switch status {
        case .added(let count, let savedImmediately):
            let counts = ["{count}": "\(count)"]
            return savedImmediately
                ? glossaryText("status.added_saved", "Added {count} rules.", counts)
                : glossaryText("status.added_draft", "Added {count} rules. Save Settings to keep them.", counts)
        case .importFailed(let error):
            switch error {
            case .notText:
                return glossaryText("status.not_text", "This file is not readable text.")
            case .tooLarge:
                return glossaryText("status.too_large", "This file is too large. The limit is 256 KB.")
            case .tooManyLines:
                return glossaryText("status.too_many_lines", "This file has too many lines. The limit is 5,000.")
            case .noGlossaryLines:
                return glossaryText("status.no_lines", "This file has no glossary lines.")
            case .unreadable:
                return glossaryText("status.unreadable", "The file could not be read.")
            }
        case .exported(let count, let skipped):
            let values = ["{count}": "\(count)", "{skipped}": "\(skipped)"]
            return skipped == 0
                ? glossaryText("status.exported", "Exported {count} rules.", values)
                : glossaryText("status.exported_skipped", "Exported {count} rules. {skipped} rules were not exported because they are disabled, case-sensitive, phrases or partial-word rules.", values)
        case .nothingToExport:
            return glossaryText("status.nothing_to_export", "There are no whole-word rules to export.")
        case .exportFailed:
            return glossaryText("status.export_failed", "The glossary could not be exported.")
        }
    }

    private static func matchLabel(_ match: WordCorrectionRule.Match) -> String {
        switch match {
        case .word: return "Whole Word"
        case .exact: return "Exact"
        case .contains: return "Contains"
        }
    }

    private var fromField: some View {
        TextField(appUILocalization.text("Wrong word"), text: $newFrom)
            .padding(.horizontal, TaptionDesignMetrics.compactSpacing)
            .font(.system(size: TaptionTypographyMetrics.bodyFontSize))
            .foregroundStyle(editorInterfaceSettings.palette.primaryText)
            .settingsPopupValueChrome()
            .accessibilityIdentifier("field.word_correction.from")
            .frame(minWidth: 96, maxWidth: .infinity)
    }

    private var toField: some View {
        TextField(appUILocalization.text("Preferred word"), text: $newTo)
            .padding(.horizontal, TaptionDesignMetrics.compactSpacing)
            .font(.system(size: TaptionTypographyMetrics.bodyFontSize))
            .foregroundStyle(editorInterfaceSettings.palette.primaryText)
            .settingsPopupValueChrome()
            .accessibilityIdentifier("field.word_correction.to")
            .frame(minWidth: 96, maxWidth: .infinity)
    }

    private var addRuleButton: some View {
        SettingsPopupFooterActionButton(
            title: appUILocalization.text("Add"),
            accessibilityID: "button.word_correction.add",
            isProminent: true
        ) {
            if model.addRule(from: newFrom, to: newTo, match: .word) {
                newFrom = ""
                newTo = ""
            }
        }
        .disabled(!isSingleWord(newFrom) || !isSingleWord(newTo))
    }

    private func isSingleWord(_ value: String) -> Bool {
        WordCorrectionLearningPolicy.isSingleWord(value.trimmingCharacters(in: .whitespacesAndNewlines))
    }

    private func ruleMetadata(_ rule: WordCorrectionRule) -> String {
        var labels: [String] = []
        if rule.match != .word {
            labels.append(appUILocalization.text("Needs Review"))
        }
        labels.append(appUILocalization.text(Self.matchLabel(rule.match)))
        if let scope = rule.scopeLanguage {
            labels.append(scope.uppercased())
        }
        return labels.joined(separator: " · ")
    }
}
