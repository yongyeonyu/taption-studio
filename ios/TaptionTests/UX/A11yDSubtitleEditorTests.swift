import Foundation
import Testing
@testable import Taption

/// CMP015C-D: VoiceOver / Switch Control / Voice Control support for the
/// subtitle editor and the Caption Style surfaces. Wording, ordering and
/// availability are proven through the production builder; the view wiring is
/// proven by source contracts. Physical VoiceOver is NOT proven by this suite.
struct A11yDSubtitleEditorTests {
    private let english = AppUILocalization.english

    // MARK: Row label and value

    @Test func rowLabelCarriesIndexTimeRangeAndText() {
        let label = SubtitleEditorRowAccessibility.rowLabel(
            english,
            displayIndex: 12,
            startText: "00:01.20",
            endText: "00:03.00",
            text: "Hello there"
        )
        #expect(label == "Subtitle 12, 00:01.20 to 00:03.00: Hello there")
    }

    @Test func multilineTextIsSpokenAsOneLine() {
        let label = SubtitleEditorRowAccessibility.rowLabel(
            english,
            displayIndex: 3,
            startText: "00:00.00",
            endText: "00:02.00",
            text: "first line\n  second line \n\nthird"
        )
        #expect(label.hasSuffix(": first line second line third"))
        #expect(!label.contains("\n"))
    }

    @Test func subtitleTextThatLooksLikeAPlaceholderIsSpokenAsTyped() {
        let label = SubtitleEditorRowAccessibility.rowLabel(
            english,
            displayIndex: 1,
            startText: "S",
            endText: "E",
            text: "keep {start} and {end} and {number}"
        )
        #expect(label == "Subtitle 1, S to E: keep {start} and {end} and {number}")
    }

    @Test func emptyTextAndSilenceHaveTheirOwnWording() {
        let empty = SubtitleEditorRowAccessibility.rowLabel(
            english, displayIndex: 4, startText: "a", endText: "b", text: " \n "
        )
        #expect(empty == "Subtitle 4, a to b: empty")
        let silence = SubtitleEditorRowAccessibility.rowLabel(
            english, displayIndex: 5, startText: "a", endText: "b", text: "", isGap: true
        )
        #expect(silence == "Silence 5, a to b")
    }

    @Test func rowValueSpeaksStatesInOrderAndNeverRawEnumWords() {
        typealias State = SubtitleEditorRowAccessibility.RowState
        func value(_ state: State) -> String? {
            SubtitleEditorRowAccessibility.rowValue(english, state: state)
        }
        #expect(value(State()) == nil)
        #expect(value(State(isActive: true)) == "active")
        #expect(value(State(isOverlapping: true)) == "overlapping another subtitle")
        #expect(
            value(State(
                isActive: true,
                isOverlapping: true,
                isLowConfidence: true,
                hasUnsavedChange: true
            )) == "active, overlapping another subtitle, low recognition confidence, unsaved changes"
        )
        // The old value was the bare enum word on every row.
        for state in [State(), State(isActive: true), State(isOverlapping: true)] {
            let spoken = value(state) ?? ""
            #expect(spoken != "ok")
            #expect(spoken != "overlap")
            #expect(spoken != "active overlap")
        }
        // The device lane that finds the playhead row matches a value that
        // starts with "active".
        #expect(
            (value(State(isActive: true, isOverlapping: true)) ?? "").hasPrefix("active")
        )
    }

    @Test func timeTextFollowsTheDisplaySettingWithCentiseconds() {
        #expect(
            SubtitleEditorRowAccessibility.timeText(seconds: 1.2, fps: 30, format: .clock)
                == "00:01.20"
        )
        #expect(
            SubtitleEditorRowAccessibility.timeText(seconds: 1.0, fps: 30, format: .frame)
                == "30"
        )
        #expect(
            SubtitleEditorRowAccessibility.timeRangeValue(
                english, startText: "00:01.20", endText: "00:03.00"
            ) == "start 00:01.20, end 00:03.00"
        )
    }

    // MARK: Control wording

    @Test func deleteAndAddControlsAreNamedAndNeverAbbreviated() {
        #expect(
            SubtitleEditorRowAccessibility.deleteLabel(english, displayIndex: 7, isSilence: false)
                == "Delete subtitle 7"
        )
        #expect(
            SubtitleEditorRowAccessibility.deleteLabel(english, displayIndex: 7, isSilence: true)
                == "Delete silence 7"
        )
        #expect(SubtitleEditorRowAccessibility.addButtonValue(english, state: .enabled) == nil)
        let readOnly = SubtitleEditorRowAccessibility.addButtonValue(english, state: .rowReadOnly)
        let notSilence = SubtitleEditorRowAccessibility.addButtonValue(english, state: .notSilenceRow)
        #expect(readOnly == "Unavailable while the list is read-only")
        #expect(notSilence == "Unavailable")
        for state in SubtitleEditorSilenceAddState.allCases {
            #expect(
                SubtitleEditorRowAccessibility.addButtonValue(english, state: state)
                    != state.rawValue
            )
        }
    }

    @Test func markerValueUsesSingularAndPlural() {
        #expect(SubtitleEditorRowAccessibility.markerValue(english, count: 1) == "1 marker")
        #expect(SubtitleEditorRowAccessibility.markerValue(english, count: 3) == "3 markers")
    }

    @Test func panelStatusAndScrollbarValueAreCatalogText() {
        #expect(
            SubtitleEditorRowAccessibility.panelStatus(english, allowsEditing: true)
                == "Editing enabled"
        )
        #expect(
            SubtitleEditorRowAccessibility.panelStatus(english, allowsEditing: false)
                == "Read only. Zoom to the triangle scale to edit"
        )
        #expect(SubtitleEditorRowAccessibility.scrollbarValue(english, progress: 0.426) == "42 percent")
        #expect(SubtitleEditorRowAccessibility.scrollbarValue(english, progress: -1) == "0 percent")
        #expect(SubtitleEditorRowAccessibility.scrollbarValue(english, progress: 9) == "100 percent")
    }

    // MARK: Context actions

    @Test func contextActionsMatchTheDoubleTapMenuGate() {
        func actions(
            editing: Bool = true,
            gap: Bool = false,
            typing: Bool = false,
            marker: Bool = false
        ) -> [SubtitleEditorRowContextAction] {
            SubtitleEditorRowAccessibility.contextActions(
                allowsContentEditing: editing,
                isGap: gap,
                isEditingText: typing,
                hasMarker: marker
            )
        }
        #expect(actions() == [.splitAtPlayhead, .addMarker, .openTypingEffectSettings, .delete])
        #expect(actions(marker: true) == [.splitAtPlayhead, .addMarker, .deleteMarker, .openTypingEffectSettings, .delete])
        // JAM1125A01: one entry opens the typing-effect settings, with or
        // without the effect; the settings popup lists the commands.
        #expect(
            SubtitleEditorRowAccessibility.contextActions(
                allowsContentEditing: true, isGap: false, isEditingText: false,
                hasMarker: false, hasTypingEffect: true
            ) == [.splitAtPlayhead, .addMarker, .openTypingEffectSettings, .delete]
        )
        #expect(SubtitleTypingEffectSettingsMenuPolicy.actions(isEnabled: false) == [.addTypingEffect])
        #expect(
            SubtitleTypingEffectSettingsMenuPolicy.actions(isEnabled: true)
                == [.removeTypingEffect, .setTypingEffectSpeed(.slow), .setTypingEffectSpeed(.normal),
                    .setTypingEffectSpeed(.fast), .setTypingEffectSpeed(.veryFast)]
        )
        #expect(
            SubtitleEditorRowAccessibility.contextActionName(.openTypingEffectSettings, english) == "Typing effect"
        )
        #expect(
            SubtitleEditorRowAccessibility.contextActionName(.addTypingEffect, english) == "Add typing effect"
        )
        #expect(
            SubtitleEditorRowAccessibility.contextActionName(.setTypingEffectSpeed(.veryFast), english) == "Very fast"
        )
        // The speaker popup offers the same entry under the row menu's gate.
        #expect(
            SubtitleEditorRowAccessibility.speakerPopupTypingEffectActions(isGap: false)
                == [.openTypingEffectSettings]
        )
        // The entry follows the speaker popup, which also opens outside edit
        // mode: a read-only panel still offers it on a caption row (375 hid it).
        #expect(
            SubtitleEditorSpeakerBadgeInteractionPolicy.isAvailable(showsSpeakerIcon: true, isGap: false)
                == !SubtitleEditorRowAccessibility.speakerPopupTypingEffectActions(isGap: false).isEmpty
        )
        #expect(SubtitleEditorRowAccessibility.speakerPopupTypingEffectActions(isGap: true).isEmpty)
        // Opening the settings stays in the row; every command is dispatched.
        #expect(
            SubtitleEditorRowAccessibility.contextActionRoute(.openTypingEffectSettings) == .openTypingEffectSettings
        )
        #expect(SubtitleEditorRowAccessibility.contextActionRoute(.setTypingEffectSpeed(.fast)) == .dispatch)
        #expect(SubtitleEditorRowAccessibility.contextActionRoute(.addTypingEffect) == .dispatch)
        #expect(SubtitleEditorRowAccessibility.contextActionRoute(.delete) == .dispatch)
        // A timeline segment's icon sends its commands to ContentView.
        let segmentID = UUID()
        for (action, command) in [
            (SubtitleEditorRowContextAction.addTypingEffect, SubtitleTypingEffectCommandNotification.Command.setEnabled(true)),
            (.removeTypingEffect, .setEnabled(false)),
            (.setTypingEffectSpeed(.fast), .setSpeed(1.5))
        ] {
            let info = SubtitleTypingEffectCommandNotification.userInfo(segmentID: segmentID, action: action)
            #expect(
                SubtitleTypingEffectCommandNotification.payload(from: info)
                    == .init(segmentID: segmentID, command: command)
            )
        }
        #expect(SubtitleTypingEffectTimelineBadgeMetrics.showsBadge(hasTypingEffect: true, blockWidth: 80))
        #expect(!SubtitleTypingEffectTimelineBadgeMetrics.showsBadge(hasTypingEffect: false, blockWidth: 80))
        #expect(!SubtitleTypingEffectTimelineBadgeMetrics.showsBadge(hasTypingEffect: true, blockWidth: 20))
        #expect(actions(editing: false).isEmpty)
        #expect(actions(gap: true).isEmpty)
        #expect(actions(typing: true).isEmpty)
        #expect(
            SubtitleEditorRowAccessibility.contextActionName(.splitAtPlayhead, english)
                == "Split at playhead"
        )
        #expect(
            SubtitleEditorRowAccessibility.contextActionName(.addMarker, english) == "Add marker"
        )
        #expect(
            SubtitleEditorRowAccessibility.contextActionName(.deleteMarker, english)
                == "Delete marker"
        )
        #expect(
            SubtitleEditorRowAccessibility.contextActionName(.delete, english)
                == "Delete subtitle"
        )
    }

    // MARK: Catalog

    @Test func everyCopyIsAuthoredInEnglishAndKoreanWithMatchingPlaceholders() throws {
        let data = try Data(contentsOf: repositoryRoot().appendingPathComponent("Language/screens/a11y_d.json"))
        let root = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
        let entries = try #require(root["entries"] as? [[String: Any]])
        var byKey: [String: [String: Any]] = [:]
        for entry in entries {
            byKey[try #require(entry["key"] as? String)] = entry
        }
        #expect(byKey.count == entries.count)
        #expect(Set(byKey.keys) == Set(SubtitleEditorAccessibilityCopy.all.map(\.key)))
        #expect(Set(SubtitleEditorAccessibilityCopy.all.map(\.key)).count == SubtitleEditorAccessibilityCopy.all.count)
        for copy in SubtitleEditorAccessibilityCopy.all {
            let entry = try #require(byKey[copy.key])
            #expect(entry["eng"] as? String == copy.english)
            #expect(entry["source"] as? String == copy.english)
            #expect(entry["variable"] as? String == copy.key)
            let korean = try #require(entry["kor"] as? String)
            #expect(!korean.isEmpty && korean != "N/A")
            #expect(placeholders(in: korean) == placeholders(in: copy.english))
            // Korean must not be the English text pasted back.
            #expect(korean != copy.english)
        }
    }

    // MARK: Source contracts

    @Test func rowWiringPreservesIdentifiersAndAddsTheAccessibilityElement() throws {
        let components = try sourceFile("Taption/UI/Release/SubtitleEditorRowComponents.swift")
        let rowView = try sourceFile("Taption/UI/Release/SubtitleEditorRowView.swift")
        let accessibility = try sourceFile("Taption/UI/Release/SubtitleEditorRowAccessibility.swift")
        for identifier in [
            #"label.subtitle_segment_text.\(displayIndex)"#,
            #"field.subtitle_segment_text.\(displayIndex)"#,
            #"button.subtitle_segment_select.\(displayIndex)"#,
            #"button.subtitle_gap_start_select.\(displayIndex)"#,
            #"button.subtitle_gap_end_select.\(displayIndex)"#,
            #"button.subtitle_segment_marker_flag.\(displayIndex)"#,
            #"warning.subtitle_segment.\(displayIndex)"#,
            #"button.subtitle_row.speaker_badge.\(displayIndex).\(lineIndex)"#,
            "popover.subtitle_warning"
        ] {
            #expect(components.contains(identifier), "missing \(identifier)")
        }
        #expect(rowView.contains(#"row.subtitle_segment.\(displayIndex)"#))
        // The display lines are one element named by the row.
        #expect(components.contains("subtitleRowAccessibilityElement(subtitleEditorDisplayText)"))
        #expect(accessibility.contains(".accessibilityElement(children: .ignore)"))
        #expect(accessibility.contains("isSelected ? [.isButton, .isSelected] : [.isButton]"))
        #expect(accessibility.contains("handleSubtitleTextTap(count: 1)"))
        // The raw English enum value and the abbreviation are gone.
        #expect(!rowView.contains("rowAccessibilityValue"))
        #expect(!components.contains(".accessibilityValue(state.rawValue)"))
        #expect(!components.contains("AppUIStrings.silenceSegmentDeleteTitle"))
        #expect(!components.contains(".accessibilityLabel(AppUIStrings.selectSubtitleRowTitle)"))
    }

    @Test func contextActionsAreNamedActionsThatCallTheSameCallback() throws {
        let accessibility = try sourceFile("Taption/UI/Release/SubtitleEditorRowAccessibility.swift")
        let rowView = try sourceFile("Taption/UI/Release/SubtitleEditorRowView.swift")
        let modifier = try sourceSlice(
            accessibility,
            from: "struct SubtitleEditorRowContextActionsModifier",
            to: "extension SubtitleEditorRowView"
        )
        #expect(modifier.contains(".accessibilityActions"))
        for action in [".splitAtPlayhead", ".addMarker", ".deleteMarker", ".delete"] {
            #expect(modifier.contains("actionButton(\(action))"), "missing \(action)")
        }
        // Same handler the double-tap confirmation menu calls, so Undo stays
        // a single step and no second code path exists.
        // JAM1125A01: through the row's one entry point, which opens the
        // typing settings and dispatches every other action to `onContextAction`.
        #expect(accessibility.contains("perform: { performRowContextAction($0) }"))
        #expect(accessibility.contains("onContextAction(segment, action)"))
        #expect(rowView.contains("performRowContextAction(.openTypingEffectSettings)"))
        #expect(rowView.contains("onAction: { performRowContextAction($0) }"))
        for call in [
            "onContextAction(segment, .splitAtPlayhead)",
            "onContextAction(segment, .addMarker)",
            "onContextAction(segment, .deleteMarker)",
            "onContextAction(segment, .delete)"
        ] {
            #expect(rowView.contains(call), "double-tap menu lost \(call)")
        }
        // The double-tap gesture itself is untouched.
        #expect(rowView.contains("onTapGesture(count: 2)"))
        #expect(rowView.contains("isContextActionDialogPresented = true"))
    }

    @Test func markerFlagIsAButtonWithCountAndDeleteAction() throws {
        let components = try sourceFile("Taption/UI/Release/SubtitleEditorRowComponents.swift")
        let flag = try sourceSlice(
            components,
            from: "var markerFlagBadge: some View",
            to: "var markerFlagColor: Color"
        )
        #expect(flag.contains(".accessibilityAddTraits(.isButton)"))
        #expect(flag.contains("SubtitleEditorRowAccessibility.markerValue("))
        #expect(flag.contains("activateMarkerFlag()"))
        #expect(flag.contains("segmentContextMenuDeleteMarkerTitle"))
        #expect(flag.contains("isMarkerDeleteDialogPresented = true"))
        // The gesture the sighted user has is still there.
        #expect(flag.contains("LongPressGesture(minimumDuration: 0.45)"))
    }

    @Test func warningPopoverNoLongerRepeatsItsOwnText() throws {
        let components = try sourceFile("Taption/UI/Release/SubtitleEditorRowComponents.swift")
        let popover = try sourceSlice(
            components,
            from: "struct SubtitleEditorRowWarningPopover",
            to: "private func warningContent"
        )
        #expect(popover.contains(".accessibilityElement(children: .combine)"))
        #expect(!popover.contains(".accessibilityValue("))
        let trigger = try sourceSlice(
            components,
            from: "var subtitleWarningTriangleButton: some View",
            to: "var subtitleWarningTriangleIcon"
        )
        #expect(trigger.contains("subtitleEditorA11yText(.warningHint)"))
    }

    @Test func panelWiringCoversReadOnlyRowsFilterSearchAndProofreading() throws {
        let panel = try sourceFile("Taption/UI/Release/SubtitleEditorPanelView.swift")
        let readOnly = try sourceSlice(
            panel,
            from: "if !allowsEditing && !allowsSpeakerBadgeInteraction && !allowsTimeTagInteraction {",
            to: ".zIndex(segment.id == highlightFullTextOverlaySubtitleID ? 1 : 0)"
        )
        #expect(readOnly.contains("readOnlyRowAccessibilityLabel("))
        #expect(readOnly.contains("isSelected ? [.isButton, .isSelected] : [.isButton]"))
        #expect(readOnly.contains(".accessibilityAction {"))
        #expect(readOnly.contains(#"row.subtitle_segment.\(displayIndex)"#))
        #expect(!readOnly.contains("selectSubtitleRowTitle"))
        #expect(panel.contains("SubtitleEditorRowAccessibility.panelStatus("))
        #expect(!panel.contains(#""Editing enabled" :"#))
        #expect(panel.contains(#"menu.subtitle_editor.speaker_filter"#))
        let option = try sourceSlice(
            panel,
            from: "private func speakerFilterOptionButton(",
            to: "private var speakerFilterButtonFrameReporter"
        )
        #expect(option.contains(".accessibilityAddTraits(isSelected ? .isSelected : [])"))
        #expect(!option.contains(".accessibilityValue(count.formatted())"))
        #expect(panel.contains(".accessibilityAddTraits(.isModal)"))
        #expect(panel.contains("isSpeakerFilterMenuPresented = false"))
        #expect(panel.contains("AccessibilityNotification.Announcement("))
        #expect(panel.contains("subtitleEditorA11yText(.searchResultHint)"))
        #expect(panel.contains("subtitleEditorA11yText(.closeHint)"))
        #expect(panel.contains("subtitleEditorA11yText(.searchHint)"))
        // Proofreading scrim is hidden, popup is modal with an escape action.
        let overlay = try sourceSlice(
            panel,
            from: "private func proofreadingOverlay(",
            to: "private func applyProofreadingWord"
        )
        #expect(overlay.contains(".accessibilityHidden(true)"))
        let popup = try sourceFile(
            "Taption/UI/Release/Features/SubtitleProofreading/SubtitleProofreadingPopupView.swift"
        )
        #expect(popup.contains(".accessibilityAddTraits(.isModal)"))
        #expect(popup.contains(".accessibilityAction(.escape)"))
    }

    @Test func scrollbarMarkerPreviewAndPremiumTabUseCatalogText() throws {
        let scroll = try sourceFile("Taption/UI/Release/SubtitleEditorViewportAndScrollSupport.swift")
        #expect(!scroll.contains(#""\(Int(progress * 100)) percent""#))
        #expect(scroll.contains("SubtitleEditorRowAccessibility.scrollbarValue("))
        #expect(scroll.contains("accessibilityLocalization = appUILocalization"))
        #expect(scroll.contains("accessibilityAdjustable") || scroll.contains("accessibilityTraits = .adjustable"))
        let preview = try sourceFile("Taption/UI/Release/SubtitleEditorMarkerPreviewPopupView.swift")
        #expect(preview.contains(".accessibilityAddTraits(marker != nil ? .isButton : [])"))
        #expect(preview.contains(#"popup.subtitle_editor_marker_preview"#))
        let shared = try sourceFile("Taption/UI/Common/SharedEditorPopupViews.swift")
        #expect(shared.contains("settingsSubtitleSaveFormatPremiumLockedTitle"))
        #expect(shared.contains(".accessibilityAddTraits(isSelected ? [.isSelected] : [])"))
    }

    @Test func styleSurfacesHideScrimsAndOfferModalActions() throws {
        let style = try sourceFile("Taption/UI/Release/SubtitleStylePanelView.swift")
        let confirm = try sourceSlice(
            style,
            from: "if isSaveConfirmationPresented {",
            to: ".task {"
        )
        #expect(confirm.contains(".accessibilityHidden(true)"))
        #expect(confirm.contains(".accessibilityAddTraits(.isHeader)"))
        #expect(confirm.contains(".accessibilityAddTraits(.isModal)"))
        #expect(confirm.contains("subtitleEditorA11yText(.saveConfirmDiscard)"))
        #expect(confirm.contains("subtitleEditorA11yText(.saveConfirmKeepEditing)"))
        // Escape keeps the edits; only the named Discard action discards.
        let escape = try sourceSlice(String(confirm), from: ".accessibilityAction(.escape)", to: ".zIndex(100)")
        #expect(escape.contains("isSaveConfirmationPresented = false"))
        #expect(!escape.contains("cancelAndDismiss()"))
        #expect(style.contains(".accessibilityLabel(title)"))
        #expect(style.contains("subtitleEditorA11yText("))
        #expect(style.contains(".accessibilityAddTraits("))

        let presets = try sourceFile("Taption/UI/Release/SubtitleStylePanelView+Presets.swift")
        #expect(presets.contains(".presetDeleteLabel"))
        #expect(presets.contains(".presetApplyLabel"))
        #expect(presets.contains("AccessibilityNotification.Announcement("))
        #expect(presets.contains(".accessibilityAddTraits(.isModal)"))
        #expect(presets.contains(#"button.subtitle_style.presets.delete"#))

        let export = try sourceFile("Taption/UI/Release/SubtitleStylePanelView+Export.swift")
        #expect(export.contains("accessibilityReduceMotion"))
        #expect(export.contains(".accessibilityAddTraits(.isHeader)"))
        #expect(export.contains(".accessibilityAddTraits(.isModal)"))
        #expect(export.contains(".accessibilityAction(.escape, onDismiss)"))
        #expect(export.contains("AppUIStrings.chapterExportCloseTitle"))
        #expect(export.contains(#"menu.subtitle_style.footer_export"#))
    }

    @Test func textInputIsNamedWithoutChangingItsIdentifier() throws {
        let components = try sourceFile("Taption/UI/Release/SubtitleEditorRowComponents.swift")
        let field = try sourceSlice(
            components,
            from: "CMP015C-D A11Y-14",
            to: "} else {"
        )
        #expect(field.contains(".textFieldLabel"))
        #expect(field.contains(".textFieldHint"))
        #expect(field.contains(#"field.subtitle_segment_text.\(displayIndex)"#))
    }

    // MARK: Helpers

    private func placeholders(in text: String) -> [String] {
        var result: [String] = []
        var current = ""
        var isOpen = false
        for character in text {
            if character == "{" {
                isOpen = true
                current = ""
            } else if character == "}" && isOpen {
                result.append(current)
                isOpen = false
            } else if isOpen {
                current.append(character)
            }
        }
        return result.sorted()
    }

    private func repositoryRoot() -> URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
    }

    private func sourceFile(_ relativePath: String) throws -> String {
        try String(
            contentsOf: repositoryRoot()
                .appendingPathComponent("ios")
                .appendingPathComponent(relativePath),
            encoding: .utf8
        )
    }

    private func sourceSlice(
        _ source: String,
        from startNeedle: String,
        to endNeedle: String
    ) throws -> Substring {
        let start = try #require(source.range(of: startNeedle))
        let end = try #require(
            source.range(of: endNeedle, range: start.upperBound..<source.endIndex)
        )
        return source[start.lowerBound..<end.lowerBound]
    }
}
