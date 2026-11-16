import Combine
import SwiftUI

/// Shared owner of the widget reposition mode (owner 08-15: a 1s hold on either
/// `<<` or `>>` highlights the widget, a swipe with 1px destination guides
/// moves it, and changing the position ends the mode immediately).
///
/// It is shared rather than per-view because the two repositionable widgets —
/// the main playback transport and the trackpad control column (zoom toolbar +
/// special buttons) — live in different view trees, and only one may be
/// highlighted at a time. The rule itself lives in `WidgetRepositionModeState`
/// so it stays unit-testable; this class only publishes it to SwiftUI.
/// Main-thread only: it is created, read and mutated exclusively from SwiftUI
/// view bodies and gesture callbacks, matching the other view-owned
/// `ObservableObject` caches in this target.
final class EditorWidgetRepositionController: ObservableObject {
    static let shared = EditorWidgetRepositionController()

    @Published private(set) var state = WidgetRepositionModeState()

    init() {}

    var activeTarget: WidgetRepositionGesturePolicy.Target? { state.activeTarget }
    var snapState: WidgetRepositionGesturePolicy.SnapState { state.snapState }
    var candidateIndex: Int? { state.candidateIndex }

    func isActive(_ target: WidgetRepositionGesturePolicy.Target) -> Bool {
        state.isActive(target)
    }

    func activate(_ target: WidgetRepositionGesturePolicy.Target) {
        state.activate(target)
        AutomationLogger.shared.log(
            "widget_reposition_mode",
            fields: [
                "target": .string(target.rawValue),
                "phase": .string("activated"),
                "hold_seconds": .double(WidgetRepositionGesturePolicy.activationHoldSeconds)
            ]
        )
    }

    func updateSnapState(_ snapState: WidgetRepositionGesturePolicy.SnapState) {
        guard state.snapState != snapState else { return }
        state.updateSnapState(snapState)
    }

    func updateResolution(
        _ resolution: WidgetRepositionGesturePolicy.CandidateResolution
    ) {
        guard state.snapState != resolution.snapState
                || state.candidateIndex != resolution.candidateIndex else {
            return
        }
        state.updateResolution(resolution)
    }

    /// Ends the mode. Called both on a committed move ("위치를 바꾸면 즉시 종료")
    /// and on a cancelled swipe, so the highlight can never outlive the gesture.
    func deactivate(reason: String) {
        guard let target = state.activeTarget else { return }
        state.deactivate()
        AutomationLogger.shared.log(
            "widget_reposition_mode",
            fields: [
                "target": .string(target.rawValue),
                "phase": .string("deactivated"),
                "reason": .string(reason)
            ]
        )
    }
}

extension EditorWidgetRepositionController {
    /// Key paths of every `@Published` property, built at launch by
    /// `PublishedKeyPathPrewarm` (generated, REL1116ALL).
    static func publishedKeyPathsForPrewarm() -> [AnyKeyPath] {
        [
            \EditorWidgetRepositionController.state,
            \EditorWidgetRepositionController._state
        ]
    }
}
