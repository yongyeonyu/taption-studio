import CoreGraphics
import Foundation
import SwiftUI
import TaptionThemeKit
import UIKit

/// Owner 2026-08-05: "자막에디터의 무음구간 '+'도 활성화/비활성화 구분해서
/// 아이콘 적용."
///
/// The silence row's "+" shipped with `isEnabled: true` hard-coded, so it had
/// exactly one appearance while its own neighbour — the "x" delete control —
/// already had two. This enum is the truth table behind the two states, so the
/// glyph is driven by the conditions that actually refuse the tap instead of a
/// literal.
///
/// What is NOT a disabled state, on purpose:
///
/// * row selection. Owner 2026-08-04 2nd pass already rejected a
///   disabled-until-selected "+" ("a disabled-until-selected '+' read as a dead
///   button"), and the add path does not need a selection.
/// * a read-only panel WHILE the promoted retained transcript paints the row.
///   Owner defect #5 was resolved by making the painting surface own the touch
///   precisely so the "+" keeps working when `allowsEditing` is false; turning
///   that back into a disabled state would re-file the same defect.
/// * a short gap. `SubtitleTimelineRows.silenceSegment` normalizes every gap to
///   at least one frame, so there is no gap the placeholder cannot occupy.
nonisolated enum SubtitleEditorSilenceAddState: String, Equatable, Sendable, CaseIterable {
    case enabled

    /// The row is not a silence gap, so `addSubtitleFromSilenceSegment` would
    /// return `nil`. Structural for the shipping row (the "+" is only built for
    /// gap rows) and the guard both editor surfaces re-check before committing.
    case notSilenceRow = "not_silence_row"

    /// The LIVE SwiftUI row is the visible surface and the panel is read-only:
    /// `SubtitleEditorPanelView.rowView` replaces the row's hit area with the
    /// row-select rectangle (`allowsHitTesting(allowsEditing ||
    /// allowsSpeakerBadgeInteraction)`, and a gap row can never satisfy the
    /// speaker term), so a tap on this button cannot reach it at all. This is
    /// the state that used to be a silent no-op.
    case rowReadOnly = "row_read_only"

    var isEnabled: Bool { self == .enabled }

    /// Diagnostic reason for a refused tap; `nil` while enabled.
    var refusalReason: String? { isEnabled ? nil : rawValue }
}

nonisolated enum SubtitleEditorSilenceAddEnablementPolicy {
    /// Bounded diagnostics family shared with the retained surface's existing
    /// `silence_add_tap_missed` record.
    static let refusedTapEventName = "silence_add_tap_refused"

    /// Minimum spacing between two refusal records, so a repeated poke on a
    /// disabled control cannot turn into per-touch logging.
    static let refusedTapLogMinimumInterval: TimeInterval = 0.5

    static func state(
        isGap: Bool,
        allowsContentEditing: Bool,
        paintedGlyphIsOwnedByRetainedSurface: Bool
    ) -> SubtitleEditorSilenceAddState {
        guard isGap else { return .notSilenceRow }
        // The promoted retained transcript paints this glyph AND answers for
        // it, so the panel's read-only gate never reaches the finger.
        if paintedGlyphIsOwnedByRetainedSurface { return .enabled }
        return allowsContentEditing ? .enabled : .rowReadOnly
    }
}

/// Bounded writer for a tap that landed on a DISABLED "+".
///
/// Bounded twice: by a minimum interval between records, and by a hard session
/// cap, so a repeated poke on a disabled control can never turn into per-touch
/// logging. This extends the retained surface's existing
/// `silence_add_tap_missed` family — that record names a touch the painted "+"
/// did not claim, this one names a touch it claimed and then refused.
nonisolated final class SubtitleEditorSilenceAddRefusalDiagnostics: @unchecked Sendable {
    static let shared = SubtitleEditorSilenceAddRefusalDiagnostics()
    static let sessionRecordCap = 200

    private let lock = NSLock()
    private var lastRecordTime: TimeInterval = -.greatestFiniteMagnitude
    private var emittedCount = 0

    init() {}

    var loggedRecordCount: Int {
        lock.lock()
        defer { lock.unlock() }
        return emittedCount
    }

    /// Test seam: `now` is injected so the interval bound is provable without
    /// sleeping.
    @discardableResult
    func recordRefusedTap(
        reason: String,
        surface: String,
        now: TimeInterval = Date().timeIntervalSinceReferenceDate
    ) -> Bool {
        lock.lock()
        let interval = now - lastRecordTime
        guard interval >= SubtitleEditorSilenceAddEnablementPolicy.refusedTapLogMinimumInterval,
              emittedCount < Self.sessionRecordCap else {
            lock.unlock()
            return false
        }
        lastRecordTime = now
        emittedCount += 1
        lock.unlock()
        AutomationLogger.shared.log(
            SubtitleEditorSilenceAddEnablementPolicy.refusedTapEventName,
            fields: [
                "reason": .string(reason),
                "surface": .string(surface),
                "control": .string("silence_add")
            ]
        )
        return true
    }

    /// Test seam only.
    func resetForTesting() {
        lock.lock()
        lastRecordTime = -.greatestFiniteMagnitude
        emittedCount = 0
        lock.unlock()
    }
}

/// Presentation emphasis is intentionally separate from action availability.
/// Every silence row remains tappable; the selected/current row keeps the
/// existing strong appearance while the other rows use the theme's inactive
/// leaf and shared disabled opacity. A genuinely refused action uses that same
/// subdued chrome without changing any layout or hit target.
nonisolated enum SubtitleEditorSilenceAddPresentation: Equatable, Sendable {
    case active
    case inactive
    case disabled

    static func resolve(
        actionState: SubtitleEditorSilenceAddState,
        isVisuallyActive: Bool
    ) -> Self {
        guard actionState.isEnabled else { return .disabled }
        return isVisuallyActive ? .active : .inactive
    }

    var usesActivePalette: Bool { self == .active }
}

nonisolated enum SubtitleEditorSilenceAddIconStyle {
    static let symbolName = "plus"

    static func symbolWeight(
        presentation: SubtitleEditorSilenceAddPresentation
    ) -> Font.Weight {
        presentation == .active ? .bold : .regular
    }

    static func drawsRing(
        presentation: SubtitleEditorSilenceAddPresentation
    ) -> Bool {
        presentation == .active
    }

    /// UIKit weight for the retained transcript, which paints the same glyph
    /// with Core Graphics rather than SwiftUI.
    static func uiSymbolWeight(
        presentation: SubtitleEditorSilenceAddPresentation
    ) -> UIFont.Weight {
        presentation == .active ? .bold : .regular
    }

    static var disabledOpacity: CGFloat {
        CGFloat(EditorThemePaletteCatalog.bundled.stateRules.disabledOpacity)
    }

    static func visualOpacity(
        presentation: SubtitleEditorSilenceAddPresentation
    ) -> CGFloat {
        presentation == .active ? 1 : disabledOpacity
    }
}
