import Combine
import SwiftUI
import TaptionSubtitlePolicy
import UIKit

/// Row whose live text view holds IME marked text (a Hangul syllable still
/// being composed). Only one text view is first responder, so one slot is
/// exact. The document owner reads it when a debounced text commit lands so
/// composition steps fold into one undo entry.
@MainActor
enum SubtitleTextCompositionState {
    private(set) static var composingSegmentID: UUID?

    static func isComposing(_ segmentID: UUID) -> Bool {
        composingSegmentID == segmentID
    }

    static func update(segmentID: UUID?, isComposing: Bool) {
        guard let segmentID else { return }
        if isComposing {
            composingSegmentID = segmentID
        } else if composingSegmentID == segmentID {
            composingSegmentID = nil
        }
    }
}

/// Owner (07-18, KEYBOARD_INPUT_SCENES.md): true while a hardware keyboard is
/// attached — every editor text input (and the hidden retention field) swaps
/// in an empty `inputView` so the software keyboard can never appear, while
/// the caret and hardware keys keep working. Set once at the editor canvas
/// root from `GCKeyboard` connectivity.
private struct HardwareKeyboardSoftInputSuppressionKey: EnvironmentKey {
    static let defaultValue = false
}

private struct PersistentEditingSoftwareKeyboardLockKey: EnvironmentKey {
    static let defaultValue = false
}

private struct AppKeyboardShortcutOverridesKey: EnvironmentKey {
    static let defaultValue: [KeyboardShortcutCatalog.Override] = []
}

extension EnvironmentValues {
    var suppressesSoftwareKeyboardForHardwareKeyboard: Bool {
        get { self[HardwareKeyboardSoftInputSuppressionKey.self] }
        set { self[HardwareKeyboardSoftInputSuppressionKey.self] = newValue }
    }

    var locksSoftwareKeyboardForPersistentEditing: Bool {
        get { self[PersistentEditingSoftwareKeyboardLockKey.self] }
        set { self[PersistentEditingSoftwareKeyboardLockKey.self] = newValue }
    }

    var appKeyboardShortcutOverrides: [KeyboardShortcutCatalog.Override] {
        get { self[AppKeyboardShortcutOverridesKey.self] }
        set { self[AppKeyboardShortcutOverridesKey.self] = newValue }
    }
}

struct SubtitleMultilineTextInputView: UIViewRepresentable {
    @Binding var text: String
    @Binding var isFocused: Bool
    @Environment(\.suppressesSoftwareKeyboardForHardwareKeyboard)
    private var suppressesSoftwareKeyboard
    @Environment(\.locksSoftwareKeyboardForPersistentEditing)
    private var locksSoftwareKeyboardForPersistentEditing
    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings
    /// Feeds the ⌘-HUD `discoverabilityTitle`s the text view's key commands carry.
    @Environment(\.appUILocalization) private var appUILocalization
    @Environment(\.appKeyboardShortcutOverrides) private var appKeyboardShortcutOverrides

    let font: UIFont
    let textColor: Color
    var textAlignment: NSTextAlignment = .left
    let accessibilityIdentifier: String
    @ObservedObject var keyboardNavigationController: EditorTextInputNavigationController
    @ObservedObject private var textSynchronizationStore: EditorTextSynchronizationStore
    var keyboardNavigationMode: KeyboardNavigationOverlayMode?
    var keyboardNavigationSegmentID: UUID?
    var textInputSurface: SubtitleTextInputSurface
    /// Correlates the physical pencil contact and logical edit entry with this
    /// concrete UIKit responder. It is diagnostics-only and never participates
    /// in focus admission or responder ownership.
    var editEntryCorrelationID: UUID?
    var onTextChanged: (String) -> Void = { _ in }
    var onReturnWithoutShift: () -> Void = {}
    /// Software Return may split the subtitle at the caret instead of inserting
    /// a newline. Hardware Return ends editing through `onReturnWithoutShift`;
    /// Shift+Return inserts a bounded line break without consulting this hook.
    var onReturnAtSelection: ((NSRange) -> Bool)? = nil
    /// Backspace with a collapsed caret at offset 0: merge into the previous
    /// subtitle. Returning `true` means the host consumed it.
    var onDeleteBackwardAtDocumentStart: (() -> Bool)? = nil
    var onMoveUp: (() -> Void)?
    var onMoveDown: (() -> Void)?
    var onEscapePressed: (() -> Void)?
    var onTabPressed: (() -> Void)? = nil
    var onFocusRequested: (() -> Void)? = nil
    var onDoubleTapSelection: ((NSRange, CGRect, CGRect) -> Void)? = nil
    /// SCRCHP1215: fired when Apple Pencil Scribble finishes writing a word.
    var onScribbleDidFinishWord: ((NSRange, CGRect, CGRect) -> Void)? = nil
    var proofreadingFindings: [SubtitleProofreadingFinding] = []
    var proofreadingUnderlineColor: Color = .clear
    var onMarkedWordTap: ((SubtitleProofreadingRequest) -> Void)? = nil
    var isInputLocked = false
    var allowsFocusAcquisition = true
    var keepsKeyboardLocked = false
    /// EMPHDS1213 stage 5: "Emphasize" in the selection's edit menu.
    var emphasisMenu: SubtitleEmphasisEditMenu? = nil

    private var softwareKeyboardAppearance: UIKeyboardAppearance {
        editorInterfaceSettings.palette.usesDarkSoftwareKeyboardAppearance
            ? .dark
            : .light
    }

    init(
        text: Binding<String>,
        isFocused: Binding<Bool>,
        font: UIFont,
        textColor: Color,
        textAlignment: NSTextAlignment = .left,
        accessibilityIdentifier: String,
        keyboardNavigationController: EditorTextInputNavigationController,
        keyboardNavigationMode: KeyboardNavigationOverlayMode? = nil,
        keyboardNavigationSegmentID: UUID? = nil,
        textInputSurface: SubtitleTextInputSurface = .subtitleEditor,
        editEntryCorrelationID: UUID? = nil,
        onTextChanged: @escaping (String) -> Void = { _ in },
        onReturnWithoutShift: @escaping () -> Void = {},
        onReturnAtSelection: ((NSRange) -> Bool)? = nil,
        onDeleteBackwardAtDocumentStart: (() -> Bool)? = nil,
        onMoveUp: (() -> Void)? = nil,
        onMoveDown: (() -> Void)? = nil,
        onEscapePressed: (() -> Void)? = nil,
        onTabPressed: (() -> Void)? = nil,
        onFocusRequested: (() -> Void)? = nil,
        onDoubleTapSelection: ((NSRange, CGRect, CGRect) -> Void)? = nil,
        onScribbleDidFinishWord: ((NSRange, CGRect, CGRect) -> Void)? = nil,
        proofreadingFindings: [SubtitleProofreadingFinding] = [],
        proofreadingUnderlineColor: Color = .clear,
        onMarkedWordTap: ((SubtitleProofreadingRequest) -> Void)? = nil,
        isInputLocked: Bool = false,
        allowsFocusAcquisition: Bool = true,
        keepsKeyboardLocked: Bool = false,
        emphasisMenu: SubtitleEmphasisEditMenu? = nil
    ) {
        _text = text
        _isFocused = isFocused
        self.font = font
        self.textColor = textColor
        self.textAlignment = textAlignment
        self.accessibilityIdentifier = accessibilityIdentifier
        self.keyboardNavigationController = keyboardNavigationController
        _textSynchronizationStore = ObservedObject(
            wrappedValue: keyboardNavigationController.textSynchronizationStore
        )
        self.keyboardNavigationMode = keyboardNavigationMode
        self.keyboardNavigationSegmentID = keyboardNavigationSegmentID
        self.textInputSurface = textInputSurface
        self.editEntryCorrelationID = editEntryCorrelationID
        self.onTextChanged = onTextChanged
        self.onReturnWithoutShift = onReturnWithoutShift
        self.onReturnAtSelection = onReturnAtSelection
        self.onDeleteBackwardAtDocumentStart = onDeleteBackwardAtDocumentStart
        self.onMoveUp = onMoveUp
        self.onMoveDown = onMoveDown
        self.onEscapePressed = onEscapePressed
        self.onTabPressed = onTabPressed
        self.onFocusRequested = onFocusRequested
        self.onDoubleTapSelection = onDoubleTapSelection
        self.onScribbleDidFinishWord = onScribbleDidFinishWord
        self.proofreadingFindings = proofreadingFindings
        self.proofreadingUnderlineColor = proofreadingUnderlineColor
        self.onMarkedWordTap = onMarkedWordTap
        self.isInputLocked = isInputLocked
        self.allowsFocusAcquisition = allowsFocusAcquisition
        self.keepsKeyboardLocked = keepsKeyboardLocked
        self.emphasisMenu = emphasisMenu
    }

    func makeCoordinator() -> Coordinator {
        Coordinator(parent: self)
    }

    func makeUIView(context: Context) -> SubtitleMultilineUITextView {
        let _ = logKeyboardLifecycleFunction()
        let textView = SubtitleMultilineUITextView()
        textView.shortcutLocalization = appUILocalization
        textView.keyboardShortcutOverrides = appKeyboardShortcutOverrides
        textView.tintColor = UIColor(EditorAccentThemeRuntime.currentTheme.alertAccent)
        textView.keyboardAppearance = softwareKeyboardAppearance
        textView.delegate = context.coordinator
        textView.font = font
        textView.textColor = UIColor(textColor)
        textView.textAlignment = textAlignment
        textView.text = SubtitleMultilineTextPolicy.clampedToMaxLines(text)
        textView.backgroundColor = .clear
        textView.isOpaque = false
        textView.isScrollEnabled = false
        textView.textContainerInset = .zero
        textView.textContainer.lineFragmentPadding = 0
        textView.textContainer.maximumNumberOfLines = SubtitleMultilineTextPolicy.maxExplicitLineCount
        textView.textContainer.lineBreakMode = .byTruncatingTail
        textView.autocorrectionType = .no
        textView.autocapitalizationType = .none
        textView.smartDashesType = .no
        textView.smartQuotesType = .no
        textView.keyboardDismissMode = .none
        textView.returnKeyType = .default
        textView.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        textView.setContentCompressionResistancePriority(.defaultLow, for: .vertical)
        textView.accessibilityIdentifier = accessibilityIdentifier
        textView.isInputLocked = isInputLocked
        textView.suppressesSoftwareKeyboard = suppressesSoftwareKeyboard
        context.coordinator.installDiagnostics(on: textView)
        let proofreadingMarkedTap = UITapGestureRecognizer(
            target: context.coordinator,
            action: #selector(Coordinator.handleProofreadingMarkedTap(_:))
        )
        proofreadingMarkedTap.numberOfTapsRequired = 1
        proofreadingMarkedTap.cancelsTouchesInView = true
        proofreadingMarkedTap.delegate = context.coordinator
        let proofreadingDoubleTap = UITapGestureRecognizer(
            target: context.coordinator,
            action: #selector(Coordinator.handleProofreadingDoubleTap(_:))
        )
        proofreadingDoubleTap.numberOfTapsRequired = 2
        proofreadingDoubleTap.cancelsTouchesInView = false
        proofreadingDoubleTap.delegate = context.coordinator
        proofreadingMarkedTap.require(toFail: proofreadingDoubleTap)
        context.coordinator.proofreadingMarkedTapRecognizer = proofreadingMarkedTap
        textView.addGestureRecognizer(proofreadingMarkedTap)
        textView.addGestureRecognizer(proofreadingDoubleTap)
        let scribbleInteraction = UIScribbleInteraction(delegate: context.coordinator)
        textView.addInteraction(scribbleInteraction)
        textView.onReturnWithoutShift = {
            context.coordinator.parent.onReturnWithoutShift()
        }
        textView.onDeleteBackwardAtDocumentStart = {
            context.coordinator.parent.onDeleteBackwardAtDocumentStart?() ?? false
        }
        textView.onMoveUp = {
            context.coordinator.parent.onMoveUp?()
        }
        textView.onMoveDown = {
            context.coordinator.parent.onMoveDown?()
        }
        textView.onEscapePressed = {
            context.coordinator.parent.onEscapePressed?()
        }
        textView.onTabPressed = {
            context.coordinator.parent.onTabPressed?()
        }
        context.coordinator.bindSynchronizedText(to: textView)
        context.coordinator.logTextFocusEvent(
            phase: "text_view_created",
            textView: textView,
            fields: [
                "allows_focus_acquisition": .bool(allowsFocusAcquisition),
                "keeps_keyboard_locked": .bool(keepsKeyboardLocked),
                "suppresses_software_keyboard": .bool(suppressesSoftwareKeyboard)
            ],
            flush: true
        )
        return textView
    }

    func updateUIView(_ uiView: SubtitleMultilineUITextView, context: Context) {
        let _ = logKeyboardLifecycleFunction()
        context.coordinator.parent = self
        uiView.tintColor = UIColor(EditorAccentThemeRuntime.currentTheme.alertAccent)
        if uiView.keyboardAppearance != softwareKeyboardAppearance {
            uiView.keyboardAppearance = softwareKeyboardAppearance
            if uiView.isFirstResponder && !suppressesSoftwareKeyboard {
                uiView.reloadInputViews()
            }
        }
        uiView.font = font
        uiView.textColor = UIColor(textColor)
        uiView.textAlignment = textAlignment
        uiView.accessibilityIdentifier = accessibilityIdentifier
        uiView.isInputLocked = isInputLocked
        uiView.shortcutLocalization = appUILocalization
        let overridesChanged = uiView.keyboardShortcutOverrides != appKeyboardShortcutOverrides
        uiView.keyboardShortcutOverrides = appKeyboardShortcutOverrides
        if overridesChanged && uiView.isFirstResponder { uiView.reloadInputViews() }
        uiView.suppressesSoftwareKeyboard = suppressesSoftwareKeyboard
        context.coordinator.installDiagnostics(on: uiView)
        uiView.onReturnWithoutShift = {
            context.coordinator.parent.onReturnWithoutShift()
        }
        uiView.onDeleteBackwardAtDocumentStart = {
            context.coordinator.parent.onDeleteBackwardAtDocumentStart?() ?? false
        }
        uiView.onMoveUp = {
            context.coordinator.parent.onMoveUp?()
        }
        uiView.onMoveDown = {
            context.coordinator.parent.onMoveDown?()
        }
        uiView.onEscapePressed = {
            context.coordinator.parent.onEscapePressed?()
        }
        uiView.onTabPressed = {
            context.coordinator.parent.onTabPressed?()
        }
        uiView.onUserRequestedKeyboardDismiss = {
            [weak keyboardNavigationController] in
            keyboardNavigationController?
                .requestSoftwareKeyboardDismissFromResponder(
                    source: "subtitle_text_view"
                ) ?? false
        }
        uiView.shouldTreatBlockedResignAsUserKeyboardDismiss = {
            [weak uiView, weak keyboardNavigationController] in
            guard let uiView, let keyboardNavigationController else {
                return false
            }
            return UIApplication.shared.applicationState == .active
                && uiView.window != nil
                && uiView.isFirstResponder
                && keyboardNavigationController
                    .classifySoftwareKeyboardDismissFromResponder(
                        source: "subtitle_text_view",
                        focusOwnerID:
                            context.coordinator.diagnosticTextInputID
                    )
        }
        uiView.shouldBlockResignFirstResponder = {
            let parent = context.coordinator.parent
            guard let keyboardNavigationSegmentID = parent.keyboardNavigationSegmentID else {
                return parent.keepsKeyboardLocked
                    || parent.locksSoftwareKeyboardForPersistentEditing
            }
            return parent.keyboardNavigationController.shouldBlockKeyboardResignDuringNavigation(
                for: keyboardNavigationSegmentID,
                keepsPersistentSoftwareKeyboardSession:
                    parent.keepsKeyboardLocked
                    || parent.locksSoftwareKeyboardForPersistentEditing
            )
        }

        let synchronizedState = keyboardNavigationSegmentID.flatMap { segmentID in
            textSynchronizationStore.state.flatMap {
                $0.segmentID == segmentID ? $0 : nil
            }
        }
        let renderedText = (!uiView.isFirstResponder ? synchronizedState?.text : nil) ?? text
        let clampedText = SubtitleMultilineTextPolicy.clampedToMaxLines(renderedText)
        if uiView.text != clampedText {
            uiView.text = clampedText
            uiView.setNeedsDisplay()
        }
        let currentFindings = proofreadingFindings.filter {
            $0.sourceText == clampedText
                && SubtitleProofreadingPolicy.wordRange(
                    validating: $0.wordRange,
                    in: clampedText
                ) != nil
        }
        uiView.proofreadingRanges = currentFindings.map(\.wordRange)
        uiView.proofreadingUnderlineColor = UIColor(proofreadingUnderlineColor)
        uiView.accessibilityCustomActions = currentFindings.map { finding in
            UIAccessibilityCustomAction(
                name: "\(finding.originalWord), \(appUILocalization.text(AppUIStrings.subtitleProofreadingShowSuggestionsTitle))"
            ) { [weak uiView, weak coordinator = context.coordinator] _ in
                guard let uiView, let coordinator,
                      let request = coordinator.proofreadingRequest(
                        for: finding,
                        in: uiView
                      ) else {
                    return false
                }
                coordinator.parent.onMarkedWordTap?(request)
                return true
            }
        }
        if uiView.isFirstResponder,
           let keyboardNavigationSegmentID {
            keyboardNavigationController.applyPendingDocumentEndCaretIfNeeded(
                to: uiView,
                segmentID: keyboardNavigationSegmentID
            )
        }
        uiView.mirroredCaretRange = uiView.isFirstResponder ? nil : synchronizedState?.selectedRange
        context.coordinator.bindSynchronizedText(to: uiView)
        if synchronizedState == nil, text != clampedText {
            DispatchQueue.main.async {
                text = clampedText
            }
        }

        context.coordinator.logRepresentableUpdateIfNeeded(textView: uiView)
        if !allowsFocusAcquisition {
            context.coordinator.cancelPendingFocusRetry()
        } else if isFocused, !uiView.isFirstResponder {
            context.coordinator.requestFocus(for: uiView)
        } else if !isFocused, uiView.isFirstResponder {
            context.coordinator.cancelPendingFocusRetry()
            let focusAdmissionDecision =
                context.coordinator.focusAdmissionDecision(for: uiView)
            if context.coordinator.repairParentFocusFromLiveResponderIfNeeded(
                uiView,
                decision: focusAdmissionDecision,
                requestStage: "representable_update"
            ) {
                return
            }
            // Flicker fix (deep-research 07-18, iPad soft keyboard): during an
            // active row-to-row TRANSFER, do NOT synchronously resign the
            // outgoing view. That resign is synchronous while the incoming row's
            // become is async, so it opens a first-responder gap — the keyboard
            // animates out (498→0) then back in (0→498). Letting UIKit auto-resign
            // the old view when the incoming responder becomes first responder
            // (become-first) removes the gap. Gated narrowly on an in-flight
            // transfer (the exact flicker window), so a terminal blur / dismiss
            // still resigns normally (no keyboard-stuck regression).
            if keyboardNavigationController.pendingSubtitleEditorTransferTargetID != nil {
                context.coordinator.logTextFocusEvent(
                    phase: "representable_resign_deferred_for_transfer",
                    textView: uiView,
                    fields: ["resign_result": .bool(false)],
                    flush: true
                )
            } else {
                let resigned = uiView.resignFirstResponderForFocusStateUpdate()
                context.coordinator.logTextFocusEvent(
                    phase: "representable_requested_resign",
                    textView: uiView,
                    fields: ["resign_result": .bool(resigned)],
                    flush: true
                )
            }
        } else {
            context.coordinator.cancelPendingFocusRetry()
        }
    }

    static func dismantleUIView(_ uiView: SubtitleMultilineUITextView, coordinator: Coordinator) {
        let _ = logKeyboardLifecycleFunction()
        let controller = coordinator.parent.keyboardNavigationController
        let segmentID = coordinator.parent.keyboardNavigationSegmentID
        let shouldPrepareRetention =
            KeyboardNavigationOverlayPolicy
                .shouldPrepareKeyboardRetentionBeforeTextInputDismantle(
                    isTextViewFirstResponder: uiView.isFirstResponder,
                    isParentFocused: coordinator.parent.isFocused,
                    allowsFocusAcquisition: coordinator.parent.allowsFocusAcquisition,
                    hasPendingExplicitKeyboardHide:
                        controller.suppressesUnsolicitedSoftwareKeyboardRaise,
                    suppressesSoftwareKeyboard:
                        coordinator.parent.suppressesSoftwareKeyboard
                )
        if shouldPrepareRetention, let segmentID {
            // The current view still owns first responder at this exact point.
            // Transfer synchronously to the stable hidden field before SwiftUI
            // removes it; the replacement view will reacquire and complete the
            // same-segment transfer without a keyboard-down animation.
            controller.prepareSubtitleEditorTransfer(
                to: segmentID,
                preserveKeyboard: true
            )
            coordinator.logTextFocusEvent(
                phase: "text_view_dismantle_retention_prepared",
                textView: uiView,
                fields: [
                    "target_segment_id": .string(segmentID.uuidString),
                    "retention_prepared_before_dismantle": .bool(true)
                ],
                flush: true
            )
        }
        coordinator.logTextFocusEvent(
            phase: "text_view_dismantling",
            textView: uiView,
            fields: [
                "retention_prepared_before_dismantle": .bool(
                    shouldPrepareRetention && segmentID != nil
                ),
                "suppresses_software_keyboard": .bool(
                    coordinator.parent.suppressesSoftwareKeyboard
                )
            ],
            flush: true
        )
        coordinator.isDismantled = true
        coordinator.disconnectSynchronizedText()
        coordinator.cancelPendingFocusRetry()
        uiView.clearKeyboardCallbacks()
        if let segmentID = coordinator.parent.keyboardNavigationSegmentID {
            coordinator.parent.keyboardNavigationController.unregisterDismantledTextView(
                uiView,
                segmentID: segmentID
            )
        }
        controller.releaseSubtitleTextInputFocusOwner(
            id: coordinator.diagnosticTextInputID
        )
    }

    final class Coordinator: NSObject, UITextViewDelegate, UIGestureRecognizerDelegate, UIScribbleInteractionDelegate {
        private static let focusRetryDelay: TimeInterval = 0.08
        private static let maximumFocusRetryAttempts = 12

        var parent: SubtitleMultilineTextInputView
        var isDismantled = false
        let diagnosticTextInputID = UUID()
        var diagnosticsLogger = InteractionDiagnosticsLogger.shared
        private var pendingFocusRetryWorkItem: DispatchWorkItem?
        private var lastRepresentableFocusState: Bool?
        private var lastAllowsFocusAcquisition: Bool?
        private var lastSuppressesSoftwareKeyboard: Bool?
        private var lastFirstResponderState: Bool?
        private var focusAttemptSequence = 0
        private var synchronizedTextSubscription: AnyCancellable?
        private weak var synchronizedTextStore: EditorTextSynchronizationStore?
        private weak var synchronizedTextView: SubtitleMultilineUITextView?
        weak var proofreadingMarkedTapRecognizer: UITapGestureRecognizer?

        init(parent: SubtitleMultilineTextInputView) {
            self.parent = parent
        }

        func bindSynchronizedText(to textView: SubtitleMultilineUITextView) {
            let store = parent.keyboardNavigationController.textSynchronizationStore
            guard synchronizedTextStore !== store || synchronizedTextView !== textView else { return }
            synchronizedTextStore = store
            synchronizedTextView = textView
            synchronizedTextSubscription = store.$state.sink { [weak self, weak textView] state in
                guard let self, let textView, !self.isDismantled, !textView.isFirstResponder else { return }
                let matchingState = state?.segmentID == self.parent.keyboardNavigationSegmentID ? state : nil
                let renderedText = SubtitleMultilineTextPolicy.clampedToMaxLines(
                    matchingState?.text ?? self.parent.text
                )
                if textView.text != renderedText { textView.text = renderedText }
                textView.mirroredCaretRange = matchingState?.selectedRange
            }
        }

        func disconnectSynchronizedText() {
            synchronizedTextSubscription?.cancel()
            synchronizedTextSubscription = nil
            synchronizedTextStore = nil
            synchronizedTextView = nil
        }

        @objc func handleProofreadingMarkedTap(
            _ recognizer: UITapGestureRecognizer
        ) {
            guard let textView = recognizer.view as? SubtitleMultilineUITextView,
                  let finding = proofreadingFinding(
                    at: recognizer.location(in: textView),
                    in: textView
                  ),
                  let request = proofreadingRequest(for: finding, in: textView) else {
                return
            }
            parent.onMarkedWordTap?(request)
        }

        private func proofreadingFinding(
            at location: CGPoint,
            in textView: SubtitleMultilineUITextView
        ) -> SubtitleProofreadingFinding? {
            guard parent.onMarkedWordTap != nil,
                  let text = textView.text,
                  !parent.proofreadingFindings.isEmpty else {
                return nil
            }
            let textContainerLocation = CGPoint(
                x: location.x - textView.textContainerInset.left
                    + textView.contentOffset.x,
                y: location.y - textView.textContainerInset.top
                    + textView.contentOffset.y
            )
            var fraction: CGFloat = 0
            let glyphIndex = textView.layoutManager.glyphIndex(
                for: textContainerLocation,
                in: textView.textContainer,
                fractionOfDistanceThroughGlyph: &fraction
            )
            guard glyphIndex < textView.layoutManager.numberOfGlyphs else { return nil }
            let glyphRect = textView.layoutManager.boundingRect(
                forGlyphRange: NSRange(location: glyphIndex, length: 1),
                in: textView.textContainer
            ).offsetBy(
                dx: textView.textContainerInset.left - textView.contentOffset.x,
                dy: textView.textContainerInset.top - textView.contentOffset.y
            )
            guard glyphRect.insetBy(dx: -2, dy: -2).contains(location) else { return nil }
            let characterIndex = textView.layoutManager
                .characterIndexForGlyph(at: glyphIndex)
            return parent.proofreadingFindings.first(where: {
                $0.sourceText == text
                    && NSLocationInRange(characterIndex, $0.wordRange)
            })
        }

        func proofreadingRequest(
            for finding: SubtitleProofreadingFinding,
            in textView: SubtitleMultilineUITextView
        ) -> SubtitleProofreadingRequest? {
            guard let text = textView.text,
                  text == finding.sourceText,
                  SubtitleProofreadingPolicy.wordRange(
                    validating: finding.wordRange,
                    in: text
                  ) != nil,
                  let rect = textView.proofreadingRect(for: finding.wordRange) else {
                return nil
            }
            return SubtitleProofreadingRequest(
                segmentID: finding.segmentID,
                sourceText: text,
                sourceRevision: finding.sourceRevision,
                wordRange: finding.wordRange,
                anchorScreenRect: textView.convert(
                    rect.insetBy(dx: -2, dy: -1),
                    to: nil
                ),
                protectedTextScreenRect: textView.convert(textView.bounds, to: nil),
                seedWordSuggestions: finding.suggestions
            )
        }

        @objc func handleProofreadingDoubleTap(_ recognizer: UITapGestureRecognizer) {
            guard let textView = recognizer.view as? UITextView else { return }
            DispatchQueue.main.async { [weak self, weak textView] in
                guard let self, let textView,
                      let text = textView.text,
                      let range = SubtitleProofreadingPolicy.wordRange(
                        validating: textView.selectedRange,
                        in: text
                      ) else {
                    return
                }
                let glyphRange = textView.layoutManager.glyphRange(
                    forCharacterRange: range,
                    actualCharacterRange: nil
                )
                let anchor = textView.layoutManager.boundingRect(
                    forGlyphRange: glyphRange,
                    in: textView.textContainer
                ).offsetBy(
                    dx: textView.textContainerInset.left,
                    dy: textView.textContainerInset.top
                )
                self.parent.onDoubleTapSelection?(
                    range,
                    textView.convert(anchor.insetBy(dx: -2, dy: -1), to: nil),
                    textView.convert(textView.bounds, to: nil)
                )
            }
        }

        func scribbleInteractionDidFinishWriting(_ interaction: UIScribbleInteraction) {
            guard let textView = interaction.view as? UITextView else { return }
            DispatchQueue.main.async { [weak self, weak textView] in
                guard let self, let textView else { return }
                self.notifyScribbleFinishedWord(in: textView)
            }
        }

        func notifyScribbleFinishedWord(in textView: UITextView) {
            guard let text = textView.text, !text.isEmpty else { return }
            let length = (text as NSString).length
            let caret = textView.selectedRange.location
            let probeOffsets = [caret, max(0, caret - 1)]
            var resolvedRange: NSRange?
            for offset in probeOffsets where offset >= 0 && offset < length {
                if let candidate = SubtitleProofreadingPolicy.wordRange(
                    containingUTF16Offset: offset,
                    in: text
                ) {
                    resolvedRange = candidate
                    break
                }
            }
            guard let range = resolvedRange else { return }
            let glyphRange = textView.layoutManager.glyphRange(
                forCharacterRange: range,
                actualCharacterRange: nil
            )
            let anchor = textView.layoutManager.boundingRect(
                forGlyphRange: glyphRange,
                in: textView.textContainer
            ).offsetBy(
                dx: textView.textContainerInset.left,
                dy: textView.textContainerInset.top
            )
            parent.onScribbleDidFinishWord?(
                range,
                textView.convert(anchor.insetBy(dx: -2, dy: -1), to: nil),
                textView.convert(textView.bounds, to: nil)
            )
        }

        func gestureRecognizer(
            _ gestureRecognizer: UIGestureRecognizer,
            shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer
        ) -> Bool {
            if gestureRecognizer === proofreadingMarkedTapRecognizer
                || otherGestureRecognizer === proofreadingMarkedTapRecognizer {
                return false
            }
            return true
        }

        func gestureRecognizer(
            _ gestureRecognizer: UIGestureRecognizer,
            shouldReceive touch: UITouch
        ) -> Bool {
            guard gestureRecognizer === proofreadingMarkedTapRecognizer,
                  let textView = gestureRecognizer.view as? SubtitleMultilineUITextView else {
                return true
            }
            return proofreadingFinding(
                at: touch.location(in: textView),
                in: textView
            ) != nil
        }

        func installDiagnostics(on textView: SubtitleMultilineUITextView) {
            textView.onEditingDiagnostic = { [weak self, weak textView] phase, fields in
                guard let self, let textView else { return }
                self.logTextFocusEvent(phase: phase, textView: textView, fields: fields)
            }
            textView.onFirstResponderTransition = { [weak self, weak textView] phase, result in
                guard let self, let textView else { return }
                self.logTextFocusEvent(
                    phase: phase,
                    textView: textView,
                    fields: ["responder_transition_result": .bool(result)],
                    flush: true
                )
            }
            textView.onSoftwareKeyboardSuppressionChanged = { [weak self, weak textView] suppressed in
                guard let self, let textView else { return }
                self.logTextFocusEvent(
                    phase: "software_keyboard_suppression_changed",
                    textView: textView,
                    fields: ["suppresses_software_keyboard": .bool(suppressed)],
                    flush: true
                )
            }
        }

        func logRepresentableUpdateIfNeeded(textView: SubtitleMultilineUITextView) {
            let changed =
                lastRepresentableFocusState != parent.isFocused
                || lastAllowsFocusAcquisition != parent.allowsFocusAcquisition
                || lastSuppressesSoftwareKeyboard != parent.suppressesSoftwareKeyboard
                || lastFirstResponderState != textView.isFirstResponder
            guard changed else { return }
            lastRepresentableFocusState = parent.isFocused
            lastAllowsFocusAcquisition = parent.allowsFocusAcquisition
            lastSuppressesSoftwareKeyboard = parent.suppressesSoftwareKeyboard
            lastFirstResponderState = textView.isFirstResponder
            logTextFocusEvent(
                phase: "representable_update_focus_policy",
                textView: textView,
                fields: [
                    "allows_focus_acquisition": .bool(parent.allowsFocusAcquisition),
                    "keeps_keyboard_locked": .bool(parent.keepsKeyboardLocked),
                    "suppresses_software_keyboard": .bool(
                        parent.suppressesSoftwareKeyboard
                    ),
                    "has_pending_focus_retry": .bool(pendingFocusRetryWorkItem != nil)
                ]
            )
        }

        func requestFocus(for textView: SubtitleMultilineUITextView) {
            let _ = logKeyboardLifecycleFunction()
            cancelPendingFocusRetry()
            focusAttemptSequence += 1
            guard parent.allowsFocusAcquisition else {
                parent.isFocused = false
                logTextFocusEvent(
                    phase: "focus_request_rejected_disallowed_acquisition",
                    textView: textView,
                    fields: ["request_stage": .string("request_focus")],
                    flush: true
                )
                return
            }
            guard claimFocusOwnership(for: textView) else {
                logTextFocusEvent(
                    phase: "focus_request_rejected_competing_surface",
                    textView: textView,
                    fields: [
                        "text_input_surface": .string(
                            parent.textInputSurface.rawValue
                        )
                    ],
                    flush: true
                )
                return
            }
            guard !shouldSuppressFocusForExplicitKeyboardHide() else {
                parent.isFocused = false
                logTextFocusEvent(
                    phase: "suppressed_recent_touch_refocus_for_explicit_hide",
                    textView: textView,
                    fields: ["request_stage": .string("request_focus")],
                    flush: true
                )
                return
            }
            logTextFocusEvent(
                phase: "focus_requested",
                textView: textView,
                fields: ["max_retry_attempts": .int(Self.maximumFocusRetryAttempts)]
            )
            scheduleFocusRetry(
                for: textView,
                remainingAttempts: Self.maximumFocusRetryAttempts,
                delay: 0
            )
        }

        func cancelPendingFocusRetry() {
            let _ = logKeyboardLifecycleFunction()
            pendingFocusRetryWorkItem?.cancel()
            pendingFocusRetryWorkItem = nil
        }

        func focusAdmissionDecision(
            for textView: SubtitleMultilineUITextView
        ) -> SubtitleTextFocusAdmissionDecision {
            let hasPendingExplicitKeyboardHide: Bool
            if let segmentID = parent.keyboardNavigationSegmentID {
                hasPendingExplicitKeyboardHide =
                    parent.keyboardNavigationController.shouldSuppressRefocusAfterExplicitHide(
                        for: segmentID
                    )
            } else {
                hasPendingExplicitKeyboardHide =
                    parent.keyboardNavigationController
                        .suppressesUnsolicitedSoftwareKeyboardRaise
            }
            return KeyboardNavigationOverlayPolicy.subtitleTextFocusAdmissionDecision(
                allowsFocusAcquisition: parent.allowsFocusAcquisition,
                hasPendingExplicitKeyboardHide: hasPendingExplicitKeyboardHide,
                isParentFocused: parent.isFocused,
                isTextViewFirstResponder: textView.isFirstResponder
            )
        }

        @discardableResult
        func repairParentFocusFromLiveResponderIfNeeded(
            _ textView: SubtitleMultilineUITextView,
            decision: SubtitleTextFocusAdmissionDecision,
            requestStage: String
        ) -> Bool {
            let _ = logKeyboardLifecycleFunction(
                fields: [
                    "request_stage": .string(requestStage),
                    "focus_admission_decision": .string(String(describing: decision)),
                    "is_parent_focused": .bool(parent.isFocused),
                    "is_first_responder": .bool(textView.isFirstResponder),
                    "window_attached": .bool(textView.window != nil)
                ],
                flush: decision == .acceptExistingFocus,
                minimumInterval: 0
            )
            guard decision == .acceptExistingFocus,
                  textView.isFirstResponder,
                  !parent.isFocused else {
                return false
            }
            // UIKit still owns the active input. SwiftUI can publish a stale
            // false FocusState at the end of a preserving trackpad gesture.
            // Repair that binding before `updateUIView` resigns the only live
            // responder and starts a keyboard-down animation.
            parent.isFocused = true
            logTextFocusEvent(
                phase: "repaired_parent_focus_from_live_responder",
                textView: textView,
                fields: ["request_stage": .string(requestStage)],
                flush: true
            )
            return true
        }

        private func scheduleFocusRetry(
            for textView: SubtitleMultilineUITextView,
            remainingAttempts: Int,
            delay: TimeInterval
        ) {
            let _ = logKeyboardLifecycleFunction()
            cancelPendingFocusRetry()
            let workItem = DispatchWorkItem { [weak self, weak textView] in
                guard let self else {
                    return
                }
                self.pendingFocusRetryWorkItem = nil
                guard let textView else {
                    return
                }
                let attemptNumber =
                    Self.maximumFocusRetryAttempts - remainingAttempts + 1
                self.logTextFocusEvent(
                    phase: "focus_retry_attempt",
                    textView: textView,
                    fields: [
                        "focus_attempt_sequence": .int(self.focusAttemptSequence),
                        "focus_retry_attempt": .int(attemptNumber),
                        "remaining_retry_attempts": .int(remainingAttempts),
                        "parent_focus_still_requested": .bool(self.parent.isFocused),
                        "coordinator_dismantled": .bool(self.isDismantled)
                    ]
                )
                guard self.parent.isFocused,
                      !self.isDismantled,
                      !textView.isFirstResponder else {
                    self.logTextFocusEvent(
                        phase: "focus_retry_cancelled_by_state",
                        textView: textView,
                        fields: [
                            "focus_attempt_sequence": .int(self.focusAttemptSequence),
                            "focus_retry_attempt": .int(attemptNumber)
                        ],
                        flush: true
                    )
                    return
                }
                guard self.parent.allowsFocusAcquisition else {
                    self.parent.isFocused = false
                    self.logTextFocusEvent(
                        phase: "focus_retry_cancelled_disallowed_acquisition",
                        textView: textView,
                        fields: [
                            "focus_attempt_sequence": .int(self.focusAttemptSequence),
                            "focus_retry_attempt": .int(attemptNumber)
                        ],
                        flush: true
                    )
                    return
                }
                guard self.claimFocusOwnership(for: textView) else {
                    self.logTextFocusEvent(
                        phase: "focus_retry_cancelled_competing_surface",
                        textView: textView,
                        fields: [
                            "focus_attempt_sequence": .int(
                                self.focusAttemptSequence
                            ),
                            "focus_retry_attempt": .int(attemptNumber),
                            "text_input_surface": .string(
                                self.parent.textInputSurface.rawValue
                            )
                        ],
                        flush: true
                    )
                    return
                }
                guard !self.shouldSuppressFocusForExplicitKeyboardHide() else {
                    self.parent.isFocused = false
                    self.logTextFocusEvent(
                        phase: "suppressed_recent_touch_refocus_for_explicit_hide",
                        textView: textView,
                        fields: ["request_stage": .string("retry")],
                        flush: true
                    )
                    return
                }
                let wasWindowAttached = textView.window != nil
                let becameFirstResponder: Bool
                if !wasWindowAttached {
                    becameFirstResponder = false
                } else if let segmentID = self.parent.keyboardNavigationSegmentID {
                    becameFirstResponder = self.parent.keyboardNavigationController
                        .performTextViewFocusHandoff(to: segmentID) {
                            textView.becomeFirstResponder()
                        }
                } else {
                    becameFirstResponder = textView.becomeFirstResponder()
                }
                self.logTextFocusEvent(
                    phase: "become_first_responder_attempt_completed",
                    textView: textView,
                    fields: [
                        "focus_attempt_sequence": .int(self.focusAttemptSequence),
                        "focus_retry_attempt": .int(attemptNumber),
                        "window_attached_before_attempt": .bool(wasWindowAttached),
                        "become_first_responder_result": .bool(becameFirstResponder)
                    ],
                    flush: !becameFirstResponder && remainingAttempts == 0
                )
                if becameFirstResponder {
                    self.logTextFocusEvent(
                        phase: "focus_acquired",
                        textView: textView,
                        fields: [
                            "remaining_retry_attempts": .int(remainingAttempts),
                            "used_retry_attempts": .int(Self.maximumFocusRetryAttempts - remainingAttempts)
                        ],
                        flush: true
                    )
                    return
                }
                guard remainingAttempts > 0 else {
                    self.logTextFocusEvent(
                        phase: "focus_retry_exhausted",
                        textView: textView,
                        fields: [
                            "remaining_retry_attempts": .int(remainingAttempts),
                            "used_retry_attempts": .int(Self.maximumFocusRetryAttempts)
                        ],
                        flush: true
                    )
                    return
                }
                self.scheduleFocusRetry(
                    for: textView,
                    remainingAttempts: remainingAttempts - 1,
                    delay: Self.focusRetryDelay
                )
            }
            pendingFocusRetryWorkItem = workItem
            DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: workItem)
        }

        private func shouldSuppressFocusForExplicitKeyboardHide() -> Bool {
            let _ = logKeyboardLifecycleFunction()
            guard let keyboardNavigationSegmentID = parent.keyboardNavigationSegmentID else {
                // Owner 668: a view with no segment used to be exempt from the
                // hide entirely, which is the opposite of what
                // `focusAdmissionDecision` does for the same case. A rebuilt
                // view can reach `requestFocus` before its segment binding is
                // installed, so the un-segmented case must be at least as
                // strict, not less.
                return parent.keyboardNavigationController
                    .suppressesUnsolicitedSoftwareKeyboardRaise
            }
            return parent.keyboardNavigationController.shouldSuppressRefocusAfterExplicitHide(
                for: keyboardNavigationSegmentID
            )
        }

        private func claimFocusOwnership(
            for textView: SubtitleMultilineUITextView
        ) -> Bool {
            guard let mode = parent.keyboardNavigationMode,
                  let segmentID = parent.keyboardNavigationSegmentID else {
                return true
            }
            return parent.keyboardNavigationController
                .claimSubtitleTextInputFocusOwner(
                    id: diagnosticTextInputID,
                    textView: textView,
                    surface: parent.textInputSurface,
                    mode: mode,
                    segmentID: segmentID
                )
        }

        func logTextFocusEvent(
            phase: String,
            textView: UITextView,
            fields additionalFields: [String: AutomationLogValue] = [:],
            flush: Bool = false
        ) {
            let selection = textView.selectedRange
            let liveText = textView.text ?? ""
            let markedRange = textView.markedTextRange.map {
                NSRange(
                    location: textView.offset(from: textView.beginningOfDocument, to: $0.start),
                    length: textView.offset(from: $0.start, to: $0.end)
                )
            }
            let synchronized = parent.keyboardNavigationController.synchronizedTextState
            var fields: [String: AutomationLogValue] = [
                "input_kind": .string("text_focus"),
                "phase": .string(phase),
                "screen": .string("editor"),
                "keyboard_lifecycle_id": .string(
                    parent.keyboardNavigationController.diagnosticLifecycleID.uuidString
                ),
                "text_input_lifecycle_id": .string(diagnosticTextInputID.uuidString),
                "screen_mode": .string(parent.isFocused ? "editor_text_editing" : "editor"),
                "accessibility_id": .string(textView.accessibilityIdentifier ?? ""),
                "segment_id": .string(parent.keyboardNavigationSegmentID?.uuidString ?? ""),
                "edit_entry_correlation_id": .string(
                    parent.editEntryCorrelationID?.uuidString ?? ""
                ),
                "keyboard_navigation_mode": .string(parent.keyboardNavigationMode.map { "\($0)" } ?? ""),
                "text_input_surface": .string(parent.textInputSurface.rawValue),
                "is_window_attached": .bool(textView.window != nil),
                "is_first_responder": .bool(textView.isFirstResponder),
                "is_parent_focused": .bool(parent.isFocused),
                "is_dismantled": .bool(isDismantled),
                "text_length": .int(liveText.count),
                "utf16_length": .int((liveText as NSString).length),
                "selection_location": .int(selection.location == NSNotFound ? -1 : selection.location),
                "selection_length": .int(selection.length),
                "is_composing": .bool(markedRange != nil),
                "marked_location": .int(markedRange?.location ?? -1),
                "marked_length": .int(markedRange?.length ?? 0),
                "is_input_locked": .bool(parent.isInputLocked),
                "synchronized_segment_id": .string(synchronized?.segmentID.uuidString ?? ""),
                "synchronized_selection_location": .int(synchronized?.selectedRange.location ?? -1),
                "synchronized_selection_length": .int(synchronized?.selectedRange.length ?? 0),
                "synchronized_matches_live": .bool(
                    synchronized?.segmentID == parent.keyboardNavigationSegmentID
                        && synchronized?.selectedRange == selection
                        && synchronized?.text == liveText
                )
            ]
            fields.merge(additionalFields, uniquingKeysWith: { _, new in new })
            diagnosticsLogger.log(
                "input_text_focus",
                fields: fields,
                flush: flush
            )
        }

        func textViewDidBeginEditing(_ textView: UITextView) {
            let _ = logKeyboardLifecycleFunction()
            logTextFocusEvent(
                phase: "did_begin_editing",
                textView: textView,
                flush: true
            )
            parent.isFocused = true
            if let textView = textView as? SubtitleMultilineUITextView,
               let keyboardNavigationMode = parent.keyboardNavigationMode,
               let keyboardNavigationSegmentID = parent.keyboardNavigationSegmentID {
                guard claimFocusOwnership(for: textView) else {
                    parent.isFocused = false
                    _ = textView.resignFirstResponderForFocusStateUpdate()
                    logTextFocusEvent(
                        phase: "did_begin_rejected_competing_surface",
                        textView: textView,
                        flush: true
                    )
                    return
                }
                parent.keyboardNavigationController.register(
                    textView: textView,
                    mode: keyboardNavigationMode,
                    segmentID: keyboardNavigationSegmentID
                )
                parent.keyboardNavigationController.applyPendingDocumentEndCaretIfNeeded(
                    to: textView,
                    segmentID: keyboardNavigationSegmentID
                )
                parent.keyboardNavigationController.completeSubtitleEditorTransferIfNeeded(
                    focusedSegmentID: keyboardNavigationSegmentID
                )
            }
        }

        func textViewDidEndEditing(_ textView: UITextView) {
            let _ = logKeyboardLifecycleFunction()
            SubtitleTextCompositionState.update(
                segmentID: parent.keyboardNavigationSegmentID,
                isComposing: false
            )
            if isDismantled {
                logTextFocusEvent(
                    phase: "did_end_ignored_dismantled",
                    textView: textView,
                    flush: true
                )
                return
            }
            let shouldIgnoreFocusLossDuringAcquisition: Bool
            if let textView = textView as? SubtitleMultilineUITextView,
               let keyboardNavigationSegmentID = parent.keyboardNavigationSegmentID {
                let keyboardNavigationController = parent.keyboardNavigationController
                shouldIgnoreFocusLossDuringAcquisition =
                    keyboardNavigationController.shouldIgnoreFocusLossDuringSubtitleEditorAcquisition(
                        for: keyboardNavigationSegmentID
                    )
                let endedActiveRegistration = keyboardNavigationController.unregister(
                    textView: textView,
                    segmentID: keyboardNavigationSegmentID
                )
                if !endedActiveRegistration {
                    if keyboardNavigationController.shouldSuppressRefocusAfterExplicitHide(
                        for: keyboardNavigationSegmentID
                    ) {
                        cancelPendingFocusRetry()
                        parent.isFocused = false
                        logTextFocusEvent(
                            phase: "suppressed_recent_touch_refocus_for_explicit_hide",
                            textView: textView,
                            fields: ["request_stage": .string("did_end_stale_registration")],
                            flush: true
                        )
                        return
                    }
                    logTextFocusEvent(
                        phase: "did_end_ignored_stale_registration",
                        textView: textView,
                        flush: true
                    )
                    return
                }
                if keyboardNavigationController.shouldSuppressRefocusAfterExplicitHide(
                    for: keyboardNavigationSegmentID
                ) {
                    cancelPendingFocusRetry()
                    parent.isFocused = false
                    logTextFocusEvent(
                        phase: "suppressed_recent_touch_refocus_for_explicit_hide",
                        textView: textView,
                        fields: ["request_stage": .string("did_end")],
                        flush: true
                    )
                    return
                }
            } else {
                shouldIgnoreFocusLossDuringAcquisition = false
            }

            if shouldIgnoreFocusLossDuringAcquisition {
                logTextFocusEvent(
                    phase: "did_end_ignored_acquisition",
                    textView: textView,
                    flush: true
                )
                return
            }
            parent.isFocused = false
            logTextFocusEvent(
                phase: "did_end_committed_blur",
                textView: textView,
                flush: true
            )
        }

        func textViewDidChange(_ textView: UITextView) {
            SubtitleTextCompositionState.update(
                segmentID: parent.keyboardNavigationSegmentID,
                isComposing: textView.markedTextRange != nil
            )
            let clamped = SubtitleMultilineTextPolicy.clampedToMaxLines(textView.text)
            if clamped != textView.text {
                let oldSelection = textView.selectedRange
                textView.text = clamped
                textView.selectedRange = NSRange(
                    location: min(oldSelection.location, (clamped as NSString).length),
                    length: 0
                )
            }
            parent.text = clamped
            parent.onTextChanged(clamped)
            textView.setNeedsDisplay()
            if let segmentID = parent.keyboardNavigationSegmentID {
                parent.keyboardNavigationController.synchronizeTextState(
                    segmentID: segmentID,
                    text: clamped,
                    selectedRange: textView.selectedRange
                )
            }
            logTextFocusEvent(
                phase: "text_changed",
                textView: textView,
                flush: ProcessInfo.processInfo.environment["TAPTION_XCUI_TOUCH_KEYBOARD_PROOF"] == "1"
            )
        }

        func textViewDidChangeSelection(_ textView: UITextView) {
            // UIKit can report a programmatic selection while a passive copy
            // receives mirrored text. Only the real responder publishes edits.
            guard textView.isFirstResponder,
                  let segmentID = parent.keyboardNavigationSegmentID else { return }
            let priorState = parent.keyboardNavigationController.synchronizedTextState
            SubtitleTextCompositionState.update(
                segmentID: segmentID,
                isComposing: textView.markedTextRange != nil
            )
            parent.keyboardNavigationController.synchronizeTextState(
                segmentID: segmentID,
                text: textView.text ?? "",
                selectedRange: textView.selectedRange
            )
            if priorState != parent.keyboardNavigationController.synchronizedTextState {
                logTextFocusEvent(phase: "selection_published", textView: textView)
            }
        }

        func textViewShouldBeginEditing(_ textView: UITextView) -> Bool {
            let _ = logKeyboardLifecycleFunction()
            guard let subtitleTextView = textView as? SubtitleMultilineUITextView else {
                return false
            }
            guard claimFocusOwnership(for: subtitleTextView) else {
                logTextFocusEvent(
                    phase: "should_begin_rejected_competing_surface",
                    textView: subtitleTextView,
                    fields: [
                        "text_input_surface": .string(
                            parent.textInputSurface.rawValue
                        )
                    ],
                    flush: true
                )
                return false
            }
            let decision = focusAdmissionDecision(for: subtitleTextView)
            let acceptsImmediately = decision == .acceptExistingFocus
            let requestsEditorModeEntry = decision == .requestEditorModeEntry
            let hasPendingExplicitKeyboardHide =
                decision == .rejectExplicitKeyboardHide
            logTextFocusEvent(
                phase: "should_begin_editing",
                textView: subtitleTextView,
                fields: [
                    "accepts_immediately": .bool(acceptsImmediately),
                    "will_request_editor_mode_entry": .bool(requestsEditorModeEntry),
                    "allows_focus_acquisition": .bool(parent.allowsFocusAcquisition),
                    "has_pending_explicit_keyboard_hide": .bool(hasPendingExplicitKeyboardHide),
                    "focus_admission_decision": .string(decision.rawValue)
                ],
                flush: true
            )
            switch decision {
            case .acceptExistingFocus:
                repairParentFocusFromLiveResponderIfNeeded(
                    subtitleTextView,
                    decision: decision,
                    requestStage: "should_begin_editing"
                )
                return true
            case .requestEditorModeEntry:
                parent.onFocusRequested?()
            case .rejectDisallowedAcquisition, .rejectExplicitKeyboardHide:
                parent.isFocused = false
            }
            return false
        }

        /// Puts "Emphasize" first in a selection's edit menu; nil keeps the
        /// system menu as it is.
        func textView(
            _ textView: UITextView,
            editMenuForTextIn range: NSRange,
            suggestedActions: [UIMenuElement]
        ) -> UIMenu? {
            guard let menu = parent.emphasisMenu?.menu(for: range, in: textView.text ?? "") else { return nil }
            return UIMenu(children: [menu] + suggestedActions)
        }

        func textView(
            _ textView: UITextView,
            shouldChangeTextIn range: NSRange,
            replacementText replacement: String
        ) -> Bool {
            guard !parent.isInputLocked else {
                logTextFocusEvent(
                    phase: "replacement_rejected",
                    textView: textView,
                    fields: ["outcome": .string("input_locked")]
                )
                return false
            }
            logTextFocusEvent(
                phase: "replacement_requested",
                textView: textView,
                fields: [
                    "replacement_location": .int(range.location == NSNotFound ? -1 : range.location),
                    "replacement_length": .int(range.length),
                    "inserted_utf16_length": .int((replacement as NSString).length)
                ]
            )
            if let subtitleTextView = textView as? SubtitleMultilineUITextView,
               subtitleTextView.consumeTextSystemShiftReturn(replacing: range, with: replacement) {
                return false
            }
            if textView.text == AppUIStrings.newSubtitleText {
                textView.text = replacement
                textView.selectedRange = NSRange(location: (replacement as NSString).length, length: 0)
                textViewDidChange(textView)
                return false
            }
            guard replacement.contains("\n") || replacement.contains("\r") || replacement.contains("\u{2028}") else {
                return true
            }
            // Owner 2026-07-29 (edit-mode overlay): the on-screen Return arrives
            // here, so the caret-split contract has to be consulted on this
            // route too — otherwise Enter would insert a soft break on the very
            // surface (software keyboard) the overlay lives on.
            if replacement != "\u{2028}",
               SubtitleMultilineTextPolicy.normalizedLineBreaks(replacement) == "\n",
               parent.onReturnAtSelection?(range) == true {
                return false
            }
            // The on-screen Return key arrives here as a plain newline.
            // A text-system Shift+Return was consumed above. U+2028 is an
            // explicit soft break, including pasted desktop text. Keep software-keyboard
            // editing on the current subtitle and apply the same bounded
            // multiline policy as pasted line breaks.
            let existing = textView.text ?? ""
            if SubtitleMultilineTextPolicy.canReplace(range: range, in: existing, with: replacement) {
                return true
            }
            if let candidate = SubtitleMultilineTextPolicy.candidateText(
                replacing: range,
                in: existing,
                with: replacement
            ) {
                textView.text = SubtitleMultilineTextPolicy.clampedToMaxLines(candidate)
                textViewDidChange(textView)
            }
            return false
        }

    }
}
