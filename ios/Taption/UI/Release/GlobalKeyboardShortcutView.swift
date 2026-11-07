import SwiftUI
import UIKit

extension Notification.Name {
    static let taptionHardwareKeyboardActivity = Notification.Name(
        "com.taption.studio.hardware-keyboard-activity"
    )
    static let taptionSubtitleSliceShortcutRequested = Notification.Name(
        "com.taption.studio.subtitle-slice-shortcut-requested"
    )
    static let taptionSubtitleMergeShortcutRequested = Notification.Name(
        "com.taption.studio.subtitle-merge-shortcut-requested"
    )
    static let taptionAdvanceSubtitleEditingRequested = Notification.Name(
        "com.taption.studio.advance-subtitle-editing-requested"
    )
    static let taptionSubtitleUndoRequested = Notification.Name(
        "com.taption.studio.subtitle-undo-requested"
    )
    static let taptionSubtitleRedoRequested = Notification.Name(
        "com.taption.studio.subtitle-redo-requested"
    )
    static let taptionNLEClipKeyboardCommandRequested = Notification.Name(
        "com.taption.studio.nle-clip-keyboard-command-requested"
    )
    static let taptionRemappableKeyboardShortcutRequested = Notification.Name(
        "com.taption.studio.remappable-keyboard-shortcut-requested"
    )
}

nonisolated enum NLEClipKeyboardCommand: String, Equatable, Sendable {
    case splitAtPlayhead
    case trimLeadingToPlayhead
    case trimTrailingToPlayhead
    case movePrevious
    case moveNext

    static let allTestRawValues = [
        splitAtPlayhead.rawValue,
        trimLeadingToPlayhead.rawValue,
        trimTrailingToPlayhead.rawValue,
        movePrevious.rawValue,
        moveNext.rawValue
    ]
}

struct GlobalKeyboardShortcutView: UIViewRepresentable {
    @Environment(\.appUILocalization) private var appUILocalization
    let isEditing: Bool
    let isPlaying: Bool
    let editorModeDescription: String
    let suppressesFocusAcquisitionForKeyboardDismissal: Bool
    var keyboardLifecycleID: UUID?
    var firstResponderProbe: () -> GlobalKeyboardFirstResponderProbe = {
        .unavailable
    }

    var onPlayPause: () -> Void
    var onDeleteSelected: () -> Void
    var onEditSelected: () -> Void
    var onAdjustStart: (_ push: Bool, _ frameCount: Int) -> Void
    var onAdjustEnd: (_ push: Bool, _ frameCount: Int) -> Void
    var onStepFrame: (_ steps: Int) -> Void
    var onJumpBackward: () -> Void
    var onJumpForward: () -> Void
    var onMoveUp: () -> Void
    var onMoveDown: () -> Void
    var onRequestSubtitleOverwrite: (_ targetPrevious: Bool) -> Void = { _ in }
    var onTabPressed: () -> Void
    var onEscapePressed: () -> Void = {}
    var isSubtitleSplitPopupPresented = false
    var onAdjustSubtitleSplitPlayhead: (_ delta: Int) -> Void = { _ in }
    var onConfirmSubtitleSplit: () -> Void = {}
    var isSubtitleMergePopupPresented = false
    var onNavigateSubtitleMergePopup: (_ horizontal: Int, _ vertical: Int) -> Void = { _, _ in }
    var onConfirmSubtitleMergePopup: () -> Void = {}
    var performMergePopupFocusHandoff: ((_ claimFocus: () -> Bool) -> Bool)?
    // Owner-approved commercial-NLE UX candidate: user timeline markers.
    var onToggleMarker: () -> Void = {}
    var onJumpToAdjacentMarker: (_ forward: Bool) -> Void = { _ in }
    var onNLEClipCommand: (_ command: NLEClipKeyboardCommand) -> Void = { _ in }
    // Phase 3 (Q7): user-assigned external-keyboard shortcuts firing special-button
    // actions. Empty by default, so the built-in shortcuts above are unchanged.
    var specialButtonKeyBindings: [SpecialButtonKeyBinding] = []
    var keyboardShortcutOverrides: [KeyboardShortcutCatalog.Override] = []
    var onRemappableShortcut: (_ actionID: String) -> Void = { _ in }
    var onSpecialButtonShortcut: (_ button: SpecialButtonCatalog) -> Void = { _ in }

    func makeUIView(context: Context) -> GlobalKeyboardShortcutResponder {
        let _ = logKeyboardLifecycleFunction()
        let view = GlobalKeyboardShortcutResponder()
        view.backgroundColor = .clear
        view.suppressesFocusAcquisitionForKeyboardDismissal =
            suppressesFocusAcquisitionForKeyboardDismissal
        view.keyboardLifecycleID = keyboardLifecycleID
        return view
    }

    func updateUIView(_ uiView: GlobalKeyboardShortcutResponder, context: Context) {
        let _ = logKeyboardLifecycleFunction()
        if uiView.isEditingText != isEditing || uiView.isPlaying != isPlaying {
            uiView.stopRepeatForLifecycleChange()
        }
        uiView.isEditingText = isEditing
        uiView.isPlaying = isPlaying
        uiView.shortcutLocalization = appUILocalization
        uiView.editorModeDescription = editorModeDescription
        uiView.suppressesFocusAcquisitionForKeyboardDismissal =
            suppressesFocusAcquisitionForKeyboardDismissal
        uiView.keyboardLifecycleID = keyboardLifecycleID
        uiView.firstResponderProbe = firstResponderProbe
        uiView.onPlayPause = onPlayPause
        uiView.onDeleteSelected = onDeleteSelected
        uiView.onEditSelected = onEditSelected
        uiView.onAdjustStart = onAdjustStart
        uiView.onAdjustEnd = onAdjustEnd
        uiView.onStepFrame = onStepFrame
        uiView.onJumpBackward = onJumpBackward
        uiView.onJumpForward = onJumpForward
        uiView.onMoveUp = onMoveUp
        uiView.onMoveDown = onMoveDown
        uiView.onRequestSubtitleOverwrite = onRequestSubtitleOverwrite
        uiView.onTabPressed = onTabPressed
        uiView.onEscapePressed = onEscapePressed
        uiView.isSubtitleSplitPopupPresented = isSubtitleSplitPopupPresented
        uiView.onAdjustSubtitleSplitPlayhead = onAdjustSubtitleSplitPlayhead
        uiView.onConfirmSubtitleSplit = onConfirmSubtitleSplit
        uiView.isSubtitleMergePopupPresented = isSubtitleMergePopupPresented
        uiView.onNavigateSubtitleMergePopup = onNavigateSubtitleMergePopup
        uiView.onConfirmSubtitleMergePopup = onConfirmSubtitleMergePopup
        uiView.performMergePopupFocusHandoff = performMergePopupFocusHandoff
        uiView.onToggleMarker = onToggleMarker
        uiView.onJumpToAdjacentMarker = onJumpToAdjacentMarker
        uiView.onNLEClipCommand = onNLEClipCommand
        uiView.specialButtonKeyBindings = specialButtonKeyBindings
        uiView.keyboardShortcutOverrides = keyboardShortcutOverrides
        uiView.onRemappableShortcut = onRemappableShortcut
        uiView.onSpecialButtonShortcut = onSpecialButtonShortcut

        DispatchQueue.main.async {
            uiView.applyRepresentableFocusPolicy()
        }
    }

    static func dismantleUIView(_ uiView: GlobalKeyboardShortcutResponder, coordinator: ()) {
        let _ = logKeyboardLifecycleFunction()
        uiView.tearDownForDismantle()
    }
}

struct GlobalKeyboardFirstResponderProbe: Equatable {
    var shortcutResponderIsFirstResponder: Bool
    var retentionFieldIsFirstResponder: Bool
    var activeTextViewIsFirstResponder: Bool
    var isKeyboardRetentionActive: Bool

    static let unavailable = Self(
        shortcutResponderIsFirstResponder: false,
        retentionFieldIsFirstResponder: false,
        activeTextViewIsFirstResponder: false,
        isKeyboardRetentionActive: false
    )

    var resolvedOwner: String {
        if shortcutResponderIsFirstResponder {
            return "shortcut"
        }
        if retentionFieldIsFirstResponder {
            return "retention_field"
        }
        if activeTextViewIsFirstResponder {
            return "text_view"
        }
        return "none_or_system"
    }
}

enum GlobalKeyboardShortcutFocusDecision: Equatable {
    case become
    case resign
    case skip(reason: String)
}

enum GlobalKeyboardShortcutDispatchResult: Equatable {
    case handled(String)
    case ignored
}

struct GlobalKeyboardShortcutRouteInput: Equatable {
    let keyName: String
    let keyCode: UIKeyboardHIDUsage
    let modifiers: UIKeyModifierFlags
}

enum GlobalKeyboardShortcutRoutePhase: Equatable {
    case began
    case ended
    case cancelled

    var logPhase: String {
        switch self {
        case .began:
            return "began"
        case .ended:
            return "ended"
        case .cancelled:
            return "cancelled"
        }
    }
}

/// Pure, `UIView`-free classifier for the key-began routing decision.
///
/// This mirrors the exact branch structure that `handleShortcutKeyBegan`
/// used to inline, so the key -> route mapping can be exercised in tests
/// without instantiating `GlobalKeyboardShortcutResponder`.
nonisolated enum GlobalKeyboardShortcutRouteClassifier {
    static func route(
        input: GlobalKeyboardShortcutRouteInput,
        isEditing: Bool,
        overrides: [KeyboardShortcutCatalog.Override] = []
    ) -> GlobalKeyboardShortcutDispatchResult {
        let keyCode = input.keyCode
        let modifiers = input.modifiers
        let overridden = Set(overrides.map(\.actionID))

        let hasCommand = modifiers.contains(.command)
        let hasUnsupportedCommandModifier =
            !modifiers.intersection([.control, .alternate]).isEmpty
        if hasCommand, !hasUnsupportedCommandModifier {
            if keyCode == .keyboardZ {
                return modifiers.contains(.shift)
                    ? .handled("redo_subtitle_edit")
                    : .handled("undo_subtitle_edit")
            }
            if keyCode == .keyboardY, !modifiers.contains(.shift) {
                return .handled("redo_subtitle_edit")
            }
        }

        guard !isEditing else {
            return .ignored
        }

        if !overridden.contains("delete_subtitle"),
           keyCode == .keyboardDeleteOrBackspace || keyCode == .keyboardDeleteForward {
            if modifiers.intersection([.shift, .alternate, .command]).isEmpty {
                return .handled("delete_selected")
            }
        }

        if keyCode == .keyboardF2 {
            return .handled("edit_selected")
        }

        if keyCode == .keyboardTab {
            return .handled("tab")
        }

        let hasNoRelevantModifiers = modifiers.intersection([.shift, .control, .alternate, .command]).isEmpty
        let isOptionOnly = modifiers.intersection([.shift, .control, .alternate, .command]) == .alternate
        let isCommandOption = modifiers.intersection([.shift, .control, .alternate, .command]) == [.command, .alternate]

        // ⌥[ / ⌥] trim the clip and ⌘⌥← / ⌘⌥→ move it (owner 2026-11-07: they used
        // to fall through to the marker jump and the subtitle-start nudge below).
        if isOptionOnly, keyCode == .keyboardOpenBracket, !overridden.contains("trim_clip_leading") {
            return .handled("trim_clip_leading")
        }
        if isOptionOnly, keyCode == .keyboardCloseBracket, !overridden.contains("trim_clip_trailing") {
            return .handled("trim_clip_trailing")
        }
        if isCommandOption, keyCode == .keyboardLeftArrow, !overridden.contains("move_clip_previous") {
            return .handled("move_clip_previous")
        }
        if isCommandOption, keyCode == .keyboardRightArrow, !overridden.contains("move_clip_next") {
            return .handled("move_clip_next")
        }

        // Owner-approved commercial-NLE UX candidate: user timeline markers.
        if hasNoRelevantModifiers, !overridden.contains("toggle_marker"), keyCode == .keyboardM {
            return .handled("toggle_marker")
        }
        if hasNoRelevantModifiers, !overridden.contains("jump_previous_marker"), keyCode == .keyboardOpenBracket {
            return .handled("jump_previous_marker")
        }
        if hasNoRelevantModifiers, !overridden.contains("jump_next_marker"), keyCode == .keyboardCloseBracket {
            return .handled("jump_next_marker")
        }

        // Ctrl/Cmd+Arrow adjusts the start and Option+Arrow the end.
        if keyCode == .keyboardLeftArrow {
            if (modifiers.contains(.control) || modifiers.contains(.command)),
               !overridden.contains("adjust_start_pull") {
                return .handled("adjust_start_pull")
            } else if modifiers.contains(.alternate), !overridden.contains("adjust_end_pull") {
                return .handled("adjust_end_pull")
            } else if hasNoRelevantModifiers, !overridden.contains("step_frame_previous") {
                return .handled("step_frame_left")
            }
        }

        if keyCode == .keyboardRightArrow {
            if (modifiers.contains(.control) || modifiers.contains(.command)),
               !overridden.contains("adjust_start_push") {
                return .handled("adjust_start_push")
            } else if modifiers.contains(.alternate), !overridden.contains("adjust_end_push") {
                return .handled("adjust_end_push")
            } else if hasNoRelevantModifiers, !overridden.contains("step_frame_next") {
                return .handled("step_frame_right")
            }
        }

        if keyCode == .keyboardUpArrow {
            if hasNoRelevantModifiers, !overridden.contains("move_subtitle_start") {
                return .handled("move_up")
            }
        }

        if keyCode == .keyboardDownArrow {
            if hasNoRelevantModifiers, !overridden.contains("move_subtitle_end") {
                return .handled("move_down")
            }
        }

        return .ignored
    }
}

nonisolated enum GlobalKeyboardArrowHoldAccelerationPolicy {
    static let repeatDelay: TimeInterval = 0.3
    static let repeatInterval: TimeInterval = 0.025

    static func horizontalFrameStride(repeatTick: Int) -> Int {
        switch max(0, repeatTick) {
        case 0..<12:
            return 2
        case 12..<32:
            return 5
        default:
            return 10
        }
    }

    static func boundaryFrameStride(repeatTick: Int) -> Int {
        horizontalFrameStride(repeatTick: repeatTick)
    }

    static func verticalSelectionStride(repeatTick: Int) -> Int {
        switch max(0, repeatTick) {
        case 0..<12:
            return 1
        case 12..<32:
            return 2
        default:
            return 3
        }
    }

    static func splitCharacterStride(repeatTick: Int) -> Int {
        verticalSelectionStride(repeatTick: repeatTick)
    }
}

final class GlobalKeyboardShortcutResponder: UIView {
    var keyboardLifecycleID: UUID? {
        didSet {
            if oldValue != keyboardLifecycleID { stopRepeatForLifecycleChange() }
        }
    }
    var onPlayPause: (() -> Void)?
    var onDeleteSelected: (() -> Void)?
    var onEditSelected: (() -> Void)?
    var onAdjustStart: ((_ push: Bool, _ frameCount: Int) -> Void)?
    var onAdjustEnd: ((_ push: Bool, _ frameCount: Int) -> Void)?
    var onStepFrame: ((_ steps: Int) -> Void)?
    var onJumpBackward: (() -> Void)?
    var onJumpForward: (() -> Void)?
    var onMoveUp: (() -> Void)?
    var onMoveDown: (() -> Void)?
    var onRequestSubtitleOverwrite: ((_ targetPrevious: Bool) -> Void)?
    var onTabPressed: (() -> Void)?
    var onEscapePressed: (() -> Void)?
    var onAdjustSubtitleSplitPlayhead: ((_ delta: Int) -> Void)?
    var onConfirmSubtitleSplit: (() -> Void)?
    var isSubtitleSplitPopupPresented = false
    var onNavigateSubtitleMergePopup: ((_ horizontal: Int, _ vertical: Int) -> Void)?
    var onConfirmSubtitleMergePopup: (() -> Void)?
    var performMergePopupFocusHandoff: ((_ claimFocus: () -> Bool) -> Bool)?
    var isSubtitleMergePopupPresented = false
    // Owner-approved commercial-NLE UX candidate: user timeline markers.
    var onToggleMarker: (() -> Void)?
    var onJumpToAdjacentMarker: ((_ forward: Bool) -> Void)?
    var onNLEClipCommand: ((_ command: NLEClipKeyboardCommand) -> Void)?
    // Phase 3 (Q7): configurable special-button keyboard shortcuts.
    var specialButtonKeyBindings: [SpecialButtonKeyBinding] = []
    var onSpecialButtonShortcut: ((_ button: SpecialButtonCatalog) -> Void)?
    var keyboardShortcutOverrides: [KeyboardShortcutCatalog.Override] = []
    var onRemappableShortcut: ((_ actionID: String) -> Void)?
    var isEditingText = false
    var isPlaying = false
    /// Language for the ⌘-HUD `discoverabilityTitle`s. Same catalog + same
    /// localisation keys the help sheet uses.
    var shortcutLocalization: AppUILocalization = .english
    var editorModeDescription = "unknown" {
        didSet {
            if oldValue != editorModeDescription { stopRepeatForLifecycleChange() }
        }
    }
    var suppressesFocusAcquisitionForKeyboardDismissal = false
    var firstResponderProbe: () -> GlobalKeyboardFirstResponderProbe = {
        .unavailable
    }

    private var activeArrowKey: UIKeyboardHIDUsage?
    private var repeatTimer: Timer?
    private var arrowRepeatTickCount = 0
    private var lastLifecycleSignature: String?
    private var isShiftOnlyPressActive = false
    private var shiftOnlyPressWasChorded = false
    private var isEscapeChordCandidateActive = false
    private var escapeChordWasConsumed = false
    private var isDownArrowChordCandidateActive = false
    private var downArrowChordWasConsumed = false
    private var downArrowStandaloneWasDispatched = false
    private var downArrowChordTimer: Timer?
    private var playbackStopConsumedArrowKeys = Set<UIKeyboardHIDUsage>()

    var activeShortcutRepeatKeyForTesting: UIKeyboardHIDUsage? {
        activeArrowKey
    }

    var isEscapeChordCandidateActiveForTesting: Bool {
        isEscapeChordCandidateActive
    }

    override var canBecomeFirstResponder: Bool {
        return true
    }

    /// Route the responder chain past the SwiftUI hosting views, straight to
    /// the window.
    ///
    /// This overlay lives inside `EditorCanvasView`'s `.overlay`, i.e. under a
    /// `_UIHostingView`. Whenever UIKit moves first responder — either a
    /// synchronous `resignFirstResponder()` from
    /// `__UIViewWillBeRemovedFromSuperview`, or a `nextFirstResponder` search —
    /// the chain walk reaches that hosting view, and
    /// `_UIHostingView.canBecomeFirstResponder` /
    /// `_UIHostingView._didChange(toFirstResponder:)` force a *synchronous*
    /// SwiftUI attribute-graph update
    /// (`ViewGraphRootValueUpdater.responderNode` → `ViewRespondersKey`
    /// `PreferenceKey.reduce` → `GeometryReader.Child.updateValue()`).
    ///
    /// That re-evaluates the timeline `SubtitleSegmentsPanelView.body` on top of
    /// the in-flight `DisplayList.ViewUpdater.render`, and the 1 MB device main
    /// stack overflows: `EXC_BAD_ACCESS`/SIGSEGV, "Thread stack size exceeded
    /// due to excessive recursion". Five device reports, 116-127 frames on
    /// thread 0, all with the same leaf
    /// (`Taption-2026-09-19-005419/005427/011523/011719/014003.ips`).
    ///
    /// Skipping to the window keeps the hosting view out of the chain, so the
    /// responder transition never re-enters the attribute graph. Shortcut
    /// handling is unaffected — this responder consumes its own `pressesBegan`.
    override var next: UIResponder? {
        window ?? super.next
    }

    /// Binding id → the `@objc` handler on this responder.
    ///
    /// The chords themselves are NOT here — they live once in
    /// `KeyboardShortcutCatalog`. This table only says which method a catalog
    /// binding calls. `GlobalKeyboardShortcutCatalogWiringTests` asserts these
    /// keys equal `KeyboardShortcutCatalog.bindingIDs(host: .global)` exactly, so
    /// a binding added to the catalog without a selector — or a selector orphaned
    /// after a binding is deleted — fails a test instead of silently dying.
    static func selector(forBindingID id: String) -> Selector? {
        if id.hasPrefix("override.global.") {
            return #selector(remappedShortcutPressed(_:))
        }
        switch id {
        case "global.escape": return #selector(escapePressed)
        case "global.undo": return #selector(undoSubtitleEditPressed)
        case "global.redo": return #selector(redoSubtitleEditPressed)
        case "global.redo_alias": return #selector(redoSubtitleEditPressed)
        case "global.split_clip": return #selector(splitNLEClipPressed)
        case "global.trim_clip_leading": return #selector(trimNLEClipLeadingPressed)
        case "global.trim_clip_trailing": return #selector(trimNLEClipTrailingPressed)
        case "global.move_clip_previous": return #selector(moveNLEClipPreviousPressed)
        case "global.move_clip_next": return #selector(moveNLEClipNextPressed)
        case "global.split_popup_left": return #selector(splitPlayheadLeftPressed)
        case "global.split_popup_right": return #selector(splitPlayheadRightPressed)
        case "global.split_popup_confirm": return #selector(splitConfirmPressed)
        case "global.merge_popup_left": return #selector(subtitleMergePopupLeftPressed)
        case "global.merge_popup_right": return #selector(subtitleMergePopupRightPressed)
        case "global.merge_popup_up": return #selector(subtitleMergePopupUpPressed)
        case "global.merge_popup_down": return #selector(subtitleMergePopupDownPressed)
        case "global.merge_popup_confirm": return #selector(subtitleMergePopupConfirmPressed)
        case "global.merge_previous": return #selector(mergePreviousSubtitlePressed)
        case "global.merge_next": return #selector(mergeNextSubtitlePressed)
        case "global.space": return #selector(spacebarPressed)
        default: return nil
        }
    }

    private func catalogCommands(
        availability: KeyboardShortcutCatalog.Availability
    ) -> [UIKeyCommand] {
        let specs = KeyboardShortcutCatalog
            .effectiveKeyCommandSpecs(
                host: .global,
                availability: availability,
                overrides: keyboardShortcutOverrides
            )
            .filter { spec in
                guard isSubtitleSplitPopupPresented || isSubtitleMergePopupPresented else { return true }
                return !spec.id.hasPrefix("override.")
            }
        return specs
            .compactMap { spec in
                guard let action = Self.selector(forBindingID: spec.id) else { return nil }
                return KeyboardShortcutCommandFactory.makeCommand(
                    spec: spec,
                    action: action,
                    localization: shortcutLocalization
                )
            }
    }

    override var keyCommands: [UIKeyCommand]? {
        var commands = catalogCommands(availability: .always)
        guard !isEditingText || isSubtitleSplitPopupPresented || isSubtitleMergePopupPresented else {
            return commands
        }
        if isSubtitleSplitPopupPresented {
            commands.append(contentsOf: catalogCommands(availability: .subtitleSplitPopup))
            return commands
        }
        if isSubtitleMergePopupPresented {
            commands.append(contentsOf: catalogCommands(availability: .subtitleMergePopup))
            return commands
        }
        commands.append(contentsOf: catalogCommands(availability: .interactiveOnly))
        return commands
    }

    @objc private func escapePressed() {
        logEscapeInput(phase: "command")
        guard !isEscapeChordCandidateActive else { return }
        HelpPracticeSignalLedger.shared.recordShortcut(HelpShortcutPractice.escapeActionID)
        stopRepeat()
        onEscapePressed?()
    }

    @objc private func mergePreviousSubtitlePressed() {
        requestNeighborMergeFromShiftArrow(targetPrevious: true)
    }

    @objc private func mergeNextSubtitlePressed() {
        requestNeighborMergeFromShiftArrow(targetPrevious: false)
    }

    private func requestNeighborMergeFromShiftArrow(targetPrevious: Bool) {
        shiftOnlyPressWasChorded = true
        guard !isEditingText, !isSubtitleSplitPopupPresented,
              !isSubtitleMergePopupPresented else { return }
        HelpPracticeSignalLedger.shared.recordShortcut(targetPrevious ? "merge_previous" : "merge_next")
        stopRepeat()
        publishHardwareKeyboardActivity(source: "subtitle_merge_shift_arrow")
        onRequestSubtitleOverwrite?(targetPrevious)
    }

    @objc private func undoSubtitleEditPressed() {
        HelpPracticeSignalLedger.shared.recordShortcut(HelpShortcutPractice.undoActionID)
        stopRepeat()
        publishHardwareKeyboardActivity(source: "subtitle_undo_key_command")
        postSubtitleEditHistoryRequest(.taptionSubtitleUndoRequested)
    }

    @objc private func redoSubtitleEditPressed() {
        HelpPracticeSignalLedger.shared.recordShortcut(HelpShortcutPractice.redoActionID)
        stopRepeat()
        publishHardwareKeyboardActivity(source: "subtitle_redo_key_command")
        postSubtitleEditHistoryRequest(.taptionSubtitleRedoRequested)
    }

    @objc private func splitNLEClipPressed() {
        performNLEClipKeyboardCommand(.splitAtPlayhead, source: "command_b")
    }

    @objc private func trimNLEClipLeadingPressed() {
        performNLEClipKeyboardCommand(.trimLeadingToPlayhead, source: "option_open_bracket")
    }

    @objc private func trimNLEClipTrailingPressed() {
        performNLEClipKeyboardCommand(.trimTrailingToPlayhead, source: "option_close_bracket")
    }

    @objc private func moveNLEClipPreviousPressed() {
        performNLEClipKeyboardCommand(.movePrevious, source: "command_option_left")
    }

    @objc private func moveNLEClipNextPressed() {
        performNLEClipKeyboardCommand(.moveNext, source: "command_option_right")
    }

    private func performNLEClipKeyboardCommand(
        _ command: NLEClipKeyboardCommand,
        source: String
    ) {
        stopRepeat()
        HelpPracticeSignalLedger.shared.recordShortcut(HelpShortcutPractice.actionID(for: command))
        publishHardwareKeyboardActivity(source: "nle_clip_\(source)")
        onNLEClipCommand?(command)
    }

    @objc private func splitPlayheadLeftPressed() {
        publishHardwareKeyboardActivity(source: "subtitle_split_playhead_left")
        onAdjustSubtitleSplitPlayhead?(-1)
    }

    @objc private func splitPlayheadRightPressed() {
        publishHardwareKeyboardActivity(source: "subtitle_split_playhead_right")
        onAdjustSubtitleSplitPlayhead?(1)
    }

    @objc private func splitConfirmPressed() {
        HelpPracticeSignalLedger.shared.recordShortcut(HelpShortcutPractice.splitConfirmActionID)
        publishHardwareKeyboardActivity(source: "subtitle_split_confirm")
        onConfirmSubtitleSplit?()
    }

    @objc private func subtitleMergePopupLeftPressed() {
        navigateSubtitleMergePopup(horizontal: -1, vertical: 0, source: "subtitle_merge_popup_left")
    }

    @objc private func subtitleMergePopupRightPressed() {
        navigateSubtitleMergePopup(horizontal: 1, vertical: 0, source: "subtitle_merge_popup_right")
    }

    @objc private func subtitleMergePopupUpPressed() {
        navigateSubtitleMergePopup(horizontal: 0, vertical: -1, source: "subtitle_merge_popup_up")
    }

    @objc private func subtitleMergePopupDownPressed() {
        navigateSubtitleMergePopup(horizontal: 0, vertical: 1, source: "subtitle_merge_popup_down")
    }

    @objc private func subtitleMergePopupConfirmPressed() {
        HelpPracticeSignalLedger.shared.recordShortcut(HelpShortcutPractice.popupConfirmActionID)
        publishHardwareKeyboardActivity(source: "subtitle_merge_popup_confirm")
        onConfirmSubtitleMergePopup?()
    }

    private func navigateSubtitleMergePopup(horizontal: Int, vertical: Int, source: String) {
        HelpPracticeSignalLedger.shared.recordShortcut(HelpShortcutPractice.popupNavigationActionID)
        publishHardwareKeyboardActivity(source: source)
        onNavigateSubtitleMergePopup?(horizontal, vertical)
    }

    @objc private func spacebarPressed() {
        // A playback toggle terminates any held directional repeat before the
        // model callback runs. Otherwise a stale timer can seek again after
        // the user has already switched playback state.
        stopRepeat()
        publishHardwareKeyboardActivity(source: "space_key_command")
        logFirstResponderProbe(trigger: "space_key_command")
        logKeyboardInput(keyName: "space", keyCode: nil, modifiers: [], phase: "pressed")
        guard !isEditingText else {
            return
        }
        HelpPracticeSignalLedger.shared.recordShortcut("play_pause")
        onPlayPause?()
    }

    deinit {
        tearDownForDismantle()
    }

    override func didMoveToWindow() {
        let _ = logKeyboardLifecycleFunction()
        super.didMoveToWindow()
        if window != nil {
            logKeyboardResponderLifecycle(phase: "window_attached")
            // SwiftUI rebuilds this overlay while the pencil transitions from
            // normal playback into subtitle text editing. Unconditionally
            // claiming first responder here lets the newly mounted shortcut
            // responder win before the subtitle UITextView exists; the
            // representable update resigns it one turn later, but the text
            // focus retries have already started against an unavailable row.
            // Apply the same editing/foreign-input/dismissal policy used by
            // updateUIView so a software-keyboard entry yields directly to the
            // subtitle text view instead of waiting for a later trackpad drag.
            //
            // Deferred one main-queue turn — deliberately NOT synchronous.
            // `didMoveToWindow` runs *inside* `DisplayList.ViewUpdater.render`
            // while SwiftUI is applying the display list (`_addSubview:`).
            // Claiming first responder from there makes UIKit walk the responder
            // chain into `_UIHostingView._didChange(toFirstResponder:)`, which
            // forces a synchronous attribute-graph update of the responder
            // preference. That re-evaluates the timeline `body` — whose
            // view-builder frames are large — on top of an already-deep
            // ViewUpdater stack, and the main thread stack overflows:
            // `EXC_BAD_ACCESS` / "Thread stack size exceeded due to excessive
            // recursion", terminating the app as soon as a project opens
            // (owner report 2026-09-16; six device crash logs, all thread 0,
            // leaf `SubtitleSegmentsPanelView.touchWidgetArea`).
            // One turn later the render has unwound and the identical policy
            // runs on a shallow stack — the same work every ordinary render
            // already performs without crashing.
            DispatchQueue.main.async { [weak self] in
                self?.applyRepresentableFocusPolicy()
            }
        } else {
            logKeyboardResponderLifecycle(phase: "window_detached")
            stopRepeat()
        }
    }

    override func resignFirstResponder() -> Bool {
        let _ = logKeyboardLifecycleFunction()
        stopRepeat()
        let wasFirstResponder = isFirstResponder
        let result = super.resignFirstResponder()
        logKeyboardResponderLifecycle(
            phase: "resign_attempt",
            wasFirstResponderOverride: wasFirstResponder,
            resignResult: result,
            skipReason: "",
            flush: true
        )
        return result
    }

    private func stopRepeat() {
        activeArrowKey = nil
        arrowRepeatTickCount = 0
        repeatTimer?.invalidate()
        repeatTimer = nil
    }

    func stopRepeatForLifecycleChange() {
        stopRepeat()
    }

    private func resetDownArrowChordCandidate() {
        downArrowChordTimer?.invalidate()
        downArrowChordTimer = nil
        isDownArrowChordCandidateActive = false
        downArrowChordWasConsumed = false
        downArrowStandaloneWasDispatched = false
    }

    func tearDownForDismantle() {
        stopRepeat()
        playbackStopConsumedArrowKeys.removeAll()
        resetEscapeChordCandidate()
        resetDownArrowChordCandidate()
        logKeyboardResponderLifecycle(phase: "dismantled", flush: true)
        clearCallbacks()
    }

    /// True while a focus-policy pass is on the stack.
    ///
    /// `becomeFirstResponder()` re-enters the SwiftUI attribute graph
    /// synchronously — through `_UIHostingView._didChange(toFirstResponder:)`
    /// whenever this view lives inside a hosting view — and that re-entry can
    /// land back here. The guard caps the pass at one level no matter how UIKit
    /// re-enters, so a future caller that applies the policy from inside a
    /// first-responder callback cannot reintroduce the stack-overflow crash
    /// described in `didMoveToWindow()`.
    private var isApplyingRepresentableFocusPolicy = false

    func applyRepresentableFocusPolicy() {
        guard !isApplyingRepresentableFocusPolicy else { return }
        isApplyingRepresentableFocusPolicy = true
        defer { isApplyingRepresentableFocusPolicy = false }
        let _ = logKeyboardLifecycleFunction()
        let hasBlockingForeignTextInputFirstResponder =
            Self.hasBlockingForeignTextInputFirstResponder(
                hasForeignTextInputFirstResponder:
                    foreignTextInputFirstResponder() != nil,
                isSubtitleSplitPopupPresented: isSubtitleSplitPopupPresented,
                isSubtitleMergePopupPresented: isSubtitleMergePopupPresented
            )
        switch Self.focusDecision(
            isEditing: isEditingText,
            hasWindow: window != nil,
            isFirstResponder: isFirstResponder,
            hasForeignTextInputFirstResponder:
                hasBlockingForeignTextInputFirstResponder,
            suppressesFocusAcquisitionForKeyboardDismissal:
                suppressesFocusAcquisitionForKeyboardDismissal
        ) {
        case .become:
            attemptBecomeFirstResponder(source: "representable_update")
        case .resign:
            _ = resignFirstResponder()
        case .skip(let reason):
            logKeyboardResponderLifecycle(
                phase: "become_attempt",
                source: "representable_update",
                skipReason: reason
            )
        }
    }

    nonisolated static func hasBlockingForeignTextInputFirstResponder(
        hasForeignTextInputFirstResponder: Bool,
        isSubtitleSplitPopupPresented: Bool,
        isSubtitleMergePopupPresented: Bool = false
    ) -> Bool {
        hasForeignTextInputFirstResponder
            && !isSubtitleSplitPopupPresented && !isSubtitleMergePopupPresented
    }

    static func focusDecision(
        isEditing: Bool,
        hasWindow: Bool,
        isFirstResponder: Bool,
        hasForeignTextInputFirstResponder: Bool = false,
        suppressesFocusAcquisitionForKeyboardDismissal: Bool = false
    ) -> GlobalKeyboardShortcutFocusDecision {
        let _ = logKeyboardLifecycleFunction()
        if isEditing {
            return isFirstResponder ? .resign : .skip(reason: "is_editing")
        }
        // A terminal soft-keyboard dismissal first resigns the UITextView and
        // then waits for UIKit's did-hide transition. Reclaiming the shortcut
        // responder in that gap interrupts the keyboard teardown on iPadOS,
        // leaving normal chrome with the keyboard still visible.
        if suppressesFocusAcquisitionForKeyboardDismissal {
            return isFirstResponder
                ? .resign
                : .skip(reason: "terminal_keyboard_dismissal_in_flight")
        }
        guard hasWindow else {
            return .skip(reason: "no_window")
        }
        // A system/foreign text field (e.g. the project-card Rename alert) can
        // hold the keyboard while the editor still reports isEditing=false.
        // Reacquiring here stole its first responder and closed the keyboard
        // the instant it appeared (owner report, device log 2026-07-16).
        if hasForeignTextInputFirstResponder {
            return .skip(reason: "foreign_text_input_first_responder")
        }
        return isFirstResponder ? .skip(reason: "already_first_responder") : .become
    }

    @discardableResult
    func dispatchShortcutRouteForTesting(
        _ route: GlobalKeyboardShortcutRouteInput,
        phase: GlobalKeyboardShortcutRoutePhase
    ) -> GlobalKeyboardShortcutDispatchResult {
        dispatchShortcutRoute(route, phase: phase)
    }

    @discardableResult
    private func dispatchShortcutRoute(
        _ route: GlobalKeyboardShortcutRouteInput,
        phase: GlobalKeyboardShortcutRoutePhase
    ) -> GlobalKeyboardShortcutDispatchResult {
        switch phase {
        case .began:
            return handleShortcutKeyBegan(
                keyName: route.keyName,
                keyCode: route.keyCode,
                modifiers: route.modifiers
            )
        case .ended, .cancelled:
            handleShortcutKeyEnded(
                keyName: route.keyName,
                keyCode: route.keyCode,
                modifiers: route.modifiers,
                phase: phase.logPhase
            )
            return .ignored
        }
    }

    @objc private func remappedShortcutPressed(_ command: UIKeyCommand) {
        guard !isEditingText, !isSubtitleSplitPopupPresented,
              !isSubtitleMergePopupPresented else { return }
        guard let actionID = KeyboardShortcutCatalog.actionID(
            forInput: command.input,
            modifiers: command.modifierFlags,
            in: keyboardShortcutOverrides
        ) else { return }
        stopRepeat()
        publishHardwareKeyboardActivity(source: "remapped_shortcut")
        onRemappableShortcut?(actionID)
    }

    @discardableResult
    func handleShortcutKeyBegan(
        keyName: String,
        keyCode: UIKeyboardHIDUsage,
        modifiers: UIKeyModifierFlags
    ) -> GlobalKeyboardShortcutDispatchResult {
        publishHardwareKeyboardActivity(source: "shortcut_press")
        logFirstResponderProbe(trigger: "presses_began")
        logKeyboardInput(
            keyName: keyName,
            keyCode: keyCode,
            modifiers: modifiers,
            phase: "began"
        )
        let result = GlobalKeyboardShortcutRouteClassifier.route(
            input: GlobalKeyboardShortcutRouteInput(
                keyName: keyName,
                keyCode: keyCode,
                modifiers: modifiers
            ),
            isEditing: isEditingText,
            overrides: keyboardShortcutOverrides
        )

        if isEditingText {
            stopRepeat()
            if case .handled(let action) = result,
               action == "undo_subtitle_edit" || action == "redo_subtitle_edit" {
                applyShortcutRouteResult(result, keyCode: keyCode, modifiers: modifiers)
            }
            return result
        }

        applyShortcutRouteResult(result, keyCode: keyCode, modifiers: modifiers)
        return result
    }

    private func publishHardwareKeyboardActivity(source: String) {
        NotificationCenter.default.post(
            name: .taptionHardwareKeyboardActivity,
            object: nil,
            userInfo: ["source": source]
        )
    }

    private func applyShortcutRouteResult(
        _ result: GlobalKeyboardShortcutDispatchResult,
        keyCode: UIKeyboardHIDUsage,
        modifiers: UIKeyModifierFlags
    ) {
        guard case .handled(let action) = result else { return }
        HelpPracticeSignalLedger.shared.recordShortcut(HelpShortcutPractice.actionID(forRoute: action))
        switch action {
        case "undo_subtitle_edit":
            stopRepeat()
            postSubtitleEditHistoryRequest(.taptionSubtitleUndoRequested)
        case "redo_subtitle_edit":
            stopRepeat()
            postSubtitleEditHistoryRequest(.taptionSubtitleRedoRequested)
        case "delete_selected":
            onDeleteSelected?()
        case "edit_selected":
            onEditSelected?()
        case "tab":
            onTabPressed?()
        // Owner-approved commercial-NLE UX candidate: user timeline markers.
        case "toggle_marker":
            stopRepeat()
            onToggleMarker?()
        case "jump_previous_marker":
            stopRepeat()
            onJumpToAdjacentMarker?(false)
        case "jump_next_marker":
            stopRepeat()
            onJumpToAdjacentMarker?(true)
        case "trim_clip_leading":
            stopRepeat()
            onNLEClipCommand?(.trimLeadingToPlayhead)
        case "trim_clip_trailing":
            stopRepeat()
            onNLEClipCommand?(.trimTrailingToPlayhead)
        case "move_clip_previous":
            stopRepeat()
            onNLEClipCommand?(.movePrevious)
        case "move_clip_next":
            stopRepeat()
            onNLEClipCommand?(.moveNext)
        case "jump_backward":
            stopRepeat()
            onJumpBackward?()
        case "jump_forward":
            stopRepeat()
            onJumpForward?()
        case "adjust_start_pull":
            beginArrowRepeatIfNeeded(
                .keyboardLeftArrow,
                logKeyName: "adjust_start_left_arrow",
                keyCode: keyCode,
                modifiers: modifiers,
                repeatAction: { [weak self] repeatTick in
                    let stride =
                        GlobalKeyboardArrowHoldAccelerationPolicy
                            .boundaryFrameStride(repeatTick: repeatTick)
                    self?.onAdjustStart?(false, stride)
                }
            ) { [weak self] in
                self?.onAdjustStart?(false, 1)
            }
        case "adjust_start_push":
            beginArrowRepeatIfNeeded(
                .keyboardRightArrow,
                logKeyName: "adjust_start_right_arrow",
                keyCode: keyCode,
                modifiers: modifiers,
                repeatAction: { [weak self] repeatTick in
                    let stride =
                        GlobalKeyboardArrowHoldAccelerationPolicy
                            .boundaryFrameStride(repeatTick: repeatTick)
                    self?.onAdjustStart?(true, stride)
                }
            ) { [weak self] in
                self?.onAdjustStart?(true, 1)
            }
        case "adjust_end_pull":
            beginArrowRepeatIfNeeded(
                .keyboardLeftArrow,
                logKeyName: "adjust_end_left_arrow",
                keyCode: keyCode,
                modifiers: modifiers,
                repeatAction: { [weak self] repeatTick in
                    let stride =
                        GlobalKeyboardArrowHoldAccelerationPolicy
                            .boundaryFrameStride(repeatTick: repeatTick)
                    self?.onAdjustEnd?(false, stride)
                }
            ) { [weak self] in
                self?.onAdjustEnd?(false, 1)
            }
        case "adjust_end_push":
            beginArrowRepeatIfNeeded(
                .keyboardRightArrow,
                logKeyName: "adjust_end_right_arrow",
                keyCode: keyCode,
                modifiers: modifiers,
                repeatAction: { [weak self] repeatTick in
                    let stride =
                        GlobalKeyboardArrowHoldAccelerationPolicy
                            .boundaryFrameStride(repeatTick: repeatTick)
                    self?.onAdjustEnd?(true, stride)
                }
            ) { [weak self] in
                self?.onAdjustEnd?(true, 1)
            }
        case "step_frame_left":
            beginArrowRepeatIfNeeded(
                .keyboardLeftArrow,
                logKeyName: "left_arrow",
                keyCode: keyCode,
                modifiers: modifiers,
                repeatAction: { [weak self] repeatTick in
                    let stride =
                        GlobalKeyboardArrowHoldAccelerationPolicy
                            .horizontalFrameStride(repeatTick: repeatTick)
                    self?.onStepFrame?(-stride)
                }
            ) { [weak self] in
                self?.onStepFrame?(-1)
            }
        case "step_frame_right":
            beginArrowRepeatIfNeeded(
                .keyboardRightArrow,
                logKeyName: "right_arrow",
                keyCode: keyCode,
                modifiers: modifiers,
                repeatAction: { [weak self] repeatTick in
                    let stride =
                        GlobalKeyboardArrowHoldAccelerationPolicy
                            .horizontalFrameStride(repeatTick: repeatTick)
                    self?.onStepFrame?(stride)
                }
            ) { [weak self] in
                self?.onStepFrame?(1)
            }
        case "move_up":
            beginArrowRepeatIfNeeded(
                .keyboardUpArrow,
                logKeyName: "up_arrow",
                keyCode: keyCode,
                modifiers: modifiers,
                repeatAction: { [weak self] repeatTick in
                    let stride =
                        GlobalKeyboardArrowHoldAccelerationPolicy
                            .verticalSelectionStride(repeatTick: repeatTick)
                    for _ in 0..<stride {
                        self?.onMoveUp?()
                    }
                }
            ) { [weak self] in
                self?.onMoveUp?()
            }
        case "move_down":
            beginArrowRepeatIfNeeded(
                .keyboardDownArrow,
                logKeyName: "down_arrow",
                keyCode: keyCode,
                modifiers: modifiers,
                repeatAction: { [weak self] repeatTick in
                    let stride =
                        GlobalKeyboardArrowHoldAccelerationPolicy
                            .verticalSelectionStride(repeatTick: repeatTick)
                    for _ in 0..<stride {
                        self?.onMoveDown?()
                    }
                }
            ) { [weak self] in
                self?.onMoveDown?()
            }
        default:
            break
        }
    }

    private func postSubtitleEditHistoryRequest(_ name: Notification.Name) {
        NotificationCenter.default.post(name: name, object: nil)
    }

    private func beginArrowRepeatIfNeeded(
        _ arrowKey: UIKeyboardHIDUsage,
        logKeyName: String,
        keyCode: UIKeyboardHIDUsage,
        modifiers: UIKeyModifierFlags,
        repeatAction: ((Int) -> Void)? = nil,
        action: @escaping () -> Void
    ) {
        guard activeArrowKey != arrowKey else { return }
        activeArrowKey = arrowKey
        arrowRepeatTickCount = 0
        logKeyboardInput(
            keyName: logKeyName,
            keyCode: keyCode,
            modifiers: modifiers,
            phase: "repeat_started"
        )
        action()
        startRepeatTimer(for: arrowKey) { repeatTick in
            if let repeatAction {
                repeatAction(repeatTick)
            } else {
                action()
            }
        }
    }

    func handleShortcutKeyEnded(
        keyName: String,
        keyCode: UIKeyboardHIDUsage,
        modifiers: UIKeyModifierFlags,
        phase: String
    ) {
        logKeyboardInput(
            keyName: keyName,
            keyCode: keyCode,
            modifiers: modifiers,
            phase: phase,
            flush: true
        )
        if keyCode == activeArrowKey {
            stopRepeat()
        }
    }

    func triggerSpacebarShortcutForTesting() {
        spacebarPressed()
    }

    func triggerSubtitleSplitPlayheadAdjustmentForTesting(_ delta: Int) {
        if delta < 0 {
            splitPlayheadLeftPressed()
        } else if delta > 0 {
            splitPlayheadRightPressed()
        }
    }

    func triggerSubtitleSplitConfirmationForTesting() {
        splitConfirmPressed()
    }

    func triggerNLEClipCommandForTesting(_ command: NLEClipKeyboardCommand) {
        performNLEClipKeyboardCommand(command, source: "test")
    }

    private func clearCallbacks() {
        onPlayPause = nil
        onDeleteSelected = nil
        onEditSelected = nil
        onAdjustStart = nil
        onAdjustEnd = nil
        onStepFrame = nil
        onJumpBackward = nil
        onJumpForward = nil
        onMoveUp = nil
        onMoveDown = nil
        onNLEClipCommand = nil
        onTabPressed = nil
        onEscapePressed = nil
        onAdjustSubtitleSplitPlayhead = nil
        onConfirmSubtitleSplit = nil
        performMergePopupFocusHandoff = nil
        onSpecialButtonShortcut = nil
    }

    private func startRepeatTimer(
        for keyCode: UIKeyboardHIDUsage,
        action: @escaping (Int) -> Void
    ) {
        repeatTimer?.invalidate()
        repeatTimer = Timer.scheduledTimer(
            withTimeInterval: GlobalKeyboardArrowHoldAccelerationPolicy.repeatDelay,
            repeats: false
        ) { [weak self] _ in
            guard let self = self, self.activeArrowKey == keyCode else { return }
            self.repeatTimer = Timer.scheduledTimer(
                withTimeInterval: GlobalKeyboardArrowHoldAccelerationPolicy.repeatInterval,
                repeats: true
            ) { [weak self] _ in
                guard let self = self, self.activeArrowKey == keyCode else { return }
                let repeatTick = self.arrowRepeatTickCount
                self.arrowRepeatTickCount += 1
                action(repeatTick)
            }
        }
    }

    override func pressesBegan(_ presses: Set<UIPress>, with event: UIPressesEvent?) {
        guard let press = presses.first,
              let key = press.key else {
            super.pressesBegan(presses, with: event)
            return
        }

        if !isEditingText, !isSubtitleSplitPopupPresented,
           !isSubtitleMergePopupPresented,
           let actionID = KeyboardShortcutCatalog.actionID(
            forInput: keyCommandInput(for: key),
            modifiers: key.modifierFlags,
            in: keyboardShortcutOverrides
        ) {
            if isShiftOnlyPressActive { shiftOnlyPressWasChorded = true }
            publishHardwareKeyboardActivity(source: "remapped_shortcut_press")
            super.pressesBegan(presses, with: event)
            // Let UIKit deliver the matching UIKeyCommand, which keeps the
            // help row and discoverability HUD on the same effective chord.
            _ = actionID
            return
        }

        if consumePlaybackStopArrowIfNeeded(key) {
            return
        }

        if key.keyCode == .keyboardEscape {
            beginEscapeChordCandidate()
            return
        }

        if consumeEscapeArrowChordIfNeeded(
            keyCode: key.keyCode,
            modifiers: key.modifierFlags
        ) {
            return
        }

        if key.keyCode == .keyboardLeftShift || key.keyCode == .keyboardRightShift {
            guard !isShiftOnlyPressActive else { return }
            isShiftOnlyPressActive = true
            shiftOnlyPressWasChorded = false
            publishHardwareKeyboardActivity(source: "shift_slice_candidate")
            return
        }
        if isShiftOnlyPressActive {
            shiftOnlyPressWasChorded = true
        }

        let hasNoRelevantModifiers =
            key.modifierFlags.intersection([.shift, .alternate, .control, .command]).isEmpty

        if isSubtitleMergePopupPresented, hasNoRelevantModifiers {
            switch key.keyCode {
            case .keyboardLeftArrow:
                subtitleMergePopupLeftPressed()
                return
            case .keyboardRightArrow:
                subtitleMergePopupRightPressed()
                return
            case .keyboardUpArrow:
                subtitleMergePopupUpPressed()
                return
            case .keyboardDownArrow:
                subtitleMergePopupDownPressed()
                return
            default:
                break
            }
        }

        // Physical arrow presses arrive through `pressesBegan` before UIKit
        // dispatches the popup's UIKeyCommand on some iPad keyboards. Consume
        // them here first so the normal one-frame transport route cannot move
        // the video behind an active subtitle-split popup.
        if isSubtitleSplitPopupPresented,
           hasNoRelevantModifiers {
            switch key.keyCode {
            case .keyboardLeftArrow:
                beginArrowRepeatIfNeeded(
                    .keyboardLeftArrow,
                    logKeyName: "subtitle_split_left_arrow",
                    keyCode: key.keyCode,
                    modifiers: key.modifierFlags,
                    repeatAction: { [weak self] repeatTick in
                        let stride =
                            GlobalKeyboardArrowHoldAccelerationPolicy
                                .splitCharacterStride(repeatTick: repeatTick)
                        for _ in 0..<stride {
                            self?.splitPlayheadLeftPressed()
                        }
                    }
                ) { [weak self] in
                    self?.splitPlayheadLeftPressed()
                }
                return
            case .keyboardRightArrow:
                beginArrowRepeatIfNeeded(
                    .keyboardRightArrow,
                    logKeyName: "subtitle_split_right_arrow",
                    keyCode: key.keyCode,
                    modifiers: key.modifierFlags,
                    repeatAction: { [weak self] repeatTick in
                        let stride =
                            GlobalKeyboardArrowHoldAccelerationPolicy
                                .splitCharacterStride(repeatTick: repeatTick)
                        for _ in 0..<stride {
                            self?.splitPlayheadRightPressed()
                        }
                    }
                ) { [weak self] in
                    self?.splitPlayheadRightPressed()
                }
                return
            default:
                break
            }
        }

        if let targetPrevious = SubtitleHardwareMergeShortcutPolicy.targetPrevious(
            keyCode: key.keyCode, modifierFlags: key.modifierFlags
        ), !keyboardShortcutOverrides.contains(where: {
            $0.actionID == (targetPrevious ? "merge_previous" : "merge_next")
        }) {
            requestNeighborMergeFromShiftArrow(targetPrevious: targetPrevious)
            return
        }

        if hasNoRelevantModifiers,
           isDownArrowChordCandidateActive,
           !downArrowStandaloneWasDispatched,
           key.keyCode == .keyboardLeftArrow || key.keyCode == .keyboardRightArrow {
            downArrowChordTimer?.invalidate()
            downArrowChordTimer = nil
            downArrowChordWasConsumed = true
            stopRepeat()
            publishHardwareKeyboardActivity(source: "subtitle_overwrite_chord")
            onRequestSubtitleOverwrite?(key.keyCode == .keyboardLeftArrow)
            return
        }

        // Support the reverse press order as a first-class chord. When Left or
        // Right is already driving the accelerated playhead repeat, pressing
        // Down must consume that repeat immediately and open the overwrite
        // action for the held direction instead of starting a standalone Down
        // navigation candidate.
        if hasNoRelevantModifiers,
           key.keyCode == .keyboardDownArrow,
           !isSubtitleSplitPopupPresented,
           !isSubtitleMergePopupPresented,
           let heldArrow = activeArrowKey,
           heldArrow == .keyboardLeftArrow || heldArrow == .keyboardRightArrow {
            stopRepeat()
            resetDownArrowChordCandidate()
            publishHardwareKeyboardActivity(source: "subtitle_overwrite_reverse_chord")
            onRequestSubtitleOverwrite?(heldArrow == .keyboardLeftArrow)
            return
        }

        if hasNoRelevantModifiers,
           key.keyCode == .keyboardDownArrow,
           !isSubtitleSplitPopupPresented,
           !isSubtitleMergePopupPresented {
            publishHardwareKeyboardActivity(source: "down_arrow_chord_candidate")
            beginDownArrowChordCandidate(keyCode: key.keyCode, modifiers: key.modifierFlags)
            return
        }

        // Phase 3 (Q7): a user-assigned special-button shortcut takes precedence
        // over the built-in classifier and consumes the press. No-op when the
        // binding table is empty (the default), so built-in behavior is intact.
        if let specialButton = resolveSpecialButtonShortcut(for: key) {
            stopRepeat()
            publishHardwareKeyboardActivity(source: "special_button_shortcut")
            onSpecialButtonShortcut?(specialButton)
            return
        }

        // Spacebar and popup keys are handled via keyCommands to avoid being
        // swallowed by system views.
        let result = dispatchShortcutRoute(Self.routeInput(for: key), phase: .began)
        if result != .ignored {
            return
        }

        super.pressesBegan(presses, with: event)
    }

    private func keyCommandInput(for key: UIKey) -> String {
        switch key.keyCode {
        case .keyboardLeftArrow: return UIKeyCommand.inputLeftArrow
        case .keyboardRightArrow: return UIKeyCommand.inputRightArrow
        case .keyboardUpArrow: return UIKeyCommand.inputUpArrow
        case .keyboardDownArrow: return UIKeyCommand.inputDownArrow
        case .keyboardSpacebar: return " "
        default: return key.charactersIgnoringModifiers
        }
    }

    override func pressesEnded(_ presses: Set<UIPress>, with event: UIPressesEvent?) {
        for press in presses {
            if let key = press.key {
                if playbackStopConsumedArrowKeys.remove(key.keyCode) != nil {
                    stopRepeat()
                    continue
                }
                if key.keyCode == .keyboardEscape {
                    finishEscapeChordCandidate()
                    continue
                }
                if (key.keyCode == .keyboardLeftArrow || key.keyCode == .keyboardRightArrow),
                   key.modifierFlags.contains(.shift),
                   key.modifierFlags.intersection([.control, .alternate, .command]).isEmpty {
                    continue
                }
                if key.keyCode == .keyboardLeftShift || key.keyCode == .keyboardRightShift {
                    let shouldSlice = isShiftOnlyPressActive
                        && !shiftOnlyPressWasChorded
                        && !keyboardShortcutOverrides.contains { $0.actionID == "slice_subtitle" }
                        && !isSubtitleSplitPopupPresented
                        && !isSubtitleMergePopupPresented
                    isShiftOnlyPressActive = false
                    shiftOnlyPressWasChorded = false
                    if shouldSlice {
                        HelpPracticeSignalLedger.shared.recordShortcut("slice_subtitle")
                        NotificationCenter.default.post(
                            name: .taptionSubtitleSliceShortcutRequested,
                            object: nil
                        )
                    }
                    continue
                }
                if key.keyCode == .keyboardDownArrow,
                   isDownArrowChordCandidateActive {
                    downArrowChordTimer?.invalidate()
                    downArrowChordTimer = nil
                    if !downArrowChordWasConsumed && !downArrowStandaloneWasDispatched {
                        // A quick tap ends before the chord timer; it is still the ↓ shortcut.
                        HelpPracticeSignalLedger.shared.recordShortcut(
                            HelpShortcutPractice.actionID(forRoute: "move_down")
                        )
                        onMoveDown?()
                    }
                    stopRepeat()
                    resetDownArrowChordCandidate()
                    continue
                }
                if isSubtitleMergePopupPresented,
                   key.modifierFlags.intersection([.shift, .alternate, .control, .command]).isEmpty,
                   [.keyboardLeftArrow, .keyboardRightArrow, .keyboardUpArrow, .keyboardDownArrow]
                    .contains(key.keyCode) {
                    continue
                }
                if isSubtitleSplitPopupPresented,
                   key.modifierFlags.intersection([.shift, .alternate, .control, .command]).isEmpty,
                   key.keyCode == .keyboardLeftArrow || key.keyCode == .keyboardRightArrow {
                    stopRepeat()
                    continue
                }
                dispatchShortcutRoute(Self.routeInput(for: key), phase: .ended)
            }
        }
        super.pressesEnded(presses, with: event)
    }

    override func pressesCancelled(_ presses: Set<UIPress>, with event: UIPressesEvent?) {
        if presses.contains(where: { $0.key?.keyCode == .keyboardEscape }) {
            logEscapeInput(phase: "cancelled")
        }
        stopRepeat()
        isShiftOnlyPressActive = false
        shiftOnlyPressWasChorded = false
        resetEscapeChordCandidate()
        resetDownArrowChordCandidate()
        for press in presses {
            if let key = press.key {
                if playbackStopConsumedArrowKeys.remove(key.keyCode) != nil {
                    stopRepeat()
                    continue
                }
                if (key.keyCode == .keyboardLeftArrow || key.keyCode == .keyboardRightArrow),
                   key.modifierFlags.contains(.shift),
                   key.modifierFlags.intersection([.control, .alternate, .command]).isEmpty {
                    continue
                }
                if isSubtitleMergePopupPresented,
                   key.modifierFlags.intersection([.shift, .alternate, .control, .command]).isEmpty,
                   [.keyboardLeftArrow, .keyboardRightArrow, .keyboardUpArrow, .keyboardDownArrow]
                    .contains(key.keyCode) {
                    continue
                }
                if isSubtitleSplitPopupPresented,
                   key.modifierFlags.intersection([.shift, .alternate, .control, .command]).isEmpty,
                   key.keyCode == .keyboardLeftArrow || key.keyCode == .keyboardRightArrow {
                    stopRepeat()
                    continue
                }
                dispatchShortcutRoute(Self.routeInput(for: key), phase: .cancelled)
            }
        }
        super.pressesCancelled(presses, with: event)
    }

    /// A plain directional press during playback is a stop gesture, not a
    /// navigation gesture. Keep consuming repeats until key-up; otherwise the
    /// first event pauses and held-key repeats immediately begin seeking.
    private func consumePlaybackStopArrowIfNeeded(_ key: UIKey) -> Bool {
        let arrowKeys: Set<UIKeyboardHIDUsage> = [
            .keyboardLeftArrow,
            .keyboardRightArrow,
            .keyboardUpArrow,
            .keyboardDownArrow
        ]
        guard arrowKeys.contains(key.keyCode),
              key.modifierFlags
                .intersection([.shift, .control, .alternate, .command])
                .isEmpty else {
            return false
        }
        if playbackStopConsumedArrowKeys.contains(key.keyCode) {
            return true
        }
        guard isPlaying else {
            return false
        }

        HelpPracticeSignalLedger.shared.recordShortcut(HelpShortcutPractice.stopPlaybackActionID)
        stopRepeat()
        playbackStopConsumedArrowKeys.insert(key.keyCode)
        publishHardwareKeyboardActivity(source: "playback_stop_directional_arrow")
        logKeyboardInput(
            keyName: "playback_stop_directional_arrow",
            keyCode: key.keyCode,
            modifiers: key.modifierFlags,
            phase: "began",
            flush: true
        )
        onPlayPause?()
        return true
    }

    func beginEscapeChordCandidateForTesting() {
        beginEscapeChordCandidate()
    }

    @discardableResult
    func consumeEscapeArrowChordForTesting(forward: Bool) -> Bool {
        consumeEscapeArrowChordIfNeeded(
            keyCode: forward ? .keyboardRightArrow : .keyboardLeftArrow,
            modifiers: []
        )
    }

    func finishEscapeChordCandidateForTesting() {
        finishEscapeChordCandidate()
    }

    private func beginEscapeChordCandidate() {
        logEscapeInput(phase: "began")
        guard !isEscapeChordCandidateActive else { return }
        isEscapeChordCandidateActive = true
        escapeChordWasConsumed = false
        publishHardwareKeyboardActivity(source: "escape_playback_jump_candidate")
    }

    @discardableResult
    private func consumeEscapeArrowChordIfNeeded(
        keyCode: UIKeyboardHIDUsage,
        modifiers: UIKeyModifierFlags
    ) -> Bool {
        guard isEscapeChordCandidateActive,
              !isEditingText,
              !isSubtitleSplitPopupPresented,
              !isSubtitleMergePopupPresented,
              modifiers.intersection([.shift, .alternate, .control, .command]).isEmpty,
              keyCode == .keyboardLeftArrow || keyCode == .keyboardRightArrow else {
            return false
        }
        // Keep accepting left/right while Escape remains down. The consumed
        // flag only prevents a chorded Escape release from dispatching the
        // standalone cancel action; it must not turn the chord into a
        // one-shot shortcut.
        escapeChordWasConsumed = true
        let isForward = keyCode == .keyboardRightArrow
        beginArrowRepeatIfNeeded(
            keyCode,
            logKeyName: isForward
                ? "escape_playback_jump_right_arrow"
                : "escape_playback_jump_left_arrow",
            keyCode: keyCode,
            modifiers: modifiers,
            repeatAction: { [weak self] repeatTick in
                let stride =
                    GlobalKeyboardArrowHoldAccelerationPolicy
                        .verticalSelectionStride(repeatTick: repeatTick)
                for _ in 0..<stride {
                    if isForward {
                        self?.onJumpForward?()
                    } else {
                        self?.onJumpBackward?()
                    }
                }
            }
        ) { [weak self] in
            if isForward {
                self?.onJumpForward?()
            } else {
                self?.onJumpBackward?()
            }
        }
        publishHardwareKeyboardActivity(
            source: isForward
                ? "escape_playback_jump_forward"
                : "escape_playback_jump_backward"
        )
        return true
    }

    private func finishEscapeChordCandidate() {
        logEscapeInput(phase: "ended")
        guard isEscapeChordCandidateActive else { return }
        let shouldDispatchEscape = !escapeChordWasConsumed
        resetEscapeChordCandidate()
        if shouldDispatchEscape {
            HelpPracticeSignalLedger.shared.recordShortcut(HelpShortcutPractice.escapeActionID)
            stopRepeat()
            onEscapePressed?()
        }
    }

    private func resetEscapeChordCandidate() {
        isEscapeChordCandidateActive = false
        escapeChordWasConsumed = false
    }

    private func logEscapeInput(phase: String) {
        InteractionDiagnosticsLogger.shared.log(
            "input_keyboard_escape",
            fields: [
                "phase": .string(phase),
                "is_first_responder": .bool(isFirstResponder),
                "is_text_editing": .bool(isEditingText),
                "split_popup": .bool(isSubtitleSplitPopupPresented),
                "merge_popup": .bool(isSubtitleMergePopupPresented),
                "chord_candidate_active": .bool(isEscapeChordCandidateActive),
                "chord_consumed": .bool(escapeChordWasConsumed)
            ],
            flush: true
        )
    }

    private func beginDownArrowChordCandidate(
        keyCode: UIKeyboardHIDUsage,
        modifiers: UIKeyModifierFlags
    ) {
        guard !isDownArrowChordCandidateActive else { return }
        isDownArrowChordCandidateActive = true
        downArrowChordWasConsumed = false
        downArrowStandaloneWasDispatched = false
        downArrowChordTimer?.invalidate()
        downArrowChordTimer = Timer.scheduledTimer(
            withTimeInterval: 0.12,
            repeats: false
        ) { [weak self] _ in
            guard let self,
                  self.isDownArrowChordCandidateActive,
                  !self.downArrowChordWasConsumed else {
                return
            }
            self.downArrowChordTimer = nil
            self.downArrowStandaloneWasDispatched = true
            self.applyShortcutRouteResult(
                .handled("move_down"),
                keyCode: keyCode,
                modifiers: modifiers
            )
        }
    }

    /// A text input that currently owns the keyboard but is not this shortcut
    /// responder. Alert text fields present in their own window, so every
    /// window in the scene is scanned, not just our own.
    private func foreignTextInputFirstResponder() -> UIView? {
        let _ = logKeyboardLifecycleFunction()
        let windows = window?.windowScene?.windows ?? []
        for sceneWindow in windows {
            if let hit = Self.firstResponderTextInput(in: sceneWindow) {
                return hit
            }
        }
        return nil
    }

    private static func firstResponderTextInput(in view: UIView) -> UIView? {
        let _ = logKeyboardLifecycleFunction()
        if view.isFirstResponder, view is UITextField || view is UITextView {
            return view
        }
        for subview in view.subviews {
            if let hit = firstResponderTextInput(in: subview) {
                return hit
            }
        }
        return nil
    }

    private func attemptBecomeFirstResponder(source: String) {
        let _ = logKeyboardLifecycleFunction()
        if isFirstResponder {
            logKeyboardResponderLifecycle(
                phase: "become_attempt",
                source: source,
                skipReason: "already_first_responder"
            )
            return
        }
        guard window != nil else {
            logKeyboardResponderLifecycle(
                phase: "become_attempt",
                source: source,
                skipReason: "no_window"
            )
            return
        }
        if Self.hasBlockingForeignTextInputFirstResponder(
            hasForeignTextInputFirstResponder: foreignTextInputFirstResponder() != nil,
            isSubtitleSplitPopupPresented: isSubtitleSplitPopupPresented,
            isSubtitleMergePopupPresented: isSubtitleMergePopupPresented
        ) {
            logKeyboardResponderLifecycle(
                phase: "become_attempt",
                source: source,
                skipReason: "foreign_text_input_first_responder"
            )
            return
        }
        logFirstResponderProbe(trigger: "become_attempt")
        let wasFirstResponder = isFirstResponder
        let result: Bool
        if isSubtitleMergePopupPresented, let performMergePopupFocusHandoff {
            result = performMergePopupFocusHandoff { self.becomeFirstResponder() }
        } else {
            result = becomeFirstResponder()
        }
        logKeyboardResponderLifecycle(
            phase: "become_attempt",
            source: source,
            wasFirstResponderOverride: wasFirstResponder,
            becomeResult: result,
            skipReason: "",
            flush: true
        )
    }

    private func logKeyboardResponderLifecycle(
        phase: String,
        source: String = "",
        wasFirstResponderOverride: Bool? = nil,
        becomeResult: Bool? = nil,
        resignResult: Bool? = nil,
        skipReason: String = "",
        flush: Bool = false
    ) {
        let wasFirstResponder = wasFirstResponderOverride ?? isFirstResponder
        let signature = [
            phase,
            "\(window != nil)",
            "\(canBecomeFirstResponder)",
            "\(wasFirstResponder)",
            "\(isEditingText)",
            "\(suppressesFocusAcquisitionForKeyboardDismissal)",
            editorModeDescription,
            source,
            skipReason,
            becomeResult.map { "\($0)" } ?? "",
            resignResult.map { "\($0)" } ?? ""
        ].joined(separator: "|")
        guard flush || signature != lastLifecycleSignature else { return }
        lastLifecycleSignature = signature

        var fields: [String: AutomationLogValue] = [
            "phase": .string(phase),
            "screen": .string("editor"),
            "input_kind": .string("keyboard"),
            "keyboard_lifecycle_id": .string(
                keyboardLifecycleID?.uuidString ?? ""
            ),
            "shortcut_responder_identity": .string(
                String(ObjectIdentifier(self).hashValue)
            ),
            "window_attached": .bool(window != nil),
            "can_become_first_responder": .bool(canBecomeFirstResponder),
            "was_first_responder": .bool(wasFirstResponder),
            "is_editing": .bool(isEditingText),
            "suppresses_focus_for_keyboard_dismissal": .bool(
                suppressesFocusAcquisitionForKeyboardDismissal
            ),
            "editor_mode": .string(editorModeDescription),
            "source": .string(source),
            "skip_reason": .string(skipReason)
        ]
        if let becomeResult {
            fields["become_first_responder_result"] = .bool(becomeResult)
        }
        if let resignResult {
            fields["resign_first_responder_result"] = .bool(resignResult)
        }
        InteractionDiagnosticsLogger.shared.log(
            "input_keyboard_responder_lifecycle",
            fields: fields,
            flush: flush
        )
    }

    private func logFirstResponderProbe(trigger: String, flush: Bool = false) {
        var probe = firstResponderProbe()
        probe.shortcutResponderIsFirstResponder = isFirstResponder
        InteractionDiagnosticsLogger.shared.log(
            "input_first_responder_probe",
            fields: [
                "trigger": .string(trigger),
                "screen": .string("editor"),
                "input_kind": .string("keyboard"),
                "keyboard_lifecycle_id": .string(
                    keyboardLifecycleID?.uuidString ?? ""
                ),
                "shortcut_responder_is_first_responder": .bool(probe.shortcutResponderIsFirstResponder),
                "retention_field_is_first_responder": .bool(probe.retentionFieldIsFirstResponder),
                "active_text_view_is_first_responder": .bool(probe.activeTextViewIsFirstResponder),
                "is_keyboard_retention_active": .bool(probe.isKeyboardRetentionActive),
                "is_editing": .bool(isEditingText),
                "resolved_owner": .string(probe.resolvedOwner)
            ],
            flush: flush
        )
    }

    private func logKeyboardInput(
        keyName: String,
        keyCode: UIKeyboardHIDUsage?,
        modifiers: UIKeyModifierFlags,
        phase: String,
        flush: Bool = false
    ) {
        var fields: [String: AutomationLogValue] = [
            "phase": .string(phase),
            "screen": .string("editor"),
            "screen_mode": .string(isEditingText ? "editor_text_editing" : "editor"),
            "input_kind": .string("keyboard"),
            "key": .string(keyName),
            "modifiers": .string(Self.modifierDescription(modifiers)),
            "is_text_editing": .bool(isEditingText)
        ]
        if let keyCode {
            fields["key_code"] = .int(Int(keyCode.rawValue))
        }
        InteractionDiagnosticsLogger.shared.log(
            "input_keyboard",
            fields: fields,
            flush: flush
        )
    }

    private static func modifierDescription(_ modifiers: UIKeyModifierFlags) -> String {
        var names: [String] = []
        if modifiers.contains(.shift) { names.append("shift") }
        if modifiers.contains(.control) { names.append("control") }
        if modifiers.contains(.alternate) { names.append("alternate") }
        if modifiers.contains(.command) { names.append("command") }
        return names.isEmpty ? "none" : names.joined(separator: ",")
    }

    private static func keyName(for key: UIKey) -> String {
        let name = key.charactersIgnoringModifiers.isEmpty
            ? key.characters
            : key.charactersIgnoringModifiers
        return name.isEmpty ? "unknown" : name
    }

    private static func routeInput(for key: UIKey) -> GlobalKeyboardShortcutRouteInput {
        GlobalKeyboardShortcutRouteInput(
            keyName: keyName(for: key),
            keyCode: key.keyCode,
            modifiers: key.modifierFlags
        )
    }

    /// Phase 3 (Q7): resolves a pressed key to a bound special-button action.
    /// Returns `nil` when nothing is bound, during the split popup, or for an
    /// unmodified binding while editing text (so plain typing is never hijacked).
    private func resolveSpecialButtonShortcut(for key: UIKey) -> SpecialButtonCatalog? {
        guard !specialButtonKeyBindings.isEmpty else { return nil }
        return SpecialButtonShortcutResolver.gatedAction(
            forKeyInput: key.charactersIgnoringModifiers,
            modifiers: key.modifierFlags.specialButtonModifiers,
            in: specialButtonKeyBindings,
            isEditingText: isEditingText,
            isSubtitleSplitPopupPresented: isSubtitleSplitPopupPresented
        )
    }
}

private extension UIKeyModifierFlags {
    /// Bridges UIKit modifier flags to the device-free chord model used by Q7.
    var specialButtonModifiers: Set<SpecialButtonKeyModifier> {
        var modifiers: Set<SpecialButtonKeyModifier> = []
        if contains(.command) { modifiers.insert(.command) }
        if contains(.shift) { modifiers.insert(.shift) }
        if contains(.alternate) { modifiers.insert(.option) }
        if contains(.control) { modifiers.insert(.control) }
        return modifiers
    }
}
