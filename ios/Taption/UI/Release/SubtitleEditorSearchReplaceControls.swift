import SwiftUI

// CMP-001 / CMP-002 overlay controls for the subtitle editor search overlay:
// search options, the replacement field, and the previewed text clean-up
// panel. Presentation only: planning lives in `SubtitleEditorSearchPolicy` and
// `SubtitleTextHygienePolicy`, mutation in `applySubtitleBulkTextEdits`.

/// Which tool row the search overlay shows below the search field.
enum SubtitleEditorSearchToolsMode: Equatable {
    case find
    case replace
    case cleanup
}

/// A pill toggle used for options and mode switches. State is shown by a
/// checkmark and a fill (never colour alone) and exposed as the selected trait.
private struct SubtitleEditorSearchToolChip: View {
    let title: String
    let hint: String
    let isOn: Bool
    let identifier: String
    let action: () -> Void
    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings

    var body: some View {
        Button(action: action) {
            HStack(spacing: 5) {
                if isOn {
                    Image(systemName: "checkmark")
                        .font(.system(size: TaptionTypographyMetrics.metadataFontSize, weight: .semibold))
                }
                Text(verbatim: title)
                    .font(.system(size: TaptionTypographyMetrics.buttonFontSize, weight: .regular))
                    .lineLimit(1)
            }
            .foregroundStyle(
                isOn
                    ? editorInterfaceSettings.palette.accentPrimary
                    : editorInterfaceSettings.palette.primaryText
            )
            .padding(.horizontal, TaptionDesignMetrics.standardSpacing)
            .frame(minHeight: 44)
            .background(
                RoundedRectangle(
                    cornerRadius: TaptionDesignMetrics.controlCornerRadius,
                    style: .continuous
                )
                .fill(isOn ? editorInterfaceSettings.palette.accentPrimary.opacity(0.16) : Color.clear)
            )
            .overlay(
                RoundedRectangle(
                    cornerRadius: TaptionDesignMetrics.controlCornerRadius,
                    style: .continuous
                )
                .stroke(editorInterfaceSettings.palette.border, lineWidth: 1)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
        .accessibilityHint(hint)
        .accessibilityAddTraits(isOn ? .isSelected : [])
        .accessibilityIdentifier(identifier)
    }
}

/// Match Case / Whole Word options and the Replace / Clean Up mode switches.
struct SubtitleEditorSearchToolsBar: View {
    @Binding var options: SubtitleEditorSearchOptions
    @Binding var mode: SubtitleEditorSearchToolsMode
    /// Replace and Clean Up edit the document, so they are offered only when
    /// editing is allowed and the editing seam is available.
    let offersEditing: Bool
    @Environment(\.appUILocalization) private var appUILocalization

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 8) {
                optionChips
                Spacer(minLength: 0)
                if offersEditing { modeChips }
            }
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 8) { optionChips }
                if offersEditing { HStack(spacing: 8) { modeChips } }
            }
        }
        .padding(.horizontal, TaptionDesignMetrics.standardSpacing)
        .padding(.bottom, TaptionDesignMetrics.compactSpacing)
    }

    @ViewBuilder
    private var optionChips: some View {
        SubtitleEditorSearchToolChip(
            title: appUILocalization.bulkEditCopy(.optionsMatchCaseLabel),
            hint: appUILocalization.bulkEditCopy(.optionsMatchCaseHint),
            isOn: options.isCaseSensitive,
            identifier: "button.subtitle_editor.search.match_case"
        ) { options.isCaseSensitive.toggle() }
        SubtitleEditorSearchToolChip(
            title: appUILocalization.bulkEditCopy(.optionsWholeWordLabel),
            hint: appUILocalization.bulkEditCopy(.optionsWholeWordHint),
            isOn: options.isWholeWord,
            identifier: "button.subtitle_editor.search.whole_word"
        ) { options.isWholeWord.toggle() }
    }

    @ViewBuilder
    private var modeChips: some View {
        SubtitleEditorSearchToolChip(
            title: appUILocalization.bulkEditCopy(.replaceToggleLabel),
            hint: appUILocalization.bulkEditCopy(.replaceToggleHint),
            isOn: mode == .replace,
            identifier: "button.subtitle_editor.search.replace_mode"
        ) { mode = mode == .replace ? .find : .replace }
        SubtitleEditorSearchToolChip(
            title: appUILocalization.bulkEditCopy(.cleanupToggleLabel),
            hint: appUILocalization.bulkEditCopy(.cleanupToggleHint),
            isOn: mode == .cleanup,
            identifier: "button.subtitle_editor.search.cleanup_mode"
        ) { mode = mode == .cleanup ? .find : .cleanup }
    }
}

/// Replacement text field plus Replace All.
struct SubtitleEditorReplaceBar: View {
    @Binding var replacement: String
    /// Number of cues the current query matches.
    let matchedCueCount: Int
    let onReplaceAll: () -> Void
    @Environment(\.appUILocalization) private var appUILocalization
    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings

    var body: some View {
        HStack(spacing: 8) {
            TextField(
                appUILocalization.bulkEditCopy(.replacePlaceholder),
                text: $replacement
            )
            .textFieldStyle(.plain)
            .font(.system(size: TaptionTypographyMetrics.bodyFontSize, weight: .regular))
            .foregroundStyle(editorInterfaceSettings.palette.primaryText)
            .autocorrectionDisabled(true)
            .textInputAutocapitalization(.never)
            .padding(.horizontal, TaptionDesignMetrics.snugSpacing)
            .frame(minHeight: 44)
            .overlay(
                RoundedRectangle(
                    cornerRadius: TaptionDesignMetrics.controlCornerRadius,
                    style: .continuous
                )
                .stroke(editorInterfaceSettings.palette.border, lineWidth: 1)
            )
            .accessibilityIdentifier("field.subtitle_editor.search.replacement")

            Button(action: onReplaceAll) {
                Text(verbatim: appUILocalization.bulkEditCopy(.replaceAllLabel))
                    .font(TaptionButtonFamily.listRowAction.metrics.font())
                    .foregroundStyle(
                        matchedCueCount > 0
                            ? editorInterfaceSettings.palette.accentPrimary
                            : editorInterfaceSettings.palette.secondaryText
                    )
                    .lineLimit(1)
                    .padding(.horizontal, TaptionDesignMetrics.standardSpacing)
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(matchedCueCount == 0)
            .accessibilityLabel(
                appUILocalization.bulkEditCopy(.replaceAllA11y, ["count": "\(matchedCueCount)"])
            )
            .accessibilityHint(appUILocalization.bulkEditCopy(.replaceAllHint))
            .accessibilityIdentifier("button.subtitle_editor.search.replace_all")
        }
        .padding(.horizontal, TaptionDesignMetrics.standardSpacing)
        .padding(.bottom, TaptionDesignMetrics.compactSpacing)
    }
}

/// Per-result Replace button shown beside a search result row.
struct SubtitleEditorReplaceRowButton: View {
    let displayNumber: Int
    let action: () -> Void
    @Environment(\.appUILocalization) private var appUILocalization
    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings

    var body: some View {
        Button(action: action) {
            Text(verbatim: appUILocalization.bulkEditCopy(.replaceRowLabel))
                .font(TaptionButtonFamily.listRowAction.metrics.font())
                .foregroundStyle(editorInterfaceSettings.palette.accentPrimary)
                .lineLimit(1)
                .padding(.horizontal, TaptionDesignMetrics.snugSpacing)
                .frame(minWidth: 44, minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(
            appUILocalization.bulkEditCopy(.replaceRowA11y, ["number": "\(displayNumber)"])
        )
        .accessibilityHint(appUILocalization.bulkEditCopy(.replaceRowHint))
        .accessibilityIdentifier("button.subtitle_editor.search.replace_row")
    }
}

/// Single status line for the last bulk edit ("Subtitles changed: 12").
struct SubtitleEditorBulkEditStatusLine: View {
    let message: String
    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings

    var body: some View {
        Text(verbatim: message)
            .font(.system(size: TaptionTypographyMetrics.metadataFontSize, weight: .regular))
            .foregroundStyle(editorInterfaceSettings.palette.secondaryText)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, TaptionDesignMetrics.standardSpacing)
            .padding(.bottom, TaptionDesignMetrics.compactSpacing)
            .accessibilityIdentifier("label.subtitle_editor.search.bulk_status")
    }
}

/// CMP-002 previewed clean-up. Computes proposals locally, shows every
/// proposed change with its cue number and time, and applies only the checked
/// rows when the user presses Apply. It never runs on its own.
struct SubtitleEditorCleanupPanel: View {
    let subtitles: [SubtitleSegment]
    let subtitlesRevision: Int
    let onApply: ([SubtitleBulkTextEdit]) -> Void
    @State private var enabledRules = SubtitleTextHygieneRule.defaultEnabled
    @State private var excludedIDs = Set<UUID>()
    @State private var proposals: [SubtitleTextHygieneProposal] = []
    @Environment(\.appUILocalization) private var appUILocalization
    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings

    private var checkedProposals: [SubtitleTextHygieneProposal] {
        proposals.filter { !excludedIDs.contains($0.id) }
    }

    var body: some View {
        VStack(spacing: 0) {
            LazyVGrid(
                columns: [GridItem(.adaptive(minimum: 170), spacing: 8, alignment: .leading)],
                alignment: .leading,
                spacing: 8
            ) {
                ForEach(SubtitleTextHygieneRule.allCases) { rule in
                    SubtitleEditorSearchToolChip(
                        title: ruleTitle(rule),
                        hint: appUILocalization.bulkEditCopy(.cleanupRuleHint),
                        isOn: enabledRules.contains(rule),
                        identifier: "button.subtitle_editor.cleanup.rule.\(rule.rawValue)"
                    ) {
                        if enabledRules.contains(rule) {
                            enabledRules.remove(rule)
                        } else {
                            enabledRules.insert(rule)
                        }
                    }
                }
            }
            .padding(.horizontal, TaptionDesignMetrics.standardSpacing)
            .padding(.bottom, TaptionDesignMetrics.compactSpacing)

            Rectangle()
                .fill(editorInterfaceSettings.palette.border)
                .frame(height: 1)

            if proposals.isEmpty {
                Text(verbatim: appUILocalization.bulkEditCopy(.cleanupEmpty))
                    .font(.system(size: TaptionTypographyMetrics.metadataFontSize, weight: .regular))
                    .foregroundStyle(editorInterfaceSettings.palette.secondaryText)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, TaptionDesignMetrics.standardSpacing)
                    .padding(.vertical, TaptionDesignMetrics.relaxedSpacing)
                    .accessibilityIdentifier("label.subtitle_editor.cleanup.empty")
            } else {
                Text(verbatim: appUILocalization.bulkEditCopy(.cleanupFoundSummary, ["count": "\(proposals.count)"]))
                    .font(.system(size: TaptionTypographyMetrics.metadataFontSize, weight: .regular))
                    .foregroundStyle(editorInterfaceSettings.palette.secondaryText)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, TaptionDesignMetrics.standardSpacing)
                    .padding(.vertical, TaptionDesignMetrics.compactSpacing)
                ScrollView(.vertical, showsIndicators: true) {
                    LazyVStack(spacing: 0) {
                        ForEach(proposals) { proposal in
                            proposalRow(proposal)
                            Rectangle()
                                .fill(editorInterfaceSettings.palette.border.opacity(0.5))
                                .frame(height: 1)
                        }
                    }
                }
                .frame(maxHeight: 220)
                applyButton
            }
        }
        .onAppear(perform: recompute)
        .onChange(of: enabledRules) { _, _ in recompute() }
        .onChange(of: subtitlesRevision) { _, _ in recompute() }
        .accessibilityIdentifier("panel.subtitle_editor.cleanup")
    }

    private var applyButton: some View {
        let count = checkedProposals.count
        return Button {
            onApply(checkedProposals.map(\.edit))
        } label: {
            Text(verbatim: appUILocalization.bulkEditCopy(.cleanupApplyLabel, ["count": "\(count)"]))
                .font(TaptionButtonFamily.listRowAction.metrics.font())
                .foregroundStyle(
                    count > 0
                        ? editorInterfaceSettings.palette.accentPrimary
                        : editorInterfaceSettings.palette.secondaryText
                )
                .frame(maxWidth: .infinity, minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(count == 0)
        .accessibilityHint(appUILocalization.bulkEditCopy(.cleanupApplyHint))
        .accessibilityIdentifier("button.subtitle_editor.cleanup.apply")
    }

    private func proposalRow(_ proposal: SubtitleTextHygieneProposal) -> some View {
        let isChecked = !excludedIDs.contains(proposal.id)
        return Button {
            if isChecked {
                excludedIDs.insert(proposal.id)
            } else {
                excludedIDs.remove(proposal.id)
            }
        } label: {
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: isChecked ? "checkmark.square.fill" : "square")
                    .font(.system(size: TaptionTypographyMetrics.standardIconSize, weight: .regular))
                    .foregroundStyle(
                        isChecked
                            ? editorInterfaceSettings.palette.accentPrimary
                            : editorInterfaceSettings.palette.secondaryText
                    )
                    .frame(width: 28, height: 28)
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 8) {
                        Text(verbatim: "\(proposal.displayNumber)")
                            .font(TaptionTypographyMetrics.timecodeFont(
                                size: TaptionTypographyMetrics.timecodeFontSize,
                                weight: .semibold
                            ))
                            .foregroundStyle(editorInterfaceSettings.palette.secondaryText)
                        Text(verbatim: proposal.timeLabel)
                            .font(TaptionTypographyMetrics.timecodeFont(
                                size: TaptionTypographyMetrics.timecodeFontSize,
                                weight: .semibold
                            ))
                            .foregroundStyle(editorInterfaceSettings.palette.accentPrimary)
                    }
                    labeledText(
                        appUILocalization.bulkEditCopy(.cleanupRowBefore),
                        proposal.beforeText,
                        color: editorInterfaceSettings.palette.secondaryText
                    )
                    labeledText(
                        appUILocalization.bulkEditCopy(.cleanupRowAfter),
                        proposal.afterText,
                        color: editorInterfaceSettings.palette.primaryText
                    )
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.horizontal, TaptionDesignMetrics.standardSpacing)
            .padding(.vertical, TaptionDesignMetrics.compactSpacing)
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            .background(
                isChecked ? editorInterfaceSettings.palette.accentPrimary.opacity(0.08) : Color.clear
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(
            appUILocalization.bulkEditCopy(
                .cleanupRowA11y,
                [
                    "number": "\(proposal.displayNumber)",
                    "time": proposal.timeLabel,
                    "before": proposal.beforeText,
                    "after": proposal.afterText
                ]
            )
        )
        .accessibilityValue(
            appUILocalization.bulkEditCopy(isChecked ? .cleanupRowIncluded : .cleanupRowExcluded)
        )
        .accessibilityHint(appUILocalization.bulkEditCopy(.cleanupRowHint))
        .accessibilityAddTraits(.isToggle)
        .accessibilityIdentifier("button.subtitle_editor.cleanup.row")
    }

    private func labeledText(_ label: String, _ text: String, color: Color) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(verbatim: label)
                .font(.system(size: TaptionTypographyMetrics.metadataFontSize, weight: .semibold))
                .foregroundStyle(editorInterfaceSettings.palette.secondaryText)
                .frame(minWidth: 40, alignment: .leading)
            Text(verbatim: SubtitleTextHygienePolicy.visibleWhitespace(text))
                .font(.system(size: TaptionTypographyMetrics.bodyFontSize, weight: .regular))
                .foregroundStyle(color)
                .lineLimit(3)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func ruleTitle(_ rule: SubtitleTextHygieneRule) -> String {
        switch rule {
        case .collapseRepeatedSpaces: return appUILocalization.bulkEditCopy(.cleanupRuleSpaces)
        case .trimLineEnds: return appUILocalization.bulkEditCopy(.cleanupRuleTrim)
        case .ellipsisAsThreePeriods: return appUILocalization.bulkEditCopy(.cleanupRuleEllipsis)
        case .trailingPeriodOrComma: return appUILocalization.bulkEditCopy(.cleanupRulePunctuation)
        }
    }

    private func recompute() {
        let next = SubtitleTextHygienePolicy.propose(in: subtitles, rules: enabledRules)
        proposals = next
        excludedIDs.formIntersection(Set(next.map(\.id)))
    }
}
