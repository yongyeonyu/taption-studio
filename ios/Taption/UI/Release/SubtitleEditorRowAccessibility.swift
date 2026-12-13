import Foundation
import SwiftUI

/// CMP015C-D accessibility copy (VoiceOver, Switch Control, Voice Control).
///
/// Keys are authored (English + Korean) in `Language/screens/a11y_d.json`;
/// `english` is only the lookup fallback and matches the authored `eng` text
/// exactly. Nothing here is drawn, so adding or rewording an entry never moves
/// a pixel.
nonisolated struct SubtitleEditorAccessibilityCopy: Equatable, Sendable {
    let key: String
    let english: String

    static let rowLabel = SubtitleEditorAccessibilityCopy(
        key: "a11y.d.row.label",
        english: "Subtitle {number}, {start} to {end}: {text}"
    )
    static let rowLabelEmpty = SubtitleEditorAccessibilityCopy(
        key: "a11y.d.row.label.empty",
        english: "Subtitle {number}, {start} to {end}: empty"
    )
    static let silenceRowLabel = SubtitleEditorAccessibilityCopy(
        key: "a11y.d.silence.row.label",
        english: "Silence {number}, {start} to {end}"
    )
    static let rowHint = SubtitleEditorAccessibilityCopy(
        key: "a11y.d.row.hint",
        english: "Selects this subtitle."
    )
    static let stateActive = SubtitleEditorAccessibilityCopy(
        key: "a11y.d.state.active",
        english: "active"
    )
    static let stateOverlap = SubtitleEditorAccessibilityCopy(
        key: "a11y.d.state.overlap",
        english: "overlapping another subtitle"
    )
    static let stateLowConfidence = SubtitleEditorAccessibilityCopy(
        key: "a11y.d.state.low_confidence",
        english: "low recognition confidence"
    )
    static let stateUnsaved = SubtitleEditorAccessibilityCopy(
        key: "a11y.d.state.unsaved",
        english: "unsaved changes"
    )
    static let timeEditLabel = SubtitleEditorAccessibilityCopy(
        key: "a11y.d.time.edit.label",
        english: "Edit time"
    )
    static let timeEditValue = SubtitleEditorAccessibilityCopy(
        key: "a11y.d.time.edit.value",
        english: "start {start}, end {end}"
    )
    static let timeEditHint = SubtitleEditorAccessibilityCopy(
        key: "a11y.d.time.edit.hint",
        english: "Opens the timing editor for this subtitle."
    )
    static let silenceStartLabel = SubtitleEditorAccessibilityCopy(
        key: "a11y.d.silence.start.label",
        english: "Silence start time"
    )
    static let silenceEndLabel = SubtitleEditorAccessibilityCopy(
        key: "a11y.d.silence.end.label",
        english: "Silence end time"
    )
    static let deleteSubtitleLabel = SubtitleEditorAccessibilityCopy(
        key: "a11y.d.delete.subtitle.label",
        english: "Delete subtitle {number}"
    )
    static let deleteSilenceLabel = SubtitleEditorAccessibilityCopy(
        key: "a11y.d.delete.silence.label",
        english: "Delete silence {number}"
    )
    static let deleteSelectFirstHint = SubtitleEditorAccessibilityCopy(
        key: "a11y.d.delete.select_first.hint",
        english: "Select this row first."
    )
    static let addHint = SubtitleEditorAccessibilityCopy(
        key: "a11y.d.add.hint",
        english: "Turns this silence into a subtitle."
    )
    static let addStateReadOnly = SubtitleEditorAccessibilityCopy(
        key: "a11y.d.add.state.read_only",
        english: "Unavailable while the list is read-only"
    )
    static let addStateUnavailable = SubtitleEditorAccessibilityCopy(
        key: "a11y.d.add.state.unavailable",
        english: "Unavailable"
    )
    static let markerValueOne = SubtitleEditorAccessibilityCopy(
        key: "a11y.d.marker.value.one",
        english: "1 marker"
    )
    static let markerValueMany = SubtitleEditorAccessibilityCopy(
        key: "a11y.d.marker.value.many",
        english: "{count} markers"
    )
    static let markerHint = SubtitleEditorAccessibilityCopy(
        key: "a11y.d.marker.hint",
        english: "Opens the marker memo."
    )
    static let warningHint = SubtitleEditorAccessibilityCopy(
        key: "a11y.d.warning.hint",
        english: "Shows why this subtitle is flagged."
    )
    static let speakerHint = SubtitleEditorAccessibilityCopy(
        key: "a11y.d.speaker.hint",
        english: "Opens the speaker list for this line."
    )
    static let textFieldLabel = SubtitleEditorAccessibilityCopy(
        key: "a11y.d.text.field.label",
        english: "Subtitle {number} text"
    )
    static let textFieldHint = SubtitleEditorAccessibilityCopy(
        key: "a11y.d.text.field.hint",
        english: "Edits the text of this subtitle."
    )
    static let panelEditing = SubtitleEditorAccessibilityCopy(
        key: "a11y.d.panel.editing",
        english: "Editing enabled"
    )
    static let panelReadOnly = SubtitleEditorAccessibilityCopy(
        key: "a11y.d.panel.read_only",
        english: "Read only. Zoom to the triangle scale to edit"
    )
    static let scrollbarLabel = SubtitleEditorAccessibilityCopy(
        key: "a11y.d.scrollbar.label",
        english: "Subtitle editor scrollbar"
    )
    static let scrollbarValue = SubtitleEditorAccessibilityCopy(
        key: "a11y.d.scrollbar.value",
        english: "{percent} percent"
    )
    static let filterHint = SubtitleEditorAccessibilityCopy(
        key: "a11y.d.filter.hint",
        english: "Filters the list by speaker."
    )
    static let filterOptionValue = SubtitleEditorAccessibilityCopy(
        key: "a11y.d.filter.option.value",
        english: "Subtitles: {count}"
    )
    static let searchHint = SubtitleEditorAccessibilityCopy(
        key: "a11y.d.search.hint",
        english: "Searches subtitle text."
    )
    static let closeHint = SubtitleEditorAccessibilityCopy(
        key: "a11y.d.close.hint",
        english: "Closes the subtitle list."
    )
    static let searchResultLabel = SubtitleEditorAccessibilityCopy(
        key: "a11y.d.search.result.label",
        english: "Subtitle {number}, {time}: {snippet}"
    )
    static let searchResultHint = SubtitleEditorAccessibilityCopy(
        key: "a11y.d.search.result.hint",
        english: "Jumps to this subtitle."
    )
    static let swatchLabel = SubtitleEditorAccessibilityCopy(
        key: "a11y.d.style.swatch.label",
        english: "Color {hex}"
    )
    static let saveConfirmDiscard = SubtitleEditorAccessibilityCopy(
        key: "a11y.d.style.save_confirm.discard",
        english: "Discard changes"
    )
    static let saveConfirmKeepEditing = SubtitleEditorAccessibilityCopy(
        key: "a11y.d.style.save_confirm.keep",
        english: "Keep editing"
    )
    static let presetApplyLabel = SubtitleEditorAccessibilityCopy(
        key: "a11y.d.style.preset.apply.label",
        english: "Apply preset {name}"
    )
    static let presetDeleteLabel = SubtitleEditorAccessibilityCopy(
        key: "a11y.d.style.preset.delete.label",
        english: "Delete preset {name}"
    )

    /// Every entry, so a test can prove the catalog file authors all of them.
    static let all: [SubtitleEditorAccessibilityCopy] = [
        rowLabel, rowLabelEmpty, silenceRowLabel, rowHint, stateActive, stateOverlap,
        stateLowConfidence, stateUnsaved, timeEditLabel, timeEditValue,
        timeEditHint, silenceStartLabel, silenceEndLabel, deleteSubtitleLabel,
        deleteSilenceLabel, deleteSelectFirstHint, addHint, addStateReadOnly,
        addStateUnavailable, markerValueOne, markerValueMany, markerHint,
        warningHint, speakerHint, textFieldLabel, textFieldHint, panelEditing,
        panelReadOnly, scrollbarLabel, scrollbarValue, filterHint,
        filterOptionValue, searchHint, closeHint, searchResultLabel,
        searchResultHint, swatchLabel, saveConfirmDiscard,
        saveConfirmKeepEditing, presetApplyLabel, presetDeleteLabel
    ]
}

extension AppUILocalization {
    func subtitleEditorA11yText(
        _ copy: SubtitleEditorAccessibilityCopy,
        _ replacements: [String: String] = [:]
    ) -> String {
        Self.fill(text(key: copy.key, source: copy.english), replacements)
    }

    /// One pass over the template, so a subtitle that itself contains
    /// "{start}" or "{end}" is spoken as typed and never re-substituted.
    static func fill(_ template: String, _ replacements: [String: String]) -> String {
        guard !replacements.isEmpty else { return template }
        var result = ""
        var index = template.startIndex
        while index < template.endIndex {
            if template[index] == "{",
               let close = template[index...].firstIndex(of: "}") {
                let name = String(template[template.index(after: index)..<close])
                if let value = replacements[name] {
                    result += value
                    index = template.index(after: close)
                    continue
                }
            }
            result.append(template[index])
            index = template.index(after: index)
        }
        return result
    }
}

/// Pure VoiceOver wording for one subtitle row. The view layer supplies plain
/// values and applies the result; nothing here reads SwiftUI state, so the
/// strings, ordering and availability rules are unit tested without a view.
enum SubtitleEditorRowAccessibility {
    /// The row-level state, in the order it is spoken. `active` stays first:
    /// the physical-device UI lane identifies the playhead row by a value that
    /// starts with "active".
    struct RowState: Equatable {
        var isActive = false
        var isOverlapping = false
        var isLowConfidence = false
        var hasUnsavedChange = false
    }

    /// Time as the row's own tag would print it (clock or frame number, per the
    /// user's display setting), always with the finest resolution so a spoken
    /// range never hides the centiseconds the edit dialog accepts.
    static func timeText(
        seconds: TimeInterval,
        fps: Double,
        format: EditorInterfaceSettings.SubtitleTimeDisplayFormat
    ) -> String {
        SubtitleRowTimeLabelPolicy.label(
            forSeconds: seconds,
            fps: fps,
            format: format,
            includesCentiseconds: true
        )
    }

    /// Subtitle text flattened to one spoken line.
    static func spokenText(_ text: String) -> String {
        text
            .components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
            .joined(separator: " ")
    }

    static func rowLabel(
        _ localization: AppUILocalization,
        displayIndex: Int,
        startText: String,
        endText: String,
        text: String,
        isGap: Bool = false
    ) -> String {
        let spoken = spokenText(text)
        let replacements = [
            "number": "\(displayIndex)",
            "start": startText,
            "end": endText,
            "text": spoken
        ]
        if isGap {
            return localization.subtitleEditorA11yText(.silenceRowLabel, replacements)
        }
        return localization.subtitleEditorA11yText(
            spoken.isEmpty ? .rowLabelEmpty : .rowLabel,
            replacements
        )
    }

    /// `nil` when nothing needs saying: an empty value is not announced.
    static func rowValue(
        _ localization: AppUILocalization,
        state: RowState
    ) -> String? {
        var parts: [String] = []
        if state.isActive {
            parts.append(localization.subtitleEditorA11yText(.stateActive))
        }
        if state.isOverlapping {
            parts.append(localization.subtitleEditorA11yText(.stateOverlap))
        }
        if state.isLowConfidence {
            parts.append(localization.subtitleEditorA11yText(.stateLowConfidence))
        }
        if state.hasUnsavedChange {
            parts.append(localization.subtitleEditorA11yText(.stateUnsaved))
        }
        return parts.isEmpty ? nil : parts.joined(separator: ", ")
    }

    static func timeRangeValue(
        _ localization: AppUILocalization,
        startText: String,
        endText: String
    ) -> String {
        localization.subtitleEditorA11yText(
            .timeEditValue,
            ["start": startText, "end": endText]
        )
    }

    static func markerValue(
        _ localization: AppUILocalization,
        count: Int
    ) -> String {
        count == 1
            ? localization.subtitleEditorA11yText(.markerValueOne)
            : localization.subtitleEditorA11yText(
                .markerValueMany,
                ["count": count.formatted()]
            )
    }

    static func addButtonValue(
        _ localization: AppUILocalization,
        state: SubtitleEditorSilenceAddState
    ) -> String? {
        switch state {
        case .enabled:
            return nil
        case .rowReadOnly:
            return localization.subtitleEditorA11yText(.addStateReadOnly)
        case .notSilenceRow:
            return localization.subtitleEditorA11yText(.addStateUnavailable)
        }
    }

    static func deleteLabel(
        _ localization: AppUILocalization,
        displayIndex: Int,
        isSilence: Bool
    ) -> String {
        localization.subtitleEditorA11yText(
            isSilence ? .deleteSilenceLabel : .deleteSubtitleLabel,
            ["number": "\(displayIndex)"]
        )
    }

    static func panelStatus(
        _ localization: AppUILocalization,
        allowsEditing: Bool
    ) -> String {
        localization.subtitleEditorA11yText(
            allowsEditing ? .panelEditing : .panelReadOnly
        )
    }

    static func scrollbarValue(
        _ localization: AppUILocalization,
        progress: Double
    ) -> String {
        let clamped = min(max(0, progress), 1)
        return localization.subtitleEditorA11yText(
            .scrollbarValue,
            ["percent": Int(clamped * 100).formatted()]
        )
    }

    /// The assistive-technology twin of the row's double-tap menu. Same gate as
    /// the gesture (`allowsContentEditing && !isGap`) and the same order as the
    /// menu, so the two entry points can never offer different commands.
    static func contextActions(
        allowsContentEditing: Bool,
        isGap: Bool,
        isEditingText: Bool,
        hasMarker: Bool,
        hasTypingEffect: Bool = false,
        hasEmphasis: Bool = false
    ) -> [SubtitleEditorRowContextAction] {
        guard allowsContentEditing, !isGap, !isEditingText else { return [] }
        var actions: [SubtitleEditorRowContextAction] = [.splitAtPlayhead, .addMarker]
        if hasMarker {
            actions.append(.deleteMarker)
        }
        actions.append(.openTypingEffectSettings)
        if hasEmphasis {
            actions.append(.removeEmphasis)
        }
        actions.append(.delete)
        return actions
    }

    static func contextActionName(
        _ action: SubtitleEditorRowContextAction,
        _ localization: AppUILocalization
    ) -> String {
        switch action {
        case .splitAtPlayhead:
            return localization.text(AppUIStrings.segmentContextMenuSplitTitle)
        case .addMarker:
            return localization.text(AppUIStrings.segmentContextMenuAddMarkerTitle)
        case .deleteMarker:
            return localization.text(AppUIStrings.segmentContextMenuDeleteMarkerTitle)
        case .addTypingEffect:
            return localization.text(AppUIStrings.segmentContextMenuAddTypingEffectTitle)
        case .removeTypingEffect:
            return localization.text(AppUIStrings.segmentContextMenuRemoveTypingEffectTitle)
        case .openTypingEffectSettings:
            return localization.text(AppUIStrings.segmentContextMenuTypingEffectTitle)
        case .setTypingEffectSpeed(let preset):
            return typingEffectSpeedName(preset, localization)
        case .removeEmphasis:
            return localization.text(AppUIStrings.segmentContextMenuRemoveEmphasisTitle)
        case .delete:
            return localization.text(AppUIStrings.segmentContextMenuDeleteTitle)
        }
    }

    /// JAM1125A01 (owner 2026-11-27): the typing-effect commands also live in
    /// the speaker popup, which a tap on the row's speaker badge opens. The
    /// row's double-tap menu is hard to reach because the caption text lane
    /// covers the row. The entry follows the speaker popup itself, which opens
    /// outside edit mode too (`SubtitleEditorSpeakerBadgeInteractionPolicy`):
    /// 375 hid it whenever the panel was read-only, so the normal-mode popup
    /// showed speakers only (owner 2026-11-27, SOLGAP1127).
    static func speakerPopupTypingEffectActions(
        isGap: Bool
    ) -> [SubtitleEditorRowContextAction] {
        guard !isGap else { return [] }
        return [.openTypingEffectSettings]
    }

    enum ContextActionRoute: Equatable {
        case openTypingEffectSettings
        case removeEmphasis
        case dispatch
    }

    static func contextActionRoute(_ action: SubtitleEditorRowContextAction) -> ContextActionRoute {
        switch action {
        case .openTypingEffectSettings: .openTypingEffectSettings
        case .removeEmphasis: .removeEmphasis
        default: .dispatch
        }
    }

    static func typingEffectSpeedName(
        _ preset: SubtitleTypingEffectSpeedPreset,
        _ localization: AppUILocalization
    ) -> String {
        switch preset {
        case .slow:
            return localization.text(AppUIStrings.typingEffectSpeedSlowTitle)
        case .normal:
            return localization.text(AppUIStrings.typingEffectSpeedNormalTitle)
        case .fast:
            return localization.text(AppUIStrings.typingEffectSpeedFastTitle)
        case .veryFast:
            return localization.text(AppUIStrings.typingEffectSpeedVeryFastTitle)
        }
    }
}

/// Attaches the context actions as named accessibility actions. Applied to the
/// row's text element only (the element a screen reader lands on); the actions
/// call the same `onContextAction` the double-tap menu calls, so Undo stays one
/// step and no second code path exists.
struct SubtitleEditorRowContextActionsModifier: ViewModifier {
    let localization: AppUILocalization
    let actions: [SubtitleEditorRowContextAction]
    let perform: (SubtitleEditorRowContextAction) -> Void

    func body(content: Content) -> some View {
        content.accessibilityActions {
            if actions.contains(.splitAtPlayhead) {
                actionButton(.splitAtPlayhead)
            }
            if actions.contains(.addMarker) {
                actionButton(.addMarker)
            }
            if actions.contains(.deleteMarker) {
                actionButton(.deleteMarker)
            }
            if actions.contains(.openTypingEffectSettings) {
                actionButton(.openTypingEffectSettings)
            }
            if actions.contains(.delete) {
                actionButton(.delete)
            }
        }
    }

    private func actionButton(
        _ action: SubtitleEditorRowContextAction
    ) -> some View {
        Button(
            SubtitleEditorRowAccessibility.contextActionName(action, localization)
        ) {
            perform(action)
        }
    }
}

extension SubtitleEditorRowView {
    var accessibilityRowState: SubtitleEditorRowAccessibility.RowState {
        SubtitleEditorRowAccessibility.RowState(
            isActive: isActive,
            isOverlapping: isTimingOverlapping,
            isLowConfidence: isLowConfidence,
            hasUnsavedChange: hasUnsavedTimingChange || hasUnsavedTextChange
        )
    }

    var accessibilityStartText: String {
        SubtitleEditorRowAccessibility.timeText(
            seconds: segment.start,
            fps: fps,
            format: editorInterfaceSettings.subtitleTimeDisplayFormat
        )
    }

    var accessibilityEndText: String {
        SubtitleEditorRowAccessibility.timeText(
            seconds: segment.end,
            fps: fps,
            format: editorInterfaceSettings.subtitleTimeDisplayFormat
        )
    }

    var accessibilityRowLabel: String {
        SubtitleEditorRowAccessibility.rowLabel(
            appUILocalization,
            displayIndex: displayIndex,
            startText: accessibilityStartText,
            endText: accessibilityEndText,
            text: draftText
        )
    }

    var accessibilityRowValue: String {
        SubtitleEditorRowAccessibility.rowValue(
            appUILocalization,
            state: accessibilityRowState
        ) ?? ""
    }

    var accessibilityContextActions: [SubtitleEditorRowContextAction] {
        SubtitleEditorRowAccessibility.contextActions(
            allowsContentEditing: allowsContentEditing,
            isGap: segment.isGap,
            isEditingText: isEditingText,
            hasMarker: !markerFramesInSegment.isEmpty,
            hasTypingEffect: subtitleTypingEffect.contains(segment.id),
            hasEmphasis: hasSubtitleEmphasis
        )
    }

    /// EMPHDS1213 stage 5: whether this line has emphasis the row menu can remove.
    var hasSubtitleEmphasis: Bool {
        !segment.isGap && !subtitleEmphasis.spans(for: segment.id).isEmpty
    }

    /// "Emphasize" in the edit menu of a selection; none on a typing-effect
    /// line, which types its words out.
    var subtitleEmphasisEditMenu: SubtitleEmphasisEditMenu? {
        guard allowsContentEditing, !segment.isGap, subtitleEmphasisBridge.isAvailable,
              !subtitleTypingEffect.contains(segment.id) else { return nil }
        let segmentID = segment.id
        let bridge = subtitleEmphasisBridge
        return SubtitleEmphasisEditMenu(localization: appUILocalization) { span in
            // The span is measured on the field's text: commit it first.
            flushPendingTextCommit()
            return bridge.applyEmphasis([(segmentID: segmentID, span: span)]) > 0
        }
    }

    /// The one entry point for the menu and the accessibility actions.
    /// Choosing the speed opens the row's speed menu; every other action goes
    /// to the editor dispatcher.
    func performRowContextAction(_ action: SubtitleEditorRowContextAction) {
        switch SubtitleEditorRowAccessibility.contextActionRoute(action) {
        case .openTypingEffectSettings:
            isTypingEffectSettingsPresented = true
        case .removeEmphasis:
            flushPendingTextCommit()
            subtitleEmphasisBridge.removeEmphasis(from: segment.id)
        case .dispatch:
            onContextAction(segment, action)
        }
    }

    /// Opens the earliest marker's memo, exactly as a tap on the flag does.
    func activateMarkerFlag() {
        guard let frame = SubtitleRowMarkerPresentationPolicy.primaryMarkerFrame(
            forMarkerFrames: markerFramesInSegment
        ) else { return }
        AutomationLogger.shared.log(
            "timeline_marker_flag_tapped",
            fields: [
                "frame": .int(frame),
                "marker_count_in_segment": .int(markerFramesInSegment.count),
                "subtitle_index": .int(displayIndex)
            ]
        )
        onMarkerFlagTap(frame)
    }

    /// The row's display-text element: one stop with the whole row's meaning,
    /// the selected trait, the select activation, and the context actions.
    func subtitleRowAccessibilityElement<Content: View>(
        _ content: Content
    ) -> some View {
        content
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(accessibilityRowLabel)
            .accessibilityValue(accessibilityRowValue)
            .accessibilityHint(
                appUILocalization.subtitleEditorA11yText(.rowHint)
            )
            .accessibilityAddTraits(
                isSelected ? [.isButton, .isSelected] : [.isButton]
            )
            .accessibilityAction {
                handleSubtitleTextTap(count: 1)
            }
            .modifier(
                SubtitleEditorRowContextActionsModifier(
                    localization: appUILocalization,
                    actions: accessibilityContextActions,
                    perform: { performRowContextAction($0) }
                )
            )
    }
}
