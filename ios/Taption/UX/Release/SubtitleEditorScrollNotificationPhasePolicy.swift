import Foundation

/// Who produced a subtitle-editor scroll-offset notification.
///
/// The distinction is a SwiftUI phase contract, not bookkeeping. A *live*
/// notification reports a scroll position that just moved on screen and must
/// reach every mirrored surface inside the same main-loop turn (owner contract:
/// the promoted retained transcript may never present a different offset than
/// the shipping list underneath it). A *seed* only restates the offset the
/// scroll view already has, and every seed call site runs inside SwiftUI's view
/// update phase (`UIViewRepresentable.updateUIView`, `UIView.layoutSubviews`,
/// KVO `.initial` installed from those), where writing `@State` is undefined
/// behavior ("Modifying state during view update").
nonisolated enum SubtitleEditorScrollNotificationSource: String, Sendable {
    case liveScroll = "kvo_live"
    case attachSeed = "attach_seed"
    case attachReentrySeed = "attach_reentry_seed"
    case handlerRegistrationSeed = "handler_registration_seed"
}

/// The SwiftUI/UIKit phase a notification is delivered in. Only phases that are
/// provably inside a view update are named; `none` means ordinary event or
/// run-loop delivery, where state writes are legal.
nonisolated enum SubtitleEditorScrollNotificationPhase: String, Sendable {
    case none
    case scrollResolverUpdateUIView = "scroll_resolver_update_ui_view"
    case scrollResolverLayoutSubviews = "scroll_resolver_layout_subviews"
    case scrubTranscriptUpdateUIView = "scrub_transcript_update_ui_view"
}

nonisolated enum SubtitleEditorScrollNotificationPhasePolicy {
    /// Live scroll movement is the only notification allowed to run
    /// synchronously. Seeds are deferred to the next main-loop turn so they can
    /// never land inside a view update.
    static func deliversSynchronously(
        source: SubtitleEditorScrollNotificationSource
    ) -> Bool {
        source == .liveScroll
    }

    static func isViewUpdatePhase(
        _ phase: SubtitleEditorScrollNotificationPhase
    ) -> Bool {
        phase != .none
    }

    /// Hard cap on the diagnostic rows one process may write. The count is
    /// expected to be zero; the cap only guarantees a regression cannot turn
    /// into per-frame logging.
    static let inViewUpdateDiagnosticRowCap = 24

    static func shouldLogInViewUpdateDelivery(
        phase: SubtitleEditorScrollNotificationPhase,
        recordedCount: Int
    ) -> Bool {
        guard isViewUpdatePhase(phase) else { return false }
        return recordedCount < inViewUpdateDiagnosticRowCap
    }
}

/// Names the view-update phase currently on the stack.
///
/// Diagnostic only: nothing in the shipping presentation path reads it. It
/// exists so a physical-device run can attribute a SwiftUI
/// "Modifying state during view update" / "Publishing changes from within view
/// updates" warning to a concrete owner instead of a bisect guess. If the
/// warning survives with zero `subtitle_editor_scroll_state_write_in_view_update`
/// rows, the writer is NOT the subtitle-editor scroll bridge.
@MainActor
enum SubtitleEditorScrollNotificationPhaseProbe {
    private static var phaseStack: [SubtitleEditorScrollNotificationPhase] = []
    private(set) static var inViewUpdateDeliveryCount = 0
    private(set) static var lastInViewUpdatePhase: SubtitleEditorScrollNotificationPhase = .none
    private(set) static var lastInViewUpdateSource: SubtitleEditorScrollNotificationSource?

    static var currentPhase: SubtitleEditorScrollNotificationPhase {
        phaseStack.last ?? .none
    }

    static func withPhase<T>(
        _ phase: SubtitleEditorScrollNotificationPhase,
        _ body: () -> T
    ) -> T {
        phaseStack.append(phase)
        defer { phaseStack.removeLast() }
        return body()
    }

    /// Records a delivery. Returns `true` when it happened inside a view update.
    @discardableResult
    static func noteDelivery(
        source: SubtitleEditorScrollNotificationSource,
        offsetY: CGFloat
    ) -> Bool {
        let phase = currentPhase
        guard SubtitleEditorScrollNotificationPhasePolicy.isViewUpdatePhase(phase) else {
            return false
        }
        let shouldLog = SubtitleEditorScrollNotificationPhasePolicy
            .shouldLogInViewUpdateDelivery(
                phase: phase,
                recordedCount: inViewUpdateDeliveryCount
            )
        inViewUpdateDeliveryCount += 1
        lastInViewUpdatePhase = phase
        lastInViewUpdateSource = source
        if shouldLog {
            AutomationLogger.shared.log(
                "subtitle_editor_scroll_state_write_in_view_update",
                fields: [
                    "notification_source": .string(source.rawValue),
                    "view_update_phase": .string(phase.rawValue),
                    "offset_y": .double(Double(offsetY)),
                    "occurrence_index": .int(inViewUpdateDeliveryCount),
                    "status": .string("violation")
                ]
            )
        }
        return true
    }

    // MARK: - Scrub center-handoff attribution window

    /// Seconds the handoff window stays open. One SwiftUI update plus its
    /// layout pass lands well inside it; the device evidence placed the warning
    /// ~80 ms after the handoff row.
    static let handoffWindowDuration: TimeInterval = 0.5
    private static var handoffWindowExpiry: TimeInterval = 0
    private static var handoffWindowLoggedWriters: Set<String> = []

    /// Armed by the subtitle editor's scrub center handoff. While it is open,
    /// the FIRST state write of each named writer emits one row, so a device
    /// run can name which writer moved SwiftUI state in the window the warning
    /// appears in. Bounded by construction: one row per writer per handoff.
    static func armHandoffAttributionWindow(
        targetSubtitleID: UUID,
        projectFrame: Int
    ) {
        handoffWindowExpiry = ProcessInfo.processInfo.systemUptime
            + handoffWindowDuration
        handoffWindowLoggedWriters.removeAll()
        _ = targetSubtitleID
        _ = projectFrame
    }

    static var isHandoffAttributionWindowOpen: Bool {
        ProcessInfo.processInfo.systemUptime < handoffWindowExpiry
    }

    /// Called immediately after a subtitle-editor scroll `@State` write.
    @discardableResult
    static func noteEditorStateWrite(
        writer: String,
        value: Double
    ) -> Bool {
        guard isHandoffAttributionWindowOpen,
              !handoffWindowLoggedWriters.contains(writer) else {
            return false
        }
        handoffWindowLoggedWriters.insert(writer)
        AutomationLogger.shared.log(
            "subtitle_editor_scroll_state_write_after_handoff",
            fields: [
                "writer": .string(writer),
                "view_update_phase": .string(currentPhase.rawValue),
                "value": .double(value),
                "in_view_update": .bool(
                    SubtitleEditorScrollNotificationPhasePolicy
                        .isViewUpdatePhase(currentPhase)
                ),
                "status": .string("ok")
            ]
        )
        return true
    }

    static func resetForTesting() {
        phaseStack.removeAll()
        inViewUpdateDeliveryCount = 0
        lastInViewUpdatePhase = .none
        lastInViewUpdateSource = nil
        handoffWindowExpiry = 0
        handoffWindowLoggedWriters.removeAll()
    }
}
