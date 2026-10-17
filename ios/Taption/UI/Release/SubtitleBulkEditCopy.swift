import Foundation

/// CMP015C-B copy. Keys are authored (English + Korean) in
/// `Language/screens/cmp_b.json`; `english` is only the lookup fallback and
/// matches the authored `eng` text exactly.
nonisolated struct SubtitleBulkEditCopy {
    let key: String
    let english: String

    static let optionsMatchCaseLabel = SubtitleBulkEditCopy(
        key: "cmp.b.options.match_case.label",
        english: "Match Case"
    )
    static let optionsMatchCaseHint = SubtitleBulkEditCopy(
        key: "cmp.b.options.match_case.hint",
        english: "When on, only text with the same upper and lower case letters is found."
    )
    static let optionsWholeWordLabel = SubtitleBulkEditCopy(
        key: "cmp.b.options.whole_word.label",
        english: "Whole Word"
    )
    static let optionsWholeWordHint = SubtitleBulkEditCopy(
        key: "cmp.b.options.whole_word.hint",
        english: "When on, matches that are part of a longer word are skipped."
    )
    static let searchFoundSummary = SubtitleBulkEditCopy(
        key: "cmp.b.search.found_summary",
        english: "Subtitles found: {count}"
    )
    static let replaceToggleLabel = SubtitleBulkEditCopy(
        key: "cmp.b.replace.toggle.label",
        english: "Replace"
    )
    static let replaceToggleHint = SubtitleBulkEditCopy(
        key: "cmp.b.replace.toggle.hint",
        english: "Shows the field for the replacement text."
    )
    static let replacePlaceholder = SubtitleBulkEditCopy(
        key: "cmp.b.replace.placeholder",
        english: "Replace with"
    )
    static let replaceRowLabel = SubtitleBulkEditCopy(
        key: "cmp.b.replace.row.label",
        english: "Replace"
    )
    static let replaceRowA11y = SubtitleBulkEditCopy(
        key: "cmp.b.replace.row.a11y",
        english: "Replace in subtitle {number}"
    )
    static let replaceRowHint = SubtitleBulkEditCopy(
        key: "cmp.b.replace.row.hint",
        english: "Replaces the search text in this subtitle only."
    )
    static let replaceAllLabel = SubtitleBulkEditCopy(
        key: "cmp.b.replace.all.label",
        english: "Replace All"
    )
    static let replaceAllA11y = SubtitleBulkEditCopy(
        key: "cmp.b.replace.all.a11y",
        english: "Replace All, subtitles with matches: {count}"
    )
    static let replaceAllHint = SubtitleBulkEditCopy(
        key: "cmp.b.replace.all.hint",
        english: "Replaces every match in one step. Undo restores them all together."
    )
    static let replaceNoChange = SubtitleBulkEditCopy(
        key: "cmp.b.replace.no_change",
        english: "Replacing would not change any subtitle."
    )
    static let bulkResultDone = SubtitleBulkEditCopy(
        key: "cmp.b.bulk.result.done",
        english: "Subtitles changed: {count}"
    )
    static let bulkResultSkipped = SubtitleBulkEditCopy(
        key: "cmp.b.bulk.result.skipped",
        english: "Subtitles changed: {count}. Left as they are because they were edited meanwhile: {skipped}"
    )
    static let bulkResultNone = SubtitleBulkEditCopy(
        key: "cmp.b.bulk.result.none",
        english: "No subtitle was changed."
    )
    static let cleanupToggleLabel = SubtitleBulkEditCopy(
        key: "cmp.b.cleanup.toggle.label",
        english: "Clean Up"
    )
    static let cleanupToggleHint = SubtitleBulkEditCopy(
        key: "cmp.b.cleanup.toggle.hint",
        english: "Previews text fixes. Nothing changes until you apply them."
    )
    static let cleanupRuleSpaces = SubtitleBulkEditCopy(
        key: "cmp.b.cleanup.rule.spaces",
        english: "Extra spaces"
    )
    static let cleanupRuleTrim = SubtitleBulkEditCopy(
        key: "cmp.b.cleanup.rule.trim",
        english: "Spaces at line ends"
    )
    static let cleanupRuleEllipsis = SubtitleBulkEditCopy(
        key: "cmp.b.cleanup.rule.ellipsis",
        english: "Ellipsis as three periods"
    )
    static let cleanupRulePunctuation = SubtitleBulkEditCopy(
        key: "cmp.b.cleanup.rule.punctuation",
        english: "Period or comma at line end"
    )
    static let cleanupRuleHint = SubtitleBulkEditCopy(
        key: "cmp.b.cleanup.rule.hint",
        english: "Turns this rule on or off for the preview."
    )
    static let cleanupFoundSummary = SubtitleBulkEditCopy(
        key: "cmp.b.cleanup.found_summary",
        english: "Fixes found: {count}"
    )
    static let cleanupEmpty = SubtitleBulkEditCopy(
        key: "cmp.b.cleanup.empty",
        english: "Nothing to clean up with these rules."
    )
    static let cleanupRowBefore = SubtitleBulkEditCopy(
        key: "cmp.b.cleanup.row.before",
        english: "Before"
    )
    static let cleanupRowAfter = SubtitleBulkEditCopy(
        key: "cmp.b.cleanup.row.after",
        english: "After"
    )
    static let cleanupRowA11y = SubtitleBulkEditCopy(
        key: "cmp.b.cleanup.row.a11y",
        english: "Subtitle {number}, {time}. Before: {before}. After: {after}"
    )
    static let cleanupRowIncluded = SubtitleBulkEditCopy(
        key: "cmp.b.cleanup.row.included",
        english: "Included"
    )
    static let cleanupRowExcluded = SubtitleBulkEditCopy(
        key: "cmp.b.cleanup.row.excluded",
        english: "Not included"
    )
    static let cleanupRowHint = SubtitleBulkEditCopy(
        key: "cmp.b.cleanup.row.hint",
        english: "Switches whether this fix is applied."
    )
    static let cleanupApplyLabel = SubtitleBulkEditCopy(
        key: "cmp.b.cleanup.apply.label",
        english: "Apply Checked ({count})"
    )
    static let cleanupApplyHint = SubtitleBulkEditCopy(
        key: "cmp.b.cleanup.apply.hint",
        english: "Applies the checked fixes in one step. Undo reverts them all together."
    )
}

extension AppUILocalization {
    func bulkEditCopy(_ copy: SubtitleBulkEditCopy, _ replacements: [String: String] = [:]) -> String {
        replacements.reduce(text(key: copy.key, source: copy.english)) { partial, entry in
            partial.replacingOccurrences(of: "{\(entry.key)}", with: entry.value)
        }
    }
}
