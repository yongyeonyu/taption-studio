import Combine
import Foundation

nonisolated public enum EditorEditingSurface: Equatable {
    case timeline
    case subtitleEditor
}

nonisolated public enum EditorEditingFocusState: Equatable {
    case pendingAcquisition
    case focused
    case transferring
    case keyboardRetained
}

/// The only user intents that may create a subtitle-editing session from
/// normal mode. Row and subtitle-text taps are retarget-only once a session
/// exists; F2 remains entry-only and the pencil uses its terminal exit path
/// while editing.
nonisolated enum SubtitleEditingEntryTrigger: Equatable, Sendable {
    case pencil
    case f2
}

/// Retarget causes are non-terminal and require an existing editing session.
/// A row or subtitle-text tap moves the caret through this path only while an
/// editing session already exists.
nonisolated enum SubtitleEditingRetargetTrigger: Equatable, Sendable {
    case sessionContinuation
}

nonisolated enum SubtitleEditingAdmission: Equatable, Sendable {
    case entry(SubtitleEditingEntryTrigger)
    case retarget(SubtitleEditingRetargetTrigger)
}

/// The complete set of user intents allowed to end subtitle edit mode.
/// Focus, drag, pinch, software Return, Escape, popup, lifecycle, playback and
/// keyboard notifications cannot express a terminal intent.
nonisolated enum SubtitleEditingTerminalExitTrigger: String, Equatable, Sendable {
    case pencilToggle = "pencil_toggle"
    case softwareKeyboardHide = "software_keyboard_hide"
    case hardwareReturn = "hardware_return"
}

nonisolated public struct EditorEditingSession: Equatable {
    // Keep the edit-session truth in one value so focus transfer and keyboard
    // retention do not drift into separate booleans again.
    public let selectedSegmentID: UUID
    public let targetSegmentID: UUID
    public let surface: EditorEditingSurface
    public let focusState: EditorEditingFocusState
    public let isKeyboardNavigationActive: Bool

    public init(
        selectedSegmentID: UUID,
        targetSegmentID: UUID,
        surface: EditorEditingSurface,
        focusState: EditorEditingFocusState,
        isKeyboardNavigationActive: Bool = false
    ) {
        self.selectedSegmentID = selectedSegmentID
        self.targetSegmentID = targetSegmentID
        self.surface = surface
        self.focusState = focusState
        self.isKeyboardNavigationActive = isKeyboardNavigationActive
    }

    public func updatingSelectedSegmentID(_ selectedSegmentID: UUID) -> Self {
        Self(
            selectedSegmentID: selectedSegmentID,
            targetSegmentID: targetSegmentID,
            surface: surface,
            focusState: focusState,
            isKeyboardNavigationActive: isKeyboardNavigationActive
        )
    }

    public func updatingTargetSegmentID(_ targetSegmentID: UUID) -> Self {
        Self(
            selectedSegmentID: selectedSegmentID,
            targetSegmentID: targetSegmentID,
            surface: surface,
            focusState: focusState,
            isKeyboardNavigationActive: isKeyboardNavigationActive
        )
    }

    public func updatingFocusState(_ focusState: EditorEditingFocusState) -> Self {
        Self(
            selectedSegmentID: selectedSegmentID,
            targetSegmentID: targetSegmentID,
            surface: surface,
            focusState: focusState,
            isKeyboardNavigationActive: isKeyboardNavigationActive
        )
    }

    public func updatingKeyboardNavigation(active: Bool) -> Self {
        Self(
            selectedSegmentID: selectedSegmentID,
            targetSegmentID: targetSegmentID,
            surface: surface,
            focusState: focusState,
            isKeyboardNavigationActive: active
        )
    }
}

nonisolated public enum EditorMode: Equatable {
    case normal(selectedID: UUID?)
    case editing(EditorEditingSession)

    public static func editingTimeline(
        segmentID: UUID,
        selectedID: UUID? = nil,
        focusState: EditorEditingFocusState = .pendingAcquisition,
        isKeyboardNavigationActive: Bool = false
    ) -> Self {
        .editing(
            EditorEditingSession(
                selectedSegmentID: selectedID ?? segmentID,
                targetSegmentID: segmentID,
                surface: .timeline,
                focusState: focusState,
                isKeyboardNavigationActive: isKeyboardNavigationActive
            )
        )
    }

    public static func editingSubtitleEditor(
        segmentID: UUID,
        selectedID: UUID? = nil,
        focusState: EditorEditingFocusState = .pendingAcquisition,
        isKeyboardNavigationActive: Bool = false
    ) -> Self {
        .editing(
            EditorEditingSession(
                selectedSegmentID: selectedID ?? segmentID,
                targetSegmentID: segmentID,
                surface: .subtitleEditor,
                focusState: focusState,
                isKeyboardNavigationActive: isKeyboardNavigationActive
            )
        )
    }

    public var isEditing: Bool {
        switch self {
        case .normal:
            return false
        case .editing:
            return true
        }
    }

    public var selectedSubtitleID: UUID? {
        switch self {
        case .normal(let id):
            return id
        case .editing(let session):
            return session.selectedSegmentID
        }
    }

    public var editingSubtitleEditorID: UUID? {
        guard case .editing(let session) = self,
              session.surface == .subtitleEditor else {
            return nil
        }
        return session.targetSegmentID
    }

    public var editingTimelineSubtitleID: UUID? {
        if case .editing(let session) = self,
           session.surface == .timeline {
            return session.targetSegmentID
        }
        return nil
    }

    public var isSubtitleEditorTextFocused: Bool {
        guard case .editing(let session) = self,
              session.surface == .subtitleEditor else {
            return false
        }
        return session.focusState == .focused
    }

    public var isTimelineSubtitleTextFocused: Bool {
        if case .editing(let session) = self,
           session.surface == .timeline {
            return session.focusState == .focused
        }
        return false
    }

    public var activeEditingSession: EditorEditingSession? {
        guard case .editing(let session) = self else {
            return nil
        }
        return session
    }

    public func updatingSelectedSubtitleID(_ selectedSubtitleID: UUID?) -> Self {
        guard let selectedSubtitleID else {
            return self
        }
        switch self {
        case .normal:
            return .normal(selectedID: selectedSubtitleID)
        case .editing(let session):
            return .editing(session.updatingSelectedSegmentID(selectedSubtitleID))
        }
    }

    public func updatingEditingTarget(
        _ segmentID: UUID,
        focusState: EditorEditingFocusState? = nil
    ) -> Self {
        guard case .editing(let session) = self else {
            return self
        }
        let updatedSession = session
            .updatingTargetSegmentID(segmentID)
            .updatingSelectedSegmentID(segmentID)
        if let focusState {
            return .editing(updatedSession.updatingFocusState(focusState))
        }
        return .editing(updatedSession)
    }

    public func updatingFocusState(_ focusState: EditorEditingFocusState) -> Self {
        guard case .editing(let session) = self else {
            return self
        }
        return .editing(session.updatingFocusState(focusState))
    }

    public func updatingKeyboardNavigation(active: Bool) -> Self {
        guard case .editing(let session) = self else {
            return self
        }
        return .editing(session.updatingKeyboardNavigation(active: active))
    }

    public func updatingPlaybackVisualSelection(
        _ selectedSubtitleID: UUID,
        isKeyboardNavigationActive: Bool
    ) -> Self {
        guard case .editing(let session) = self else {
            return self
        }
        return .editing(
            session
                .updatingSelectedSegmentID(selectedSubtitleID)
                .updatingFocusState(.keyboardRetained)
                .updatingKeyboardNavigation(active: isKeyboardNavigationActive)
        )
    }
}

extension EditorMode {
    var keyboardShortcutDiagnosticsDescription: String {
        switch self {
        case .normal:
            return "normal"
        case .editing(let session):
            let surface: String
            switch session.surface {
            case .timeline:
                surface = "editing_timeline"
            case .subtitleEditor:
                surface = "editing_subtitle_editor"
            }
            return [
                surface,
                "focus=\(session.focusState)",
                "keyboard_navigation=\(session.isKeyboardNavigationActive ? 1 : 0)"
            ].joined(separator: "|")
        }
    }
}

/// Main-actor single writer for the editor's normal/editing boundary.
///
/// Views may derive presentation from `mode`, but every mutation is admitted
/// here. Entry, retarget, within-session updates, normal selection updates and
/// the two terminal exits are intentionally distinct so stale responder state
/// cannot cross the mode boundary.
@MainActor
final class EditorModeTransitionStore: ObservableObject {
    @Published private(set) var mode: EditorMode
    /// Monotonic identity for actual normal/editing boundary crossings.
    /// Geometry and retained-host diagnostics read this after `mode` publishes
    /// so every row from one handoff can be joined without relying on time.
    private(set) var transitionGeneration: UInt64 = 0
    private var mutationSequence: UInt64 = 0

    init(initialMode: EditorMode = .normal(selectedID: nil)) {
        mode = initialMode
    }

    func canAdmitEditing(_ admission: SubtitleEditingAdmission) -> Bool {
        switch admission {
        case .entry:
            return !mode.isEditing
        case .retarget:
            return mode.isEditing
        }
    }

    @discardableResult
    func admitEditing(
        _ requestedMode: EditorMode,
        admission: SubtitleEditingAdmission
    ) -> Bool {
        switch admission {
        case .entry(let trigger):
            return enterEditing(requestedMode, trigger: trigger)
        case .retarget(let trigger):
            return retargetEditing(requestedMode, trigger: trigger)
        }
    }

    @discardableResult
    func enterEditing(
        _ requestedMode: EditorMode,
        trigger: SubtitleEditingEntryTrigger
    ) -> Bool {
        guard requestedMode.activeEditingSession != nil else {
            recordMutation(
                operation: "enter_editing",
                trigger: Self.diagnosticValue(trigger),
                requestedMode: requestedMode,
                status: "rejected",
                rejectionReason: "requested_mode_is_not_editing"
            )
            return false
        }
        if mode.isEditing {
            recordMutation(
                operation: "enter_editing",
                trigger: Self.diagnosticValue(trigger),
                requestedMode: requestedMode,
                status: "rejected",
                rejectionReason: "already_editing"
            )
            return false
        }
        publish(
            requestedMode,
            operation: "enter_editing",
            trigger: Self.diagnosticValue(trigger)
        )
        return true
    }

    @discardableResult
    func retargetEditing(
        _ requestedMode: EditorMode,
        trigger: SubtitleEditingRetargetTrigger
    ) -> Bool {
        guard mode.activeEditingSession != nil,
              requestedMode.activeEditingSession != nil else {
            recordMutation(
                operation: "retarget_editing",
                trigger: Self.diagnosticValue(trigger),
                requestedMode: requestedMode,
                status: "rejected",
                rejectionReason: "missing_editing_session"
            )
            return false
        }
        publish(
            requestedMode,
            operation: "retarget_editing",
            trigger: Self.diagnosticValue(trigger)
        )
        return true
    }

    /// Applies focus, selection and keyboard-navigation changes without
    /// allowing either direction of the normal/editing boundary to be crossed.
    @discardableResult
    func updateEditingSession(_ requestedMode: EditorMode) -> Bool {
        guard mode.activeEditingSession != nil,
              requestedMode.activeEditingSession != nil else {
            recordMutation(
                operation: "update_editing_session",
                trigger: "session_state",
                requestedMode: requestedMode,
                status: "rejected",
                rejectionReason: "boundary_crossing_not_allowed"
            )
            return false
        }
        publish(
            requestedMode,
            operation: "update_editing_session",
            trigger: "session_state"
        )
        return true
    }

    @discardableResult
    func updateNormalSelection(_ selectedID: UUID?) -> Bool {
        let requestedMode = EditorMode.normal(selectedID: selectedID)
        guard !mode.isEditing else {
            recordMutation(
                operation: "update_normal_selection",
                trigger: "selection",
                requestedMode: requestedMode,
                status: "rejected",
                rejectionReason: "editing_boundary_owned_by_terminal_exit"
            )
            return false
        }
        publish(
            requestedMode,
            operation: "update_normal_selection",
            trigger: "selection"
        )
        return true
    }

    @discardableResult
    func exitEditing(
        reason: SubtitleEditingTerminalExitTrigger,
        selectedID: UUID?
    ) -> Bool {
        let requestedMode = EditorMode.normal(selectedID: selectedID)
        guard mode.activeEditingSession != nil else {
            recordMutation(
                operation: "exit_editing",
                trigger: reason.rawValue,
                requestedMode: requestedMode,
                status: "rejected",
                rejectionReason: "not_editing"
            )
            return false
        }
        publish(
            requestedMode,
            operation: "exit_editing",
            trigger: reason.rawValue
        )
        return true
    }

    private func publish(
        _ newMode: EditorMode,
        operation: String,
        trigger: String
    ) {
        guard mode != newMode else {
            recordMutation(
                operation: operation,
                trigger: trigger,
                requestedMode: newMode,
                status: "no_change",
                rejectionReason: "equal_mode"
            )
            return
        }
        let previousMode = mode
        if previousMode.isEditing != newMode.isEditing {
            transitionGeneration &+= 1
            // Single writer for the shared `ui_surface_visibility_check` epoch:
            // every core surface re-answers "did I actually show" exactly once
            // per real normal↔editing crossing, before `mode` publishes.
            UISurfaceVisibilityCheckLedger.shared.beginModeTransition()
        }
        mode = newMode
        recordMutation(
            operation: operation,
            trigger: trigger,
            previousMode: previousMode,
            requestedMode: newMode,
            status: "published",
            rejectionReason: ""
        )
    }

    private func recordMutation(
        operation: String,
        trigger: String,
        previousMode: EditorMode? = nil,
        requestedMode: EditorMode,
        status: String,
        rejectionReason: String
    ) {
        mutationSequence &+= 1
        let previousMode = previousMode ?? mode
        let previousSession = previousMode.activeEditingSession
        let requestedSession = requestedMode.activeEditingSession
        AutomationLogger.shared.log(
            "subtitle_mode_transition_store",
            fields: [
                "transition_generation": .string(
                    String(transitionGeneration)
                ),
                "mutation_sequence": .string(String(mutationSequence)),
                "operation": .string(operation),
                "trigger": .string(trigger),
                "previous_mode": .string(Self.diagnosticMode(previousMode)),
                "requested_mode": .string(Self.diagnosticMode(requestedMode)),
                "crosses_mode_boundary": .bool(
                    previousMode.isEditing != requestedMode.isEditing
                ),
                "previous_selected_segment_id": .string(
                    previousMode.selectedSubtitleID?.uuidString ?? ""
                ),
                "requested_selected_segment_id": .string(
                    requestedMode.selectedSubtitleID?.uuidString ?? ""
                ),
                "previous_target_segment_id": .string(
                    previousSession?.targetSegmentID.uuidString ?? ""
                ),
                "requested_target_segment_id": .string(
                    requestedSession?.targetSegmentID.uuidString ?? ""
                ),
                "previous_surface": .string(
                    Self.diagnosticSurface(previousSession?.surface)
                ),
                "requested_surface": .string(
                    Self.diagnosticSurface(requestedSession?.surface)
                ),
                "previous_focus": .string(
                    Self.diagnosticFocus(previousSession?.focusState)
                ),
                "requested_focus": .string(
                    Self.diagnosticFocus(requestedSession?.focusState)
                ),
                "previous_keyboard_navigation": .bool(
                    previousSession?.isKeyboardNavigationActive == true
                ),
                "requested_keyboard_navigation": .bool(
                    requestedSession?.isKeyboardNavigationActive == true
                ),
                "rejection_reason": .string(rejectionReason),
                "status": .string(status)
            ]
        )
    }

    private static func diagnosticMode(_ mode: EditorMode) -> String {
        mode.isEditing ? "editing" : "normal"
    }

    private static func diagnosticValue(
        _ trigger: SubtitleEditingEntryTrigger
    ) -> String {
        switch trigger {
        case .pencil: return "pencil"
        case .f2: return "f2"
        }
    }

    private static func diagnosticValue(
        _ trigger: SubtitleEditingRetargetTrigger
    ) -> String {
        switch trigger {
        case .sessionContinuation: return "session_continuation"
        }
    }

    private static func diagnosticSurface(
        _ surface: EditorEditingSurface?
    ) -> String {
        switch surface {
        case .some(.timeline): return "timeline"
        case .some(.subtitleEditor): return "subtitle_editor"
        case .none: return "none"
        }
    }

    private static func diagnosticFocus(
        _ focus: EditorEditingFocusState?
    ) -> String {
        switch focus {
        case .some(.pendingAcquisition): return "pending_acquisition"
        case .some(.focused): return "focused"
        case .some(.transferring): return "transferring"
        case .some(.keyboardRetained): return "keyboard_retained"
        case .none: return "none"
        }
    }
}

extension EditorModeTransitionStore {
    /// Key paths of every `@Published` property, built at launch by
    /// `PublishedKeyPathPrewarm` (generated, REL1116ALL).
    static func publishedKeyPathsForPrewarm() -> [AnyKeyPath] {
        [
            \EditorModeTransitionStore.mode,
            \EditorModeTransitionStore._mode
        ]
    }
}
