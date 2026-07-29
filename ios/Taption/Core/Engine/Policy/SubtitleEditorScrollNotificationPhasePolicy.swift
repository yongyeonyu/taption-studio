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

/// The SwiftUI/UIKit phase a notification is delivered in. `none` means the
/// probe saw an empty phase stack: ordinary event or run-loop delivery, where
/// state writes are legal.
///
/// IMPORTANT!! `none` is only as trustworthy as the probe's coverage. Every
/// named phase must be pushed by an actual `withPhase` wrap at its call site;
/// an unwrapped entry point reports `none` and reads as "clean" while being the
/// most likely violator. That is why the two `ResolverView` hierarchy-install
/// entry points are named here instead of being left implicit: SwiftUI installs
/// a `UIViewRepresentable`'s view from inside its own update/layout pass, so a
/// state write reached from them is a view-update write. They can also fire on
/// teardown (removal from superview/window) outside an update, so a row from
/// those two phases means "hierarchy install/removal callback was on the
/// stack" and still needs the console warning to be called a violation.
nonisolated enum SubtitleEditorScrollNotificationPhase: String, Sendable {
    case none
    case scrollResolverUpdateUIView = "scroll_resolver_update_ui_view"
    case scrollResolverLayoutSubviews = "scroll_resolver_layout_subviews"
    case scrollResolverDidMoveToSuperview = "scroll_resolver_did_move_to_superview"
    case scrollResolverDidMoveToWindow = "scroll_resolver_did_move_to_window"
    case scrubTranscriptUpdateUIView = "scrub_transcript_update_ui_view"
}

extension SubtitleEditorScrollNotificationPhase {
    /// Stable bit in the probe's entered-phase mask. Coverage evidence: a call
    /// site that is not wrapped in `withPhase` never sets its bit, so a test can
    /// prove the wrap exists instead of trusting the comment above it.
    var probeCoverageBit: Int {
        switch self {
        case .none: return 0
        case .scrollResolverUpdateUIView: return 1 << 0
        case .scrollResolverLayoutSubviews: return 1 << 1
        case .scrollResolverDidMoveToSuperview: return 1 << 2
        case .scrollResolverDidMoveToWindow: return 1 << 3
        case .scrubTranscriptUpdateUIView: return 1 << 4
        }
    }
}

/// Whether an attribution row's `in_view_update` verdict is worth anything.
///
/// `ok` means the probe had live phase coverage for that write, so
/// `in_view_update: false` is a measurement. `unproven_no_phase_coverage` means
/// the probe never entered a single named phase in that window, so the verdict
/// is the absence of evidence — never a pass.
nonisolated enum SubtitleEditorScrollWriteAttributionStatus: String, Sendable {
    case ok
    case unprovenNoPhaseCoverage = "unproven_no_phase_coverage"
}

/// Which row of the bounded per-writer attribution pair this is.
nonisolated enum SubtitleEditorScrollWriteRowKind: String, Sendable {
    /// Emitted immediately on a writer's first write in the window, so its
    /// timestamp can be correlated with a console warning.
    case firstWrite = "first_write"
    /// Emitted once when the window closes, carrying the counts that are only
    /// final then: total writes, suppressed writes and whether ANY write (not
    /// just the first) landed inside a view update.
    case windowSummary = "window_summary"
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

    /// Fail-closed verdict for a handoff-window state write.
    ///
    /// A write observed inside a named phase proves itself. A write observed
    /// outside one only means something if the probe was actually watching:
    /// with zero `withPhase` entries in the window, `in_view_update: false` is
    /// unfalsifiable and must not be reported as `ok`. 664/665 read as PASS
    /// exactly because this returned a hardcoded `ok`.
    static func handoffWriteAttributionStatus(
        isInViewUpdate: Bool,
        phaseEntryCountInWindow: Int
    ) -> SubtitleEditorScrollWriteAttributionStatus {
        if isInViewUpdate { return .ok }
        return phaseEntryCountInWindow > 0 ? .ok : .unprovenNoPhaseCoverage
    }

    /// Fail-closed verdict for a writer's whole handoff window.
    ///
    /// The window-final phase-entry count is NOT enough on its own: coverage
    /// that arrived after every write of that writer would silently upgrade the
    /// unproven first-write row to `ok`. A window only counts as measured when
    /// no write of that writer ran while the probe had seen nothing yet.
    static func handoffWindowSummaryStatus(
        anyWriteInViewUpdate: Bool,
        writesWithoutPhaseCoverage: Int,
        phaseEntryCountInWindow: Int
    ) -> SubtitleEditorScrollWriteAttributionStatus {
        if anyWriteInViewUpdate { return .ok }
        guard writesWithoutPhaseCoverage == 0 else {
            return .unprovenNoPhaseCoverage
        }
        return handoffWriteAttributionStatus(
            isInViewUpdate: false,
            phaseEntryCountInWindow: phaseEntryCountInWindow
        )
    }

    /// Hard cap on handoff attribution rows per process. Arming is release-only
    /// (`finalShippingListHandoffTargetID` requires `isFinal`), so the expected
    /// count is a few rows per scrub commit; the cap only guarantees that an
    /// arm-per-input-frame regression cannot turn this into per-frame logging.
    static let handoffAttributionRowCap = 512

    static func shouldLogHandoffAttributionRow(recordedCount: Int) -> Bool {
        recordedCount < handoffAttributionRowCap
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

    /// Total `withPhase` entries this process has made. Coverage evidence: a
    /// zero here means no call site is instrumented at all.
    private(set) static var phaseEntryCount = 0
    /// `withPhase` entries made while the current handoff window was open.
    /// This is what turns `in_view_update: false` from an assumption into a
    /// measurement.
    private(set) static var handoffWindowPhaseEntryCount = 0
    /// Which named phases were ever entered this process (see `probeCoverageBit`).
    private(set) static var enteredPhaseMask = 0

    static func hasEnteredPhase(
        _ phase: SubtitleEditorScrollNotificationPhase
    ) -> Bool {
        let bit = phase.probeCoverageBit
        return bit != 0 && (enteredPhaseMask & bit) != 0
    }

    static var currentPhase: SubtitleEditorScrollNotificationPhase {
        phaseStack.last ?? .none
    }

    static func withPhase<T>(
        _ phase: SubtitleEditorScrollNotificationPhase,
        _ body: () -> T
    ) -> T {
        phaseStack.append(phase)
        phaseEntryCount &+= 1
        enteredPhaseMask |= phase.probeCoverageBit
        // Cheap bool first: the uptime read only happens while a handoff window
        // is armed, never on the ordinary layout path.
        if hasArmedHandoffWindow, isHandoffAttributionWindowOpen {
            handoffWindowPhaseEntryCount &+= 1
        }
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
    /// True between `arm` and the window's close row. Separate from
    /// `isHandoffAttributionWindowOpen` (a clock read) so an expired window can
    /// still be flushed exactly once.
    private static var hasArmedHandoffWindow = false
    private static var handoffWindowGeneration = 0
    private static var handoffWindowTargetSubtitleID: UUID?
    private static var handoffWindowProjectFrame = 0
    private static var handoffWriterStats: [String: HandoffWriterStats] = [:]
    private static var handoffAttributionRowCount = 0

    /// The exact field dictionary of the most recent attribution row. Test seam
    /// so a mutation that hardcodes `status` in the emitted row (the 664
    /// fail-open) is caught, not just a mutation of the policy function.
    private(set) static var lastHandoffAttributionRow: [String: AutomationLogValue]?

    private struct HandoffWriterStats {
        var writeCount = 0
        var inViewUpdateWriteCount = 0
        /// Writes taken outside any named phase while the probe had not yet
        /// entered one in this window — each is an unfalsifiable
        /// `in_view_update: false`.
        var writesWithoutPhaseCoverage = 0
        var firstPhase: SubtitleEditorScrollNotificationPhase = .none
        var lastViewUpdatePhase: SubtitleEditorScrollNotificationPhase = .none
        var lastValue: Double = 0
    }

    private enum HandoffWindowCloseReason: String {
        case expired
        case superseded
        case forced
    }

    /// Armed by the subtitle editor's scrub center handoff. While it is open,
    /// the FIRST state write of each named writer emits one row (timestamp
    /// correlation with the console warning), and every later write of that
    /// writer is counted instead of logged. When the window closes each writer
    /// emits one summary row carrying those counts, so "the first write was
    /// outside the update and the second was inside" can no longer disappear.
    /// Bounded by construction: at most two rows per writer per handoff.
    static func armHandoffAttributionWindow(
        targetSubtitleID: UUID,
        projectFrame: Int
    ) {
        closeHandoffAttributionWindow(reason: .superseded)
        handoffWindowExpiry = ProcessInfo.processInfo.systemUptime
            + handoffWindowDuration
        handoffWriterStats.removeAll(keepingCapacity: true)
        handoffWindowPhaseEntryCount = 0
        handoffWindowTargetSubtitleID = targetSubtitleID
        handoffWindowProjectFrame = projectFrame
        hasArmedHandoffWindow = true
        handoffWindowGeneration &+= 1
        let generation = handoffWindowGeneration
        // Arming is release-only, so this is one deferred flush per scrub
        // commit — never per input frame. It guarantees the last window of a
        // session still reports its counts.
        DispatchQueue.main.asyncAfter(
            deadline: .now() + handoffWindowDuration + 0.05
        ) {
            MainActor.assumeIsolated {
                guard handoffWindowGeneration == generation else { return }
                closeHandoffAttributionWindow(reason: .expired)
            }
        }
    }

    static var isHandoffAttributionWindowOpen: Bool {
        ProcessInfo.processInfo.systemUptime < handoffWindowExpiry
    }

    /// Called immediately after a subtitle-editor scroll `@State` write.
    ///
    /// Returns `true` only for the write that emitted a row (a writer's first
    /// write inside an open window); later writes return `false` and are
    /// counted as suppressed.
    @discardableResult
    static func noteEditorStateWrite(
        writer: String,
        value: Double
    ) -> Bool {
        guard isHandoffAttributionWindowOpen else {
            // A write arriving after expiry flushes the window it missed.
            closeHandoffAttributionWindow(reason: .expired)
            return false
        }
        let phase = currentPhase
        let isInViewUpdate = SubtitleEditorScrollNotificationPhasePolicy
            .isViewUpdatePhase(phase)
        var stats = handoffWriterStats[writer] ?? HandoffWriterStats()
        stats.writeCount += 1
        stats.lastValue = value
        if isInViewUpdate {
            stats.inViewUpdateWriteCount += 1
            stats.lastViewUpdatePhase = phase
        } else if handoffWindowPhaseEntryCount == 0 {
            stats.writesWithoutPhaseCoverage += 1
        }
        if stats.writeCount == 1 {
            stats.firstPhase = phase
        }
        handoffWriterStats[writer] = stats
        guard stats.writeCount == 1 else { return false }
        let status = SubtitleEditorScrollNotificationPhasePolicy
            .handoffWriteAttributionStatus(
                isInViewUpdate: isInViewUpdate,
                phaseEntryCountInWindow: handoffWindowPhaseEntryCount
            )
        emitHandoffAttributionRow([
            "row_kind": .string(
                SubtitleEditorScrollWriteRowKind.firstWrite.rawValue
            ),
            "writer": .string(writer),
            "view_update_phase": .string(phase.rawValue),
            "value": .double(value),
            "in_view_update": .bool(isInViewUpdate),
            "phase_entry_count_in_window": .int(handoffWindowPhaseEntryCount),
            "write_count": .int(1),
            "suppressed_write_count": .int(0),
            "project_frame": .int(handoffWindowProjectFrame),
            "status": .string(status.rawValue)
        ])
        return true
    }

    /// Emits the per-writer summary rows and disarms the window. Idempotent.
    private static func closeHandoffAttributionWindow(
        reason: HandoffWindowCloseReason
    ) {
        guard hasArmedHandoffWindow else { return }
        hasArmedHandoffWindow = false
        handoffWindowExpiry = 0
        let phaseEntries = handoffWindowPhaseEntryCount
        let targetID = handoffWindowTargetSubtitleID?.uuidString ?? ""
        let projectFrame = handoffWindowProjectFrame
        for (writer, stats) in handoffWriterStats.sorted(by: { $0.key < $1.key }) {
            let anyInViewUpdate = stats.inViewUpdateWriteCount > 0
            let status = SubtitleEditorScrollNotificationPhasePolicy
                .handoffWindowSummaryStatus(
                    anyWriteInViewUpdate: anyInViewUpdate,
                    writesWithoutPhaseCoverage: stats.writesWithoutPhaseCoverage,
                    phaseEntryCountInWindow: phaseEntries
                )
            let reportedPhase = anyInViewUpdate
                ? stats.lastViewUpdatePhase
                : stats.firstPhase
            emitHandoffAttributionRow([
                "row_kind": .string(
                    SubtitleEditorScrollWriteRowKind.windowSummary.rawValue
                ),
                "writer": .string(writer),
                "view_update_phase": .string(reportedPhase.rawValue),
                "value": .double(stats.lastValue),
                "in_view_update": .bool(anyInViewUpdate),
                "in_view_update_write_count": .int(stats.inViewUpdateWriteCount),
                "writes_without_phase_coverage": .int(
                    stats.writesWithoutPhaseCoverage
                ),
                "phase_entry_count_in_window": .int(phaseEntries),
                "phase_entry_count_total": .int(phaseEntryCount),
                "write_count": .int(stats.writeCount),
                "suppressed_write_count": .int(max(0, stats.writeCount - 1)),
                "project_frame": .int(projectFrame),
                "target_subtitle_id": .string(targetID),
                "close_reason": .string(reason.rawValue),
                "status": .string(status.rawValue)
            ])
        }
        handoffWriterStats.removeAll(keepingCapacity: true)
    }

    private static func emitHandoffAttributionRow(
        _ fields: [String: AutomationLogValue]
    ) {
        lastHandoffAttributionRow = fields
        guard SubtitleEditorScrollNotificationPhasePolicy
            .shouldLogHandoffAttributionRow(
                recordedCount: handoffAttributionRowCount
            ) else {
            return
        }
        handoffAttributionRowCount += 1
        AutomationLogger.shared.log(
            "subtitle_editor_scroll_state_write_after_handoff",
            fields: fields
        )
    }

    /// Closes the current window now instead of waiting for its deferred flush.
    static func closeHandoffAttributionWindowForTesting() {
        closeHandoffAttributionWindow(reason: .forced)
    }

    static func resetForTesting() {
        phaseStack.removeAll()
        inViewUpdateDeliveryCount = 0
        lastInViewUpdatePhase = .none
        lastInViewUpdateSource = nil
        phaseEntryCount = 0
        handoffWindowPhaseEntryCount = 0
        enteredPhaseMask = 0
        handoffWindowExpiry = 0
        hasArmedHandoffWindow = false
        handoffWindowGeneration &+= 1
        handoffWindowTargetSubtitleID = nil
        handoffWindowProjectFrame = 0
        handoffWriterStats.removeAll()
        handoffAttributionRowCount = 0
        lastHandoffAttributionRow = nil
    }
}
