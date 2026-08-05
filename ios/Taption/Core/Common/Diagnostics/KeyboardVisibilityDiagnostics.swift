import CoreGraphics
import Foundation

/// Owner 10-step items 7+8: the software keyboard's own show/hide already has a
/// rich trace, but it lives in `input.jsonl` and it never names the popup that
/// was on screen when the keyboard moved. That pairing is exactly the
/// marker-popup class of bug ("편집모드에서 마커 추가 창이 키보드 때문에 가림"),
/// so it gets one bounded row in `latest.jsonl` next to
/// `ui_popup_lifecycle`.
///
/// ## Field contract (`keyboard_visibility_changed`)
///
/// | field | meaning |
/// |---|---|
/// | `is_visible` | the software keyboard is on screen after this transition |
/// | `keyboard_height` | measured height in points (`0` once hidden) |
/// | `phase` | which terminal notification produced the row (`did_show` / `did_hide`) |
/// | `active_popup_kind` | popup the `UIPopupLifecycleLedger` considers open, or `""` |
/// | `active_popup_token` | that popup's `presentation_token`, so the pair joins |
/// | `active_popup_count` | how many popups were open |
/// | `editor_mode_kind` | `normal` or the active editing surface |
///
/// ## Boundedness
///
/// One row per real visibility transition: a repeat with the same visibility,
/// the same rounded height AND the same active popup is dropped, so UIKit
/// responder churn (which posts full show/hide cycles) cannot multiply it. A
/// hard per-process cap backs that up.
nonisolated final class KeyboardVisibilityDiagnostics: @unchecked Sendable {
    static let shared = KeyboardVisibilityDiagnostics()
    static let eventName = "keyboard_visibility_changed"
    /// Fail-safe cap: even if the dedupe regressed, responder churn could not
    /// turn this into per-frame logging.
    static let sessionRecordCap = 2_000

    private let lock = NSLock()
    private var lastReportedKey: String?
    private var emittedCount = 0

    init() {}

    var loggedRecordCount: Int {
        lock.lock()
        defer { lock.unlock() }
        return min(emittedCount, Self.sessionRecordCap)
    }

    func recordVisibility(
        isVisible: Bool,
        keyboardHeight: CGFloat,
        phase: String,
        editorModeKind: String,
        popupLedger: UIPopupLifecycleLedger = .shared
    ) {
        let roundedHeight = keyboardHeight.isFinite
            ? Double((keyboardHeight).rounded())
            : 0
        let activePopupKind = popupLedger.activePopupKind
        let key = "\(isVisible)|\(roundedHeight)|\(activePopupKind)"
        lock.lock()
        guard lastReportedKey != key else {
            lock.unlock()
            return
        }
        lastReportedKey = key
        emittedCount += 1
        let isWithinCap = emittedCount <= Self.sessionRecordCap
        lock.unlock()
        guard isWithinCap else { return }
        AutomationLogger.shared.log(
            Self.eventName,
            fields: [
                "is_visible": .bool(isVisible),
                "keyboard_height": .double(roundedHeight),
                "phase": .string(phase),
                "active_popup_kind": .string(activePopupKind),
                "active_popup_token": .string(popupLedger.activePopupToken),
                "active_popup_count": .int(popupLedger.activePopupCount),
                "editor_mode_kind": .string(editorModeKind)
            ]
        )
    }
}
