import CoreGraphics
import Foundation

/// Owner 10-step items 7+8 ("UI관련/UX관련 디버깅이 가능하게 로그 추가"): one shared,
/// bounded event that answers "which popup was up, when did it open, when did it
/// close" for every touch-widget popup, without a screen recording.
///
/// ## Field contract (`ui_popup_lifecycle`)
///
/// | field | meaning |
/// |---|---|
/// | `popup_kind` | stable popup name, e.g. `split`, `merge`, `marker_memo` |
/// | `phase` | `presented` or `dismissed` |
/// | `presentation_token` | UUID of THIS presentation; the two rows of one open/close pair share it |
/// | `presentation_sequence` | monotonic per-process counter, so pairs stay orderable |
/// | `keyboard_height` | measured software-keyboard height at the moment of the row |
/// | `active_popup_count` | how many popups the ledger considers open after this row |
///
/// A `presented` row with no matching `dismissed` row is the machine-readable
/// form of "the popup never went away"; a `dismissed` row whose
/// `keyboard_height` is large is the marker-popup class of bug
/// (`keyboard_visibility_changed` carries the same `active_popup_kind`, so one
/// `rg` correlates the two).
///
/// ## Boundedness
///
/// Exactly one row per real present and one per real dismiss: a repeat
/// `presented` for a token already open, and a `dismissed` for a token that is
/// not open, are both dropped, so a SwiftUI body may call these on every
/// evaluation. A hard per-process cap backs that up.
nonisolated enum UIPopupLifecyclePolicy {
    static let eventName = "ui_popup_lifecycle"
    /// Fail-safe cap: even if the dedupe regressed, an input stream could not
    /// turn this into per-frame logging.
    static let sessionRecordCap = 4_000

    enum Phase: String, Sendable {
        case presented
        case dismissed
    }

    static func fields(
        popupKind: String,
        phase: Phase,
        presentationToken: String,
        presentationSequence: Int,
        keyboardHeight: CGFloat,
        activePopupCount: Int
    ) -> [String: AutomationLogValue] {
        [
            "popup_kind": .string(popupKind),
            "phase": .string(phase.rawValue),
            "presentation_token": .string(presentationToken),
            "presentation_sequence": .int(presentationSequence),
            "keyboard_height": .double(
                keyboardHeight.isFinite ? Double(keyboardHeight) : Double.nan
            ),
            "active_popup_count": .int(activePopupCount)
        ]
    }
}

/// Process-wide writer for `ui_popup_lifecycle`, and the single source of truth
/// for "which popup is open right now".
///
/// `nonisolated` with one uncontended lock, exactly like
/// `UISurfaceVisibilityCheckLedger`: popups report from SwiftUI bodies while the
/// keyboard reporter reads the active kind from a main-actor notification
/// callback, i.e. from more than one isolation.
nonisolated final class UIPopupLifecycleLedger: @unchecked Sendable {
    static let shared = UIPopupLifecycleLedger()

    private let lock = NSLock()
    private var openTokensByKind: [String: String] = [:]
    private var openKindOrder: [String] = []
    private var nextSequence = 0
    private var emittedCount = 0

    init() {}

    /// Most recently presented popup that has not been dismissed, or `""`.
    /// Read by the keyboard reporter so a show/hide row names the popup that was
    /// on screen when it happened.
    var activePopupKind: String {
        lock.lock()
        defer { lock.unlock() }
        return openKindOrder.last ?? ""
    }

    var activePopupToken: String {
        lock.lock()
        defer { lock.unlock() }
        guard let kind = openKindOrder.last else { return "" }
        return openTokensByKind[kind] ?? ""
    }

    var activePopupCount: Int {
        lock.lock()
        defer { lock.unlock() }
        return openKindOrder.count
    }

    var loggedRecordCount: Int {
        lock.lock()
        defer { lock.unlock() }
        return min(emittedCount, UIPopupLifecyclePolicy.sessionRecordCap)
    }

    /// Records that `popupKind` came on screen under `presentationToken`.
    /// A second call with the same still-open token is dropped.
    func recordPresented(
        popupKind: String,
        presentationToken: String,
        keyboardHeight: CGFloat
    ) {
        emit(
            popupKind: popupKind,
            presentationToken: presentationToken,
            keyboardHeight: keyboardHeight,
            phase: .presented
        )
    }

    /// Records that `popupKind` left the screen. A dismiss for a token that is
    /// not open (a duplicate `onDisappear`, or a teardown after the ledger was
    /// already closed out) is dropped.
    func recordDismissed(
        popupKind: String,
        presentationToken: String,
        keyboardHeight: CGFloat
    ) {
        emit(
            popupKind: popupKind,
            presentationToken: presentationToken,
            keyboardHeight: keyboardHeight,
            phase: .dismissed
        )
    }

    private func emit(
        popupKind: String,
        presentationToken: String,
        keyboardHeight: CGFloat,
        phase: UIPopupLifecyclePolicy.Phase
    ) {
        lock.lock()
        switch phase {
        case .presented:
            if openTokensByKind[popupKind] == presentationToken {
                lock.unlock()
                return
            }
            openTokensByKind[popupKind] = presentationToken
            openKindOrder.removeAll { $0 == popupKind }
            openKindOrder.append(popupKind)
        case .dismissed:
            guard openTokensByKind[popupKind] == presentationToken else {
                lock.unlock()
                return
            }
            openTokensByKind.removeValue(forKey: popupKind)
            openKindOrder.removeAll { $0 == popupKind }
        }
        let sequence = nextSequence
        nextSequence &+= 1
        emittedCount += 1
        let isWithinCap = emittedCount <= UIPopupLifecyclePolicy.sessionRecordCap
        let activePopupCount = openKindOrder.count
        lock.unlock()
        guard isWithinCap else { return }
        AutomationLogger.shared.log(
            UIPopupLifecyclePolicy.eventName,
            fields: UIPopupLifecyclePolicy.fields(
                popupKind: popupKind,
                phase: phase,
                presentationToken: presentationToken,
                presentationSequence: sequence,
                keyboardHeight: keyboardHeight,
                activePopupCount: activePopupCount
            )
        )
    }
}
