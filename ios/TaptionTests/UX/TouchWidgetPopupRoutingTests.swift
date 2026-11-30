import Foundation
import Testing
@testable import Taption

@Suite("Touch widget popup routing")
struct TouchWidgetPopupRoutingTests {
    private func sourceText(_ path: String) throws -> String {
        let iosRoot = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        return try String(
            contentsOf: iosRoot.appendingPathComponent(path),
            encoding: .utf8
        )
    }

    @Test func popupStateBlocksTrackpadGestures() {
        #expect(TouchWidgetPopupInteractionState.idle.allowsTrackpadGestures)
        #expect(TouchWidgetPopupInteractionState.subtitleSplitPresented.allowsTrackpadGestures)
        #expect(!TouchWidgetPopupInteractionState.popupPresented.allowsTrackpadGestures)
    }

    @Test func popupStateAlsoBlocksSubtitleTrackGestures() {
        #expect(TouchWidgetPopupInteractionState.idle.allowsSubtitleTrackGestures)
        #expect(!TouchWidgetPopupInteractionState.subtitleSplitPresented.allowsSubtitleTrackGestures)
        #expect(!TouchWidgetPopupInteractionState.popupPresented.allowsSubtitleTrackGestures)
    }

    @Test func onlySplitPopupRoutesTrackpadToAnIsolatedPlayhead() {
        #expect(!TouchWidgetPopupInteractionState.idle.routesTrackpadToIsolatedSubtitleSplit)
        #expect(TouchWidgetPopupInteractionState.subtitleSplitPresented.routesTrackpadToIsolatedSubtitleSplit)
        #expect(!TouchWidgetPopupInteractionState.popupPresented.routesTrackpadToIsolatedSubtitleSplit)
    }

    @Test func frameDestinationNeverFallsBackToCanonicalWhileSplitPopupIsPresented() {
        #expect(TouchWidgetPopupInteractionState.idle.trackpadFrameDestination == .canonicalPlayhead)
        #expect(
            TouchWidgetPopupInteractionState.subtitleSplitPresented.trackpadFrameDestination
                == .subtitleSplitDivider
        )
        #expect(TouchWidgetPopupInteractionState.popupPresented.trackpadFrameDestination == .none)
    }

    @Test func popupStateAddsAccessibleTrackpadReason() {
        let value = TouchWidgetPopupInteractionState.popupPresented
            .trackpadAccessibilityValue(baseHint: AppUIStrings.timelineTrackpadHint)

        #expect(value.contains(AppUIStrings.timelineTrackpadHint))
        #expect(value.contains("Editing popup active"))
    }

    @Test func splitPopupExplainsItsLiveTrackpadRoute() {
        let value = TouchWidgetPopupInteractionState.subtitleSplitPresented
            .trackpadAccessibilityValue(baseHint: AppUIStrings.timelineTrackpadHint)

        #expect(value.contains(AppUIStrings.timelineTrackpadHint))
        #expect(value.contains("Subtitle split playhead active"))
    }

    // MARK: - Owner 10-step items 7+8: popup lifecycle (`ui_popup_lifecycle`)

    @Test func popupLifecycleFieldsCarryTheWholePairInOneRow() {
        let fields = UIPopupLifecyclePolicy.fields(
            popupKind: "split",
            phase: .presented,
            presentationToken: "TOKEN-1",
            presentationSequence: 7,
            keyboardHeight: 336,
            activePopupCount: 1
        )
        #expect(fields["popup_kind"] == .string("split"))
        #expect(fields["phase"] == .string("presented"))
        #expect(fields["presentation_token"] == .string("TOKEN-1"))
        #expect(fields["presentation_sequence"] == .int(7))
        #expect(fields["keyboard_height"] == .double(336))
        #expect(fields["active_popup_count"] == .int(1))
        #expect(fields.count == 6)
    }

    /// Exactly one row per real present and one per real dismiss, no matter how
    /// often a SwiftUI body re-evaluates or how many duplicate teardowns UIKit
    /// posts. Without this a popup body would flood the log.
    @Test func lifecycleEmitsOneRowPerPresentAndOnePerDismiss() {
        let ledger = UIPopupLifecycleLedger()
        for _ in 0..<40 {
            ledger.recordPresented(
                popupKind: "marker_memo",
                presentationToken: "A",
                keyboardHeight: 0
            )
        }
        #expect(ledger.loggedRecordCount == 1)
        #expect(ledger.activePopupKind == "marker_memo")
        #expect(ledger.activePopupToken == "A")
        #expect(ledger.activePopupCount == 1)

        for _ in 0..<40 {
            ledger.recordDismissed(
                popupKind: "marker_memo",
                presentationToken: "A",
                keyboardHeight: 336
            )
        }
        #expect(ledger.loggedRecordCount == 2)
        #expect(ledger.activePopupKind == "")
        #expect(ledger.activePopupToken == "")
        #expect(ledger.activePopupCount == 0)

        // A dismiss for a token that never opened is not a lifecycle fact.
        ledger.recordDismissed(
            popupKind: "marker_memo",
            presentationToken: "GHOST",
            keyboardHeight: 0
        )
        #expect(ledger.loggedRecordCount == 2)
    }

    /// `keyboard_visibility_changed` reads the ACTIVE popup from this ledger, so
    /// the most recent still-open popup has to win over an earlier one.
    @Test func activePopupIsTheMostRecentlyPresentedStillOpenOne() {
        let ledger = UIPopupLifecycleLedger()
        ledger.recordPresented(popupKind: "merge", presentationToken: "M", keyboardHeight: 0)
        ledger.recordPresented(popupKind: "marker_memo", presentationToken: "K", keyboardHeight: 0)
        #expect(ledger.activePopupKind == "marker_memo")
        #expect(ledger.activePopupCount == 2)

        ledger.recordDismissed(popupKind: "marker_memo", presentationToken: "K", keyboardHeight: 0)
        #expect(ledger.activePopupKind == "merge")
        #expect(ledger.activePopupCount == 1)
    }

    @Test func popupLifecycleRecordsAreCappedPerSession() {
        let ledger = UIPopupLifecycleLedger()
        for index in 0..<(UIPopupLifecyclePolicy.sessionRecordCap + 20) {
            ledger.recordPresented(
                popupKind: "split",
                presentationToken: "T\(index)",
                keyboardHeight: 0
            )
        }
        #expect(ledger.loggedRecordCount == UIPopupLifecyclePolicy.sessionRecordCap)
    }

    /// The two touch-widget popup surfaces must actually report the pair; a
    /// `presented` row with no `dismissed` owner is how the marker-popup bug
    /// class stayed invisible.
    @Test func touchWidgetPopupSurfacesReportPresentAndDismiss() throws {
        let container = try sourceText("Taption/UI/Release/TouchWidgetPopupViews.swift")
        #expect(container.contains("UIPopupLifecycleLedger.shared.recordPresented("))
        #expect(container.contains("UIPopupLifecycleLedger.shared.recordDismissed("))
        #expect(container.contains("@State private var presentationToken = UUID().uuidString"))

        let markerMemo = try sourceText("Taption/UI/Release/TimelineMarkerMemoPopupView.swift")
        #expect(markerMemo.contains(#"static let popupKind = "marker_memo""#))
        #expect(markerMemo.contains("UIPopupLifecycleLedger.shared.recordPresented("))
        #expect(markerMemo.contains("UIPopupLifecycleLedger.shared.recordDismissed("))
    }

    /// The two video-timeline modals complete the ledger's coverage: 프레임 이동
    /// pairs on the draft's own presentation token (the same identity the
    /// debounced dismissal is stamped with, so one popup cannot be logged as
    /// two), and 영상 정보 mints its own per-presentation token.
    @Test func videoTimelinePopupSurfacesReportPresentAndDismiss() throws {
        let source = try sourceText("Taption/UI/Release/VideoTimelinePopupViews.swift")

        #expect(source.contains(#"static let popupKind = "video_frame_jump""#))
        #expect(source.contains(#"static let popupKind = "video_info""#))
        #expect(
            source.components(
                separatedBy: "UIPopupLifecycleLedger.shared.recordPresented("
            ).count == 3,
            "one presented row for 프레임 이동 and one for 영상 정보"
        )
        #expect(
            source.components(
                separatedBy: "UIPopupLifecycleLedger.shared.recordDismissed("
            ).count == 3,
            "every presented row has exactly one dismiss owner"
        )
        // 프레임 이동 must reuse the draft's presentation token instead of minting
        // a second identity the editor's dismissal guard could not join.
        #expect(
            source.components(
                separatedBy: "presentationToken: draft.presentationToken.uuidString"
            ).count == 3
        )
        #expect(source.contains("@State private var presentationToken = UUID().uuidString"))
    }

    // MARK: - Owner 10-step items 7+8: gesture route (`trackpad_gesture_route_resolved`)

    @Test func gestureRouteNamesTheOwnerThatActuallyWon() {
        #expect(
            TouchWidgetTrackpadGestureRoute.resolve(
                destination: .canonicalPlayhead,
                claimsSubtitleSplitHandle: false,
                claimsHomeRecentList: false
            ) == .canonicalPlayhead
        )
        #expect(
            TouchWidgetTrackpadGestureRoute.resolve(
                destination: .subtitleSplitDivider,
                claimsSubtitleSplitHandle: false,
                claimsHomeRecentList: false
            ) == .subtitleSplitDivider
        )
        #expect(
            TouchWidgetTrackpadGestureRoute.resolve(
                destination: .none,
                claimsSubtitleSplitHandle: false,
                claimsHomeRecentList: false
            ) == .suppressedByPopup
        )
        // A claimed handle or Home card returns before any destination is read,
        // exactly like the gesture handlers' early returns.
        #expect(
            TouchWidgetTrackpadGestureRoute.resolve(
                destination: .subtitleSplitDivider,
                claimsSubtitleSplitHandle: true,
                claimsHomeRecentList: false
            ) == .subtitleSplitHandle
        )
        #expect(
            TouchWidgetTrackpadGestureRoute.resolve(
                destination: .canonicalPlayhead,
                claimsSubtitleSplitHandle: false,
                claimsHomeRecentList: true
            ) == .homeRecentList
        )
        #expect(
            TouchWidgetTrackpadGestureRoute.resolve(
                destination: .canonicalPlayhead,
                claimsSubtitleSplitHandle: true,
                claimsHomeRecentList: true
            ) == .subtitleSplitHandle
        )
        // Owner (build 38): a TAP inside 자막 분할 모드 reaches the dialog's own
        // 취소/확인, so it outranks the handle the same dialog gives the drag.
        // Everything else is unchanged when no tap action is claimed.
        #expect(
            TouchWidgetTrackpadGestureRoute.resolve(
                destination: .subtitleSplitDivider,
                claimsSubtitleSplitHandle: true,
                claimsHomeRecentList: false,
                claimsSubtitleSplitTapAction: true
            ) == .subtitleSplitTapAction
        )
        #expect(
            TouchWidgetTrackpadGestureRoute.resolve(
                destination: .subtitleSplitDivider,
                claimsSubtitleSplitHandle: true,
                claimsHomeRecentList: false,
                claimsSubtitleSplitTapAction: false
            ) == .subtitleSplitHandle
        )
        #expect(TouchWidgetTrackpadGestureRoute.subtitleSplitTapAction.rawValue
            == "subtitle_split_tap_action")
    }

    @Test func routeDiagnosticNamesAreStableSnakeCase() {
        #expect(TouchWidgetPopupInteractionState.idle.diagnosticName == "idle")
        #expect(
            TouchWidgetPopupInteractionState.subtitleSplitPresented.diagnosticName
                == "subtitle_split_presented"
        )
        #expect(
            TouchWidgetPopupInteractionState.popupPresented.diagnosticName
                == "popup_presented"
        )
        #expect(
            TouchWidgetTrackpadFrameDestination.canonicalPlayhead.diagnosticName
                == "canonical_playhead"
        )
        #expect(
            TouchWidgetTrackpadFrameDestination.subtitleSplitDivider.diagnosticName
                == "subtitle_split_divider"
        )
        #expect(TouchWidgetTrackpadFrameDestination.none.diagnosticName == "none")
    }

    /// Bounded by construction: the route row is emitted from gesture BEGIN and
    /// tap callbacks only. A per-sample emission would make a 240 Hz drag write
    /// hundreds of records.
    @Test func trackpadRouteRowIsEmittedOncePerGestureNotPerSample() throws {
        let view = try sourceText("Taption/UI/Release/TimelineTrackpadView.swift")

        for gesture in [
            "pan",
            "precise_scrub",
            "shuttle",
            "single_tap",
            "double_tap",
            "two_finger_boundary_alignment",
            "two_finger_slice",
            "pinch"
        ] {
            // Argument only: the two one-finger taps additionally declare
            // themselves as taps and carry their measured tap timing, so those
            // calls wrap across lines.
            #expect(
                view.contains(#"gesture: "\#(gesture)""#),
                "gesture \(gesture) must name its winning route"
            )
        }
        // The eight gesture entry points, the playback-rate slide begin
        // (PLAYRT1129, in `onPanBegan`, once per gesture), the two explicit
        // mode-exit callbacks and the one declaration — no per-sample path
        // may reach the log.
        #expect(
            view.components(separatedBy: "logTrackpadGestureRoute(").count - 1 == 12
        )
        #expect(view.contains(#""trackpad_gesture_route_resolved""#))
        #expect(view.contains(#""winning_route": .string(route.rawValue)"#))
        // Owner (build 39): the row carries what the pad measured when it
        // decided a tap, so the next device log proves the window behavior
        // instead of leaving it to be inferred from row order. An interval the
        // pad never observed stays `-1`, never a fabricated 0.
        #expect(view.contains(#""interval_ms": .double("#))
        #expect(view.contains(#""post_scrub_interval_ms": .double("#))
        #expect(view.contains(#""tap_decision_window_ms": .double("#))
        #expect(view.contains("guard let seconds else { return -1 }"))
        // Update / finish samples must never carry the row.
        for perSampleFunction in [
            "private func updatePan(",
            "private func updatePlayheadDrag(",
            "private func finishPan(",
            "private func scrubPlayhead("
        ] {
            let body = view.components(separatedBy: perSampleFunction)
            #expect(body.count == 2, "expected exactly one \(perSampleFunction)")
            let slice = body[1].prefix(1_200)
            #expect(
                !slice.contains("logTrackpadGestureRoute("),
                "\(perSampleFunction) must not emit a per-sample route row"
            )
        }
    }
}
