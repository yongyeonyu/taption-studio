import GameController
import SwiftUI

/// Owner-approved commercial-NLE UX candidate: keyboard shortcuts help.
/// A discoverable, scrollable cheat sheet listing every hardware-keyboard
/// shortcut the editor handles. Renders `KeyboardShortcutReference` so the
/// list stays a single source of truth. Shown in the Help popup's Shortcuts tab.
struct KeyboardShortcutsHelpView: View {
    var overrides: [KeyboardShortcutCatalog.Override] = []
    var projectChords: [SpecialButtonKeyChord] = []
    var onSetOverride: (String, SpecialButtonKeyChord?) -> Bool = { _, _ in false }
    var onResetAll: () -> Bool = { false }
    /// Opens the hands-on shortcut practice; nil hides its button.
    var onStartPractice: (() -> Void)? = nil

    @AppStorage(HelpKeyboardLayout.storageKey) private var keyboardLayoutRaw = HelpKeyboardLayout.apple.rawValue
    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings
    @Environment(\.appUILocalization) private var appUILocalization
    @State private var recordingActionID: String?
    @State private var shortcutMessage: String?
    /// iPhone offers the practice only with a hardware keyboard (owner 2026-11-07).
    @State private var hasHardwareKeyboard = GCKeyboard.coalesced != nil

    private var palette: EditorChromePalette { editorInterfaceSettings.palette }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text(loc(keyboardLayout == .windows ? "shortcuts.guide.introduction.windows" : "shortcuts.guide.introduction", ""))
                    .font(.system(size: TaptionTypographyMetrics.bodyFontSize))
                    .foregroundStyle(palette.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("label.keyboard_shortcuts.introduction")

                // Owner 2026-11-06: the keys read as the reader's own keyboard.
                CompactPopupSegmentedControl(
                    items: HelpKeyboardLayout.allCases,
                    selectedItem: keyboardLayout,
                    title: { loc($0.titleKey, $0.rawValue) },
                    showsPremiumBadge: { _ in false },
                    accessibilityIdentifier: { "button.keyboard_shortcuts.layout.\($0.rawValue)" },
                    onSelect: { keyboardLayoutRaw = $0.rawValue }
                )
                .accessibilityLabel(loc("help.shortcuts.layout.accessibility", "Keyboard shown in Help"))

                if let onStartPractice, Self.offersPractice(isPad: UIDevice.current.userInterfaceIdiom == .pad, hasHardwareKeyboard: hasHardwareKeyboard) {
                    TaptionPopupCommandRow(
                        title: loc("help.shortcuts.practice.start", "Practice shortcuts") + " · " + Self.practiceProgressText(),
                        systemImage: "keyboard",
                        action: onStartPractice
                    )
                    .accessibilityIdentifier("button.keyboard_shortcuts.practice")
                }

                ForEach(KeyboardShortcutCatalog.helpSections(overrides: overrides)) { section in
                    sectionView(section)
                }
                remappableShortcutSection
                if Self.showsCustomShortcutSection(for: editorInterfaceSettings) {
                    customShortcutSection
                }
            }
        }
        .background(palette.scrollSurface(replacingDark: Color.clear))
        .accessibilityIdentifier("scroll.keyboard_shortcuts")
        .onReceive(NotificationCenter.default.publisher(for: .GCKeyboardDidConnect)) { _ in
            hasHardwareKeyboard = true
        }
        .onReceive(NotificationCenter.default.publisher(for: .GCKeyboardDidDisconnect)) { _ in
            hasHardwareKeyboard = GCKeyboard.coalesced != nil
        }
        .overlay(alignment: .bottom) {
            if recordingActionID != nil {
                KeyboardShortcutCaptureView { chord in
                    guard let actionID = recordingActionID else { return }
                    guard let chord else {
                        recordingActionID = nil
                        shortcutMessage = loc("shortcuts.error.unsupported", "That key cannot be assigned.")
                        return
                    }
                    save(chord, for: actionID)
                }
                .frame(width: 2, height: 2)
                .opacity(0.01)
                .accessibilityHidden(true)
            }
        }
    }

    private var remappableShortcutSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(loc("shortcuts.section.remappable", "App shortcuts").uppercased())
                    .font(.system(size: TaptionTypographyMetrics.metadataFontSize, weight: .semibold))
                    .tracking(0.8)
                    .foregroundStyle(palette.accentPrimaryStroke)
                    .accessibilityAddTraits(.isHeader)
                Spacer()
                Button {
                    guard onResetAll() else { shortcutMessage = loc("shortcuts.error.save", "Could not save shortcuts."); return }
                    shortcutMessage = loc("shortcuts.reset_all.done", "All app shortcuts reset.")
                } label: {
                    Text(loc("shortcuts.reset_all", "Reset all"))
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("button.keyboard_shortcuts.reset_all")
            }

            Text(loc("shortcuts.guide.remappable", "Change app-wide shortcuts. Fixed editing and system keys cannot be reassigned."))
                .font(.system(size: TaptionTypographyMetrics.bodyFontSize))
                .foregroundStyle(palette.secondaryText)
                .fixedSize(horizontal: false, vertical: true)

            ForEach(KeyboardShortcutCatalog.remappableActions) { action in
                remappableActionRow(action)
            }
            if let shortcutMessage {
                Text(shortcutMessage)
                    .font(.system(size: TaptionTypographyMetrics.bodyFontSize))
                    .foregroundStyle(palette.accentWarning)
                    .accessibilityIdentifier("label.keyboard_shortcuts.message")
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("section.keyboard_shortcuts.remappable")
    }

    private func remappableActionRow(_ action: KeyboardShortcutCatalog.RemappableAction) -> some View {
        let chord = KeyboardShortcutCatalog.effectiveChord(for: action, in: overrides)
        let chordDisplay = action.id == "delete_subtitle"
            && KeyboardShortcutCatalog.override(for: action.id, in: overrides) == nil
            ? "⌫ / ⌦"
            : chord.map(KeyboardShortcutCatalog.helpDisplayString)
                ?? loc("shortcuts.unassigned", "Unassigned")
        return VStack(alignment: .leading, spacing: 7) {
            Text(loc(action.titleKey, action.titleFallback))
                .font(.system(size: TaptionTypographyMetrics.bodyFontSize, weight: .semibold))
                .foregroundStyle(palette.primaryText)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            HStack(spacing: 8) {
                keyCap(chordDisplay)
                Button {
                    shortcutMessage = loc("shortcuts.recording", "Press a shortcut with Command or Control.")
                    recordingActionID = action.id
                } label: { Text(loc("shortcuts.change", "Change")) }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("button.keyboard_shortcuts.change.\(action.id)")
                if KeyboardShortcutCatalog.override(for: action.id, in: overrides) != nil {
                    Button {
                        guard onSetOverride(action.id, nil) else { shortcutMessage = loc("shortcuts.error.save", "Could not save shortcuts."); return }
                        shortcutMessage = nil
                    } label: { Text(loc("shortcuts.reset_one", "Reset")) }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("button.keyboard_shortcuts.reset.\(action.id)")
                }
            }
            Text(loc("shortcuts.guide.\(action.shortcutID)", ""))
                .font(.system(size: TaptionTypographyMetrics.bodyFontSize))
                .foregroundStyle(palette.secondaryText)
                .fixedSize(horizontal: false, vertical: true)
            if let savedChord = KeyboardShortcutCatalog.override(for: action.id, in: overrides)?.chord,
               projectChords.contains(savedChord) {
                Text(loc("shortcuts.error.project_conflict", "That shortcut is already used by a project shortcut."))
                    .font(.system(size: TaptionTypographyMetrics.metadataFontSize))
                    .foregroundStyle(palette.accentWarning)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(TaptionDesignMetrics.standardPadding)
        .background(palette.subtleControlFill)
        .taptionSoftControlChrome(border: palette.border)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("row.keyboard_shortcuts.remappable.\(action.id)")
    }

    private func save(_ chord: SpecialButtonKeyChord, for actionID: String) {
        recordingActionID = nil
        var candidate = overrides.filter { $0.actionID != actionID }
        candidate.append(.init(actionID: actionID, chord: chord))
        if projectChords.contains(chord) {
            shortcutMessage = validationMessage(.conflictsWithProjectShortcut(
                KeyboardShortcutCatalog.displayString(for: chord)
            ))
            return
        }
        if let error = KeyboardShortcutCatalog.validationError(for: candidate) {
            shortcutMessage = validationMessage(error)
            return
        }
        guard onSetOverride(actionID, chord) else {
            shortcutMessage = loc("shortcuts.error.save", "Could not save shortcuts.")
            return
        }
        shortcutMessage = nil
    }

    private func validationMessage(_ error: KeyboardShortcutCatalog.OverrideValidationError) -> String {
        switch error {
        case .requiresCommandOrControl: return loc("shortcuts.error.command_control", "Use Command or Control for app shortcuts.")
        case .reservedSystemChord: return loc("shortcuts.error.reserved", "That key is reserved by editing or the system.")
        case .conflictsWithProjectShortcut: return loc("shortcuts.error.project_conflict", "That shortcut is already used by a project shortcut.")
        case .conflictsWithDefaultShortcut: return loc("shortcuts.error.default_conflict", "That shortcut is already used by another app action.")
        case .duplicateChord: return loc("shortcuts.error.duplicate", "That shortcut is already assigned to another action.")
        case .unsupportedAction, .duplicateAction: return loc("shortcuts.error.save", "Could not save shortcuts.")
        }
    }

    /// The "assigned shortcuts" section has no editing UI of its own, so it is
    /// shown only when the project actually holds assigned special-button keys.
    /// iPad always offers the shortcut practice; iPhone only with a hardware keyboard.
    static func offersPractice(isPad: Bool, hasHardwareKeyboard: Bool) -> Bool {
        isPad || hasHardwareKeyboard
    }

    /// "3/7": the shortcut steps whose check passed, saved per install.
    static func practiceProgressText(completed: Set<String> = HelpTourProgressStore.completedStepIDs()) -> String {
        let steps = HelpTourCatalog.shortcutPractice
        return "\(steps.filter { completed.contains($0.id) }.count)/\(steps.count)"
    }

    static func showsCustomShortcutSection(for settings: EditorInterfaceSettings) -> Bool {
        !settings.specialButtonKeyBindings.isEmpty
    }

    private var customShortcutSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(loc("shortcuts.section.custom", "Custom shortcuts").uppercased())
                .font(.system(
                    size: TaptionTypographyMetrics.metadataFontSize,
                    weight: .semibold
                ))
                .tracking(0.8)
                .foregroundStyle(palette.accentPrimaryStroke)
                .accessibilityAddTraits(.isHeader)

            Text(loc("shortcuts.guide.custom", ""))
                .font(.system(size: TaptionTypographyMetrics.bodyFontSize))
                .foregroundStyle(palette.secondaryText)
                .fixedSize(horizontal: false, vertical: true)

            ForEach(editorInterfaceSettings.specialButtonKeyBindings) { binding in
                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 4) {
                        keyCap(KeyboardShortcutCatalog.helpDisplayString(for: binding.chord))
                    }

                    Text(
                        appUILocalization.text(
                            key: binding.action.localizationKey,
                            source: binding.action.fallbackLabel
                        )
                    )
                    .font(.system(
                        size: TaptionTypographyMetrics.bodyFontSize,
                        weight: .regular
                    ))
                    .foregroundStyle(palette.primaryText)
                    .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("section.keyboard_shortcuts.custom")
    }

    private func sectionView(_ section: KeyboardShortcutReference.Section) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(loc(section.localizationKey, section.fallbackTitle).uppercased())
                .font(.system(
                    size: TaptionTypographyMetrics.metadataFontSize,
                    weight: .semibold
                ))
                .tracking(0.8)
                .foregroundStyle(palette.accentPrimaryStroke)
                .accessibilityAddTraits(.isHeader)
            ForEach(section.entries) { entry in
                entryRow(entry)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("section.keyboard_shortcuts.\(section.id)")
    }

    private func entryRow(_ entry: KeyboardShortcutReference.Entry) -> some View {
        let isRemapped = KeyboardShortcutCatalog.remappableActions.contains { action in
            action.shortcutID == entry.id
                && KeyboardShortcutCatalog.override(for: action.id, in: overrides) != nil
        }
        return VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 4) {
                ForEach(Array(entry.keys.enumerated()), id: \.offset) { _, key in
                    keyCap(key)
                }
            }

            Text(loc(entry.localizationKey, entry.fallbackLabel))
                .font(.system(
                    size: TaptionTypographyMetrics.bodyFontSize,
                    weight: .semibold
                ))
                .foregroundStyle(palette.primaryText)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            Text(loc(entry.descriptionLocalizationKey, ""))
                .font(.system(size: TaptionTypographyMetrics.bodyFontSize))
                .foregroundStyle(palette.secondaryText)
                .fixedSize(horizontal: false, vertical: true)
            if isRemapped {
                Text(loc("shortcuts.guide.effective", "The keys shown above are the current app assignments."))
                    .font(.system(size: TaptionTypographyMetrics.metadataFontSize))
                    .foregroundStyle(palette.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(TaptionDesignMetrics.standardPadding)
        .background(palette.subtleControlFill)
        .taptionSoftControlChrome(border: palette.border)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("row.keyboard_shortcuts.\(entry.id)")
    }

    private var keyboardLayout: HelpKeyboardLayout {
        HelpKeyboardLayout(rawValue: keyboardLayoutRaw) ?? .apple
    }

    private func keyCap(_ key: String) -> some View {
        Text(keyboardLayout.display(key))
            .font(.system(
                size: TaptionTypographyMetrics.timecodeFontSize,
                weight: .semibold,
                design: .monospaced
            ))
            .foregroundStyle(palette.primaryText)
            .padding(.horizontal, 7)
            .frame(minWidth: 26, minHeight: 26)
            .background(palette.subtleControlFill)
            .clipShape(
                RoundedRectangle(
                    cornerRadius: TaptionDesignMetrics.microCornerRadius,
                    style: .continuous
                )
            )
    }

    private func loc(_ key: String, _ fallback: String) -> String {
        appUILocalization.text(key: key, source: fallback)
    }
}

private struct KeyboardShortcutCaptureView: UIViewRepresentable {
    let onCapture: (SpecialButtonKeyChord?) -> Void

    func makeUIView(context: Context) -> KeyboardShortcutCaptureResponder {
        let view = KeyboardShortcutCaptureResponder()
        view.onCapture = onCapture
        DispatchQueue.main.async { _ = view.becomeFirstResponder() }
        return view
    }

    func updateUIView(_ uiView: KeyboardShortcutCaptureResponder, context: Context) {
        uiView.onCapture = onCapture
        if !uiView.isFirstResponder { DispatchQueue.main.async { _ = uiView.becomeFirstResponder() } }
    }
}

private final class KeyboardShortcutCaptureResponder: UIView {
    var onCapture: ((SpecialButtonKeyChord?) -> Void)?
    override var canBecomeFirstResponder: Bool { true }

    override func pressesBegan(_ presses: Set<UIPress>, with event: UIPressesEvent?) {
        guard let key = presses.first?.key else { return }
        let keyInput: String
        switch key.keyCode {
        case .keyboardLeftArrow: keyInput = "leftArrow"
        case .keyboardRightArrow: keyInput = "rightArrow"
        case .keyboardUpArrow: keyInput = "upArrow"
        case .keyboardDownArrow: keyInput = "downArrow"
        case .keyboardSpacebar: keyInput = "space"
        case .keyboardEscape: keyInput = "escape"
        case .keyboardReturnOrEnter, .keypadEnter: keyInput = "return"
        case .keyboardTab: keyInput = "tab"
        case .keyboardDeleteOrBackspace: keyInput = "backspace"
        case .keyboardF2: keyInput = "f2"
        default:
            let chars = key.charactersIgnoringModifiers
            guard !chars.isEmpty else { return }
            guard chars.count == 1 else {
                onCapture?(nil)
                return
            }
            keyInput = chars
        }
        var modifiers = Set<SpecialButtonKeyModifier>()
        if key.modifierFlags.contains(.command) { modifiers.insert(.command) }
        if key.modifierFlags.contains(.control) { modifiers.insert(.control) }
        if key.modifierFlags.contains(.alternate) { modifiers.insert(.option) }
        if key.modifierFlags.contains(.shift) { modifiers.insert(.shift) }
        onCapture?(SpecialButtonKeyChord(keyInput: keyInput, modifiers: modifiers))
    }
}
