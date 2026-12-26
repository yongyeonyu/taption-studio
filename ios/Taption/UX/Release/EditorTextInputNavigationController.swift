import Combine
import Foundation
import UIKit

nonisolated enum SubtitleSoftwareKeyboardAction: String, CaseIterable {
    case backspace
    case cursorLeft
    case lineBreak
    case cursorRight
    case space
}

struct EditorSynchronizedTextState: Equatable {
    let segmentID: UUID
    let text: String
    let selectedRange: NSRange
}

/// One-shot proof created synchronously at the UIKit responder boundary when
/// the software-keyboard Hide control is classified as a user action.
/// Delivery may happen after a SwiftUI remount; consumers must not reclassify
/// the responder state after this token has been issued.
nonisolated struct SoftwareKeyboardHideIntentToken: Equatable, Sendable {
    let id: UUID
    let source: String
}

/// Concrete UIKit surface competing for the one subtitle-text responder.
///
/// Landscape editing replaces the inline timeline field with the video-overlay
/// field after the keyboard changes the layout. Both fields can coexist for a
/// few SwiftUI transactions, so navigation mode and segment ID alone cannot
/// arbitrate responder ownership. The overlay is the authoritative landscape
/// host; the inline field remains the fallback until that host is mounted.
nonisolated enum SubtitleTextInputSurface: String, Equatable, Sendable {
    case timelineBlock
    case editModeOverlay
    case subtitleEditor

    fileprivate var focusPriority: Int {
        switch self {
        case .timelineBlock:
            return 10
        case .editModeOverlay:
            return 20
        case .subtitleEditor:
            return 30
        }
    }
}

@MainActor
final class EditorTextSynchronizationStore: ObservableObject {
    @Published private(set) var state: EditorSynchronizedTextState?

    func synchronize(_ state: EditorSynchronizedTextState) {
        guard self.state != state else { return }
        self.state = state
    }

    func clear() {
        guard state != nil else { return }
        state = nil
    }
}

@MainActor
final class EditorTextInputNavigationController: ObservableObject {
    /// Stable correlation key shared by editor, text-view, retention-field,
    /// keyboard-notification, and trackpad diagnostics for one canvas lifetime.
    let diagnosticLifecycleID = UUID()
    static let keyboardRetentionReleaseDelayNanoseconds: UInt64 = 1_350_000_000
    static let boundaryDragKeyboardPreservationReleaseDelayNanoseconds: UInt64 = 650_000_000
    static let focusAcquisitionShieldReleaseDelayNanoseconds: UInt64 = 1_150_000_000
    /// Upper bound on the focus-acquisition shield (B-5, build 656 regression).
    ///
    /// The shield protects exactly ONE in-flight focus acquisition, and its only
    /// release — `scheduleFocusAcquisitionShieldReleaseIfNeeded`, reached from
    /// `completeSubtitleEditorTransferIfNeeded` — is gated on the shield naming
    /// the same segment that just acquired focus. A late dismantle of the
    /// OUTGOING row re-arms the shield for that outgoing segment *after* the
    /// incoming row has already begun editing, so the guard never matches and
    /// nothing ever clears it. A live shield on a foreign segment makes
    /// `isBlockingFocusAcquisitionForKeyboardHide` permanently true, which makes
    /// `shouldClassifyBlockedResignAsUserKeyboardDismiss` permanently false —
    /// the software keyboard's hide key is then swallowed with a bare
    /// `resign_first_responder_blocked` and no user-dismiss classification.
    ///
    /// Sizing: it must exceed `focusAcquisitionShieldReleaseDelayNanoseconds`
    /// (1.15s), the window a legitimate acquisition already occupies, so a live
    /// transfer never expires mid-flight.
    static let focusAcquisitionShieldMaximumAge: TimeInterval = 2.0
    /// Upper bound on the focus-acquisition shield AS THE EXPLICIT-HIDE
    /// CLASSIFIER sees it (B-6, owner: "누르면 바로 숨어야 한다").
    ///
    /// `focusAcquisitionShieldMaximumAge` (2.0s) is the shield's general safety
    /// net, sized for its OTHER job: absorbing late keyboard notifications for
    /// the row it names. Leaving the hide classifier on that clock means a
    /// stale shield can swallow the hide key for up to two seconds — the
    /// residual delay left by the B-5 fix, and the owner's "느리다".
    ///
    /// The classifier asks a narrower question: "is the app moving focus away
    /// from the row the user is looking at RIGHT NOW?" That move always
    /// completes within a runloop turn or two of the arm — device log
    /// 20260729-001210 shows `fast_focus_acquisition_prepared` at 30.448 and
    /// `navigation_target_synced_for_editing_entry` at 30.459, 11 ms later, and
    /// the deferred focus path adds only
    /// `SubtitleEditModeCoordinator.deferredFocusDelayNanoseconds` (70 ms).
    ///
    /// Sized to match `boundaryJumpUserHideShieldMaximumAge` and
    /// `preservingTouchUserHideShieldMaximumAge` (0.4s) — the two existing
    /// shields that answer this same "is this hide the user's?" question — and
    /// backed by the driver guard in
    /// `userKeyboardHideClassificationShieldSegmentID`, so a genuinely slow
    /// handoff that still has a driver keeps its shield past this age.
    static let focusAcquisitionShieldUserHideShieldMaximumAge: TimeInterval = 0.4
    /// UIKit can deliver one delayed `resignFirstResponder()` after SwiftUI has
    /// replaced a subtitle text view and the replacement has already focused.
    /// The 2026-08-03 iPad trace delivered that stale resign 1.77 seconds after
    /// the remount began. Without a separate one-shot shield, the settled-focus
    /// classifier promotes it to the software-keyboard Hide action and exits
    /// edit mode even though the user only dragged the timeline.
    static let responderReplacementHideShieldMaximumAge: TimeInterval = 2.0
    /// How long a stamped explicit-hide press stays the origin for
    /// `explicit_hide_request_to_resign_ms`. Long enough to cover the whole
    /// press → resign wire, short enough that an abandoned press never
    /// attributes its age to the next, unrelated hide.
    static let explicitKeyboardHideRequestOriginLifetime: TimeInterval = 1.0
    static let explicitKeyboardHideIntentLifetime: TimeInterval = 2.0
    /// Upper bound on the explicit-hide LATCH (the request half already expires
    /// after `explicitKeyboardHideIntentLifetime`). Chosen well above every
    /// stale-callback shield in this file — retention release 1.35s, focus
    /// acquisition shield 1.15s, boundary drag 0.65s — so the latch still
    /// rejects the delayed refocus callbacks it was introduced for, while never
    /// blocking a deliberate edit request indefinitely.
    static let explicitKeyboardHideLatchLifetime: TimeInterval = 5.0

    /// Maximum age of a keyboard-navigation interaction latch — the twin of
    /// `boundaryJumpUserHideShieldMaximumAge`.
    ///
    /// Dropping the unpaired arm in `syncNavigationTargetForEditingEntry` fixed
    /// the reachable strand, but the two remaining arms can still be stranded
    /// when their release never arrives: the release for a successful <</>> is
    /// focus arrival (`completeSubtitleEditorTransferIfNeeded`, called only from
    /// `textViewDidBeginEditing`), and there is no watchdog.
    /// `handleEditingPlaybackBoundaryJump` arms unconditionally while editing and
    /// then returns on its throttled branch with no transfer, no focus request
    /// and no end call — a rapid burst's trailing press is exactly the one the
    /// throttle drops. The deferred-focus aborts in `SubtitleEditModeCoordinator`
    /// strand it the same way. Each reproduces the same swallowed hide press.
    ///
    /// Sizing: unlike the boundary-jump shield (0.4s — it only absorbs the OS's
    /// trailing transient will-hide), this latch must survive a real handoff:
    /// touch-down, action, SwiftUI view replacement, `textViewDidBeginEditing`.
    /// It must exceed `focusAcquisitionShieldReleaseDelayNanoseconds` (1.15s),
    /// the longest window a legitimate acquisition occupies, so a live transfer
    /// never expires mid-flight — while still being long gone before the user's
    /// next deliberate hide press.
    nonisolated static let keyboardNavigationInteractionLatchMaximumAge: TimeInterval = 1.2

    private weak var activeTextView: SubtitleMultilineUITextView?
    /// The sole responder candidate allowed to acquire focus or classify a
    /// blocked resign as the software-keyboard Hide key. This is deliberately
    /// separate from `activeTextView`: ownership must be established before
    /// `textViewDidBeginEditing`, while registration happens afterwards.
    private weak var authoritativeTextInputFocusOwnerView:
        SubtitleMultilineUITextView?
    private(set) var authoritativeTextInputFocusOwnerID: UUID?
    private(set) var authoritativeTextInputFocusSurface:
        SubtitleTextInputSurface?
    private(set) var authoritativeTextInputFocusMode:
        KeyboardNavigationOverlayMode?
    private(set) var authoritativeTextInputFocusSegmentID: UUID?
    /// Logical edit target published synchronously by the entry/retarget path.
    /// Stale rows for a previous segment may remain mounted, but they cannot
    /// reclaim responder ownership after this target changes.
    private(set) var subtitleTextInputFocusTargetID: UUID?
    /// The concrete editing surface selected with the target.  A timeline
    /// pencil entry can temporarily leave the subtitle-editor row mounted for
    /// the same segment; that dormant row must not win the responder race just
    /// because it has a higher visual surface priority.
    private(set) var subtitleTextInputFocusTargetMode:
        KeyboardNavigationOverlayMode?
    /// Every mounted retention field, most recently registered last. Layout
    /// branch changes and retained mode-transition hosts can mount a second
    /// `KeyboardRetentionResponderView` outside the window; with a single
    /// last-writer slot that detached copy stole the registration, every
    /// claim returned false, and the keyboard dropped until the next text
    /// view focused (09-28 device log: `first_responder_claimed=false`).
    private var keyboardRetentionTextFieldRegistrations: [WeakKeyboardRetentionTextField] = []
    private var keyboardRetentionTextField: KeyboardRetentionUITextField? {
        let fields = keyboardRetentionTextFieldRegistrations.compactMap(\.field)
        return fields.first(where: \.isFirstResponder)
            ?? fields.last(where: { $0.window != nil })
            ?? fields.last
    }
    private var pendingKeyboardRetentionReleaseTask: Task<Void, Never>?
    private var pendingBoundaryDragKeyboardPreservationReleaseTask: Task<Void, Never>?
    private var pendingFocusAcquisitionShieldReleaseTask: Task<Void, Never>?
    // ipad-boundary-jump-rapid-keyboard-loss: the transient preservation shields
    // (focus-acquisition shield, retention, recent-preserving-touch) all expire in
    // well under a second, but a keyboard-will-hide triggered by a rapid << / >>
    // burst can arrive ~1s after the last press. This timestamp lets the
    // will-hide handler keep preserving the keyboard for a short grace window
    // after boundary-jump activity, independent of those shorter-lived shields.
    private var lastBoundaryJumpKeyboardPreservationUptime: TimeInterval = 0
    // ipad-boundary-jump-input-throttle: timestamp of the last accepted << / >>
    // jump, used to ignore rapid repeats that come in faster than the throttle.
    private var lastBoundaryJumpInputUptime: TimeInterval = 0
    private(set) var activeMode: KeyboardNavigationOverlayMode?
    private(set) var activeSegmentID: UUID?
    private(set) var pendingSubtitleEditorTransferTargetID: UUID?
    /// Synchronous ownership token for an app-initiated UITextView responder
    /// replacement. SwiftUI can remount the same subtitle editor while the
    /// keyboard-driven landscape layout settles; UIKit then asks the outgoing
    /// view to resign inside the incoming view's `becomeFirstResponder()` call.
    /// That resign is an internal handoff, never the software-keyboard hide key.
    private(set) var textViewFocusHandoffTargetID: UUID?
    /// One-shot guard for the delayed UIKit resign that can trail a retained
    /// text-view replacement. It is independent from the short synchronous
    /// `textViewFocusHandoffTargetID` token because the device callback arrives
    /// after that transaction has completed.
    private(set) var responderReplacementHideShieldSegmentID: UUID?
    private(set) var responderReplacementHideShieldOutgoingOwnerID: UUID?
    private(set) var responderReplacementHideShieldArmedUptime: TimeInterval = 0
    /// One-shot proof that a live responder synchronously classified a resign
    /// as the software-keyboard Hide action. The UITextView delivers its
    /// callback on the next main-actor turn, when a SwiftUI remount may already
    /// have replaced the registered responder or armed a transfer shield. That
    /// later state must not revoke user intent that was valid at the responder
    /// boundary.
    private var classifiedResponderKeyboardHideIntent:
        SoftwareKeyboardHideIntentToken?
    /// True only while the UIKit responder that classified the Hide key is
    /// delivering its typed intent on that same call stack.  The canvas can
    /// publish normal mode immediately, while the originating responder then
    /// forwards the actual UIKit resignation without a nested resign call.
    private var isDeliveringResponderKeyboardHideIntent = false
    var hasClassifiedResponderKeyboardHideIntent: Bool {
        classifiedResponderKeyboardHideIntent != nil
    }
    private(set) var keyboardNavigationInteractionSourceID: UUID?
    private(set) var keyboardNavigationResignShieldSegmentID: UUID?
    private(set) var keyboardRetentionInputSegmentID: UUID?
    private(set) var pendingDocumentEndFocusSegmentID: UUID?
    /// UTF-16 caret for the pending focus instead of the document end (the
    /// join point after a Backspace merge). nil = document end.
    private var pendingFocusCaretUTF16Offset: Int?
    private(set) var focusAcquisitionShieldSegmentID: UUID?
    private(set) var focusAcquisitionShieldArmedUptime: TimeInterval = 0
    private(set) var boundaryDragKeyboardPreservationSegmentID: UUID?
    private(set) var boundaryDragKeyboardPreservationEdge: String?
    private(set) var boundaryDragKeyboardPreservationBehavior: String?
    private(set) var boundaryDragKeyboardPreservationSequence = 0
    private(set) var boundaryDragKeyboardPreservationReleaseSequence = 0
    private(set) var boundaryDragKeyboardPreservationStartedUptime: TimeInterval = 0
    private(set) var lastKeyboardPreservingTouchSegmentID: UUID?
    private(set) var lastKeyboardPreservingTouchUptime: TimeInterval = 0
    private(set) var lastSubtitleListScrollUptime: TimeInterval = 0
    private(set) var keyboardNavigationInteractionArmedUptime: TimeInterval = 0
    private(set) var pendingExplicitKeyboardHideSegmentID: UUID?
    private(set) var pendingExplicitKeyboardHideUptime: TimeInterval = 0
    /// B-6 measurement: when the user's hide press first reached the app, so
    /// `explicit_hide_request_to_resign_ms` in the device log is a measured
    /// latency instead of an inference. Stamped by
    /// `markExplicitKeyboardHideRequestOrigin`, consumed by
    /// `beginExplicitKeyboardHideRequest`.
    private(set) var explicitKeyboardHideRequestOriginUptime: TimeInterval = 0
    private(set) var explicitKeyboardHideRequestOriginSource: String?
    // B-4 (clock-less blocker): the latch used to have no expiry, and its only
    // production clearer (`resumeTextEditingAfterExplicitKeyboardHide`) is
    // reached from the deliberate pencil/F2 entry path — i.e. downstream of a
    // gate the latch itself closes. A latch that outlives every stale
    // refocus callback it exists to reject has no remaining purpose, so it now
    // expires on a clock. Expiry never SHOWS the keyboard; it only stops the
    // latch from rejecting the user's next deliberate edit request forever.
    private var isExplicitKeyboardHideLatchArmed = false
    private(set) var explicitKeyboardHideLatchUptime: TimeInterval = 0
    var isExplicitKeyboardHideLatched: Bool {
        guard isExplicitKeyboardHideLatchArmed else { return false }
        return explicitKeyboardHideLatchAge <= Self.explicitKeyboardHideLatchLifetime
    }
    var explicitKeyboardHideLatchAge: TimeInterval {
        guard isExplicitKeyboardHideLatchArmed else { return 0 }
        return max(0, ProcessInfo.processInfo.systemUptime - explicitKeyboardHideLatchUptime)
    }
    /// Owner 668: "숨김버튼 눌러도 다시 나온다" / "숨김버튼으로 키보드가 숨겨지지 않음".
    ///
    /// A responder-confirmed Hide now ends the canonical editing session. The
    /// responder teardown still spans several UIKit/SwiftUI callbacks, though,
    /// and every short-lived suppression that stops a remounted view from
    /// re-summoning the keyboard is on a CLOCK: the request expires after
    /// `explicitKeyboardHideIntentLifetime` (2s), the latch after
    /// `explicitKeyboardHideLatchLifetime` (5s). The editing session has no
    /// clock. A delayed teardown or remount can outlive both clocks and make a
    /// stale responder claim before normal-mode cleanup has fully settled.
    ///
    /// Build 668 (`33d1b25ec`) made that reachable with NO user action: the
    /// layout mode now derives from keyboard height, so the hide itself swaps
    /// the whole editor view branch, SwiftUI rebuilds the focused text view,
    /// and the rebuilt view re-acquires first responder.
    ///
    /// This intent records the opposite fact and has no clock: *the exiting
    /// editing lifetime no longer asks for the software keyboard*. It is NOT the
    /// clock-less-blocker anti-pattern, because it gates only UNSOLICITED
    /// raises and every clearer is a user-initiated edit request that this
    /// flag does not gate — `resumeTextEditingAfterExplicitKeyboardHide()`
    /// (pencil / F2 entry) and `noteUserRequestedTextEditingEntry()` (row and
    /// segment taps), plus `clear()` when the session itself ends.
    private(set) var withholdsSoftwareKeyboardForEditingSession = false
    /// The predicate every path that can put the software keyboard back on
    /// screen WITHOUT the user asking for it must read.
    ///
    /// Deliberately distinct from `isExplicitKeyboardHideSuppressionActive`:
    /// that value still gates the paths that must expire (a deliberate
    /// text-editing entry, `beginSubtitleTextEditingCommon`), so a row tap
    /// keeps working exactly as `be6e52909` landed it.
    var suppressesUnsolicitedSoftwareKeyboardRaise: Bool {
        isExplicitKeyboardHideSuppressionActive
            || withholdsSoftwareKeyboardForEditingSession
    }
    var focusAcquisitionShieldAge: TimeInterval {
        guard focusAcquisitionShieldSegmentID != nil,
              focusAcquisitionShieldArmedUptime > 0 else {
            return 0
        }
        return max(0, ProcessInfo.processInfo.systemUptime - focusAcquisitionShieldArmedUptime)
    }
    var isFocusAcquisitionShieldExpired: Bool {
        guard focusAcquisitionShieldSegmentID != nil else { return false }
        return focusAcquisitionShieldAge > Self.focusAcquisitionShieldMaximumAge
    }
    /// B-5: the shield as the keyboard-hide classifier must see it. An expired
    /// shield is no shield — a suppression that outlives the one acquisition it
    /// protects may not keep the explicit hide button disabled.
    var effectiveFocusAcquisitionShieldSegmentID: UUID? {
        isFocusAcquisitionShieldExpired ? nil : focusAcquisitionShieldSegmentID
    }
    /// Whether the shield currently has a scheduled clearer at all. A live
    /// shield with this false is the B-5 stuck state.
    var hasPendingFocusAcquisitionShieldRelease: Bool {
        pendingFocusAcquisitionShieldReleaseTask != nil
    }
    /// B-6: the shield as the EXPLICIT-HIDE CLASSIFIER must see it.
    ///
    /// Owner contract: a press on the hide key is the strongest evidence of
    /// user intent in the editor, so it may not wait for a suppression clock.
    /// The shield keeps its long general clock for every keyboard-PRESERVATION
    /// consumer (will-hide policy, retention, boundary drag); only the
    /// classifier reads it through the short user-hide clock, and only while
    /// nothing is still demonstrably steering focus at the shielded row.
    ///
    /// Narrowing this predicate can never drop the keyboard on its own — it
    /// only decides whether a resign UIKit ALREADY delivered is attributed to
    /// the user. The app's own focus-state resigns are excluded upstream by
    /// `SubtitleMultilineUITextView.resignFirstResponderForFocusStateUpdate`.
    var userKeyboardHideClassificationShieldSegmentID: UUID? {
        guard let focusAcquisitionShieldSegmentID,
              !isFocusAcquisitionShieldExpired else {
            return nil
        }
        if focusAcquisitionShieldAge <= Self.focusAcquisitionShieldUserHideShieldMaximumAge {
            return focusAcquisitionShieldSegmentID
        }
        // Older than any measured handoff, but a driver is still pointing at
        // the shielded row, so the acquisition may genuinely be slow.
        guard pendingSubtitleEditorTransferTargetID == focusAcquisitionShieldSegmentID
            || activeKeyboardNavigationInteractionSourceID() == focusAcquisitionShieldSegmentID else {
            return nil
        }
        return focusAcquisitionShieldSegmentID
    }
    /// `isSettledFocusedSegmentForKeyboardHide` read through the classifier's
    /// shield. Same shape, so the two can never drift apart in structure.
    var isSettledFocusedSegmentForUserKeyboardHideClassification: Bool {
        guard hasFocusedTextInputRegistration,
              let activeSegmentID else {
            return false
        }
        if let shieldSegmentID = userKeyboardHideClassificationShieldSegmentID {
            return shieldSegmentID == activeSegmentID
        }
        return true
    }
    /// `isBlockingFocusAcquisitionForKeyboardHide` read through the classifier's
    /// shield. Every other consumer keeps the long-clock original.
    var isBlockingFocusAcquisitionForUserKeyboardHideClassification: Bool {
        if isBoundaryDragKeyboardPreservationActive {
            return true
        }
        guard !isSettledFocusedSegmentForUserKeyboardHideClassification else {
            return false
        }
        if pendingSubtitleEditorTransferTargetID != nil {
            return true
        }
        guard userKeyboardHideClassificationShieldSegmentID != nil else {
            return false
        }
        return !isLoneFocusAcquisitionShieldSettledOnRetentionResponderForKeyboardHide
    }
    @Published private(set) var isKeyboardRetentionActive = false
    let textSynchronizationStore = EditorTextSynchronizationStore()
    var synchronizedTextState: EditorSynchronizedTextState? {
        textSynchronizationStore.state
    }

    var onMoveUp: (() -> Void)?
    var onMoveDown: (() -> Void)?
    var onKeyboardRetentionTextInput: ((UUID, String) -> Void)?
    var onHardwareReturnRequested: (() -> Void)?
    var onSoftwareKeyboardDismissRequested: ((SoftwareKeyboardHideIntentToken) -> Void)?

    func register(
        textView: SubtitleMultilineUITextView,
        mode: KeyboardNavigationOverlayMode,
        segmentID: UUID
    ) {
        let _ = logKeyboardLifecycleFunction()
        activeTextView = textView
        activeMode = mode
        activeSegmentID = segmentID
        synchronizeTextState(
            segmentID: segmentID,
            text: textView.text ?? "",
            selectedRange: textView.selectedRange
        )
        logLifecycle(
            phase: "text_view_registered",
            fields: [
                "mode": .string("\(mode)"),
                "segment_id": .string(segmentID.uuidString),
                "is_first_responder": .bool(textView.isFirstResponder)
            ]
        )
    }

    /// Claims the one subtitle responder candidate for the active edit target.
    ///
    /// A higher-priority surface replaces a lower-priority fallback. Two
    /// instances of the same surface never steal focus from a live responder;
    /// a remounted instance takes over only after the old one is no longer
    /// focused. This makes layout-driven timeline -> overlay replacement a
    /// deterministic handoff instead of a focus retry race.
    @discardableResult
    func claimSubtitleTextInputFocusOwner(
        id: UUID,
        textView: SubtitleMultilineUITextView,
        surface: SubtitleTextInputSurface,
        mode: KeyboardNavigationOverlayMode,
        segmentID: UUID
    ) -> Bool {
        let _ = logKeyboardLifecycleFunction()
        if let subtitleTextInputFocusTargetID,
           subtitleTextInputFocusTargetID != segmentID {
            logLifecycle(
                phase: "text_input_focus_owner_rejected_stale_target",
                fields: [
                    "candidate_owner_id": .string(id.uuidString),
                    "candidate_surface": .string(surface.rawValue),
                    "candidate_segment_id": .string(segmentID.uuidString),
                    "focus_target_segment_id": .string(
                        subtitleTextInputFocusTargetID.uuidString
                    )
                ],
                flush: true
            )
            return false
        }
        if let subtitleTextInputFocusTargetMode,
           subtitleTextInputFocusTargetMode != mode {
            logLifecycle(
                phase: "text_input_focus_owner_rejected_non_target_mode",
                fields: [
                    "candidate_owner_id": .string(id.uuidString),
                    "candidate_surface": .string(surface.rawValue),
                    "candidate_mode": .string("\(mode)"),
                    "candidate_segment_id": .string(segmentID.uuidString),
                    "focus_target_mode": .string(
                        "\(subtitleTextInputFocusTargetMode)"
                    )
                ],
                flush: true
            )
            return false
        }
        if authoritativeTextInputFocusOwnerID == id {
            authoritativeTextInputFocusOwnerView = textView
            return true
        }

        if let currentID = authoritativeTextInputFocusOwnerID,
           let currentSurface = authoritativeTextInputFocusSurface,
           authoritativeTextInputFocusSegmentID == segmentID {
            let currentIsFocused =
                authoritativeTextInputFocusOwnerView?.isFirstResponder == true
            let currentOwnerViewIsAlive =
                authoritativeTextInputFocusOwnerView != nil
            let currentIsWindowAttached =
                authoritativeTextInputFocusOwnerView?.window != nil
            let candidateIsWindowAttached = textView.window != nil
            let candidateOutranksCurrent =
                surface.focusPriority > currentSurface.focusPriority
            let isPreparedSameSegmentReplacement =
                pendingSubtitleEditorTransferTargetID == segmentID
                || effectiveFocusAcquisitionShieldSegmentID == segmentID
            let sameSurfaceCanReplaceDormantOwner =
                surface == currentSurface
                && !currentIsFocused
                && (
                    isPreparedSameSegmentReplacement
                    ||
                    !currentOwnerViewIsAlive
                    || (!currentIsWindowAttached && candidateIsWindowAttached)
                )
            guard candidateOutranksCurrent || sameSurfaceCanReplaceDormantOwner else {
                logLifecycle(
                    phase: "text_input_focus_owner_rejected_competing_surface",
                    fields: [
                        "candidate_owner_id": .string(id.uuidString),
                        "candidate_surface": .string(surface.rawValue),
                        "candidate_segment_id": .string(segmentID.uuidString),
                        "current_owner_id": .string(currentID.uuidString),
                        "current_surface": .string(currentSurface.rawValue),
                        "current_owner_focused": .bool(currentIsFocused),
                        "current_owner_view_alive": .bool(
                            currentOwnerViewIsAlive
                        ),
                        "current_owner_window_attached": .bool(
                            currentIsWindowAttached
                        ),
                        "candidate_window_attached": .bool(
                            candidateIsWindowAttached
                        )
                    ],
                    flush: true
                )
                return false
            }
        }

        authoritativeTextInputFocusOwnerID = id
        authoritativeTextInputFocusOwnerView = textView
        authoritativeTextInputFocusSurface = surface
        authoritativeTextInputFocusMode = mode
        authoritativeTextInputFocusSegmentID = segmentID
        logLifecycle(
            phase: "text_input_focus_owner_claimed",
            fields: [
                "focus_owner_id": .string(id.uuidString),
                "focus_owner_surface": .string(surface.rawValue),
                "focus_owner_mode": .string("\(mode)"),
                "focus_owner_segment_id": .string(segmentID.uuidString)
            ]
        )
        return true
    }

    func isAuthoritativeSubtitleTextInputFocusOwner(id: UUID) -> Bool {
        authoritativeTextInputFocusOwnerID == id
    }

    func releaseSubtitleTextInputFocusOwner(id: UUID) {
        guard authoritativeTextInputFocusOwnerID == id else { return }
        clearSubtitleTextInputFocusOwner()
        logLifecycle(
            phase: "text_input_focus_owner_released",
            fields: ["focus_owner_id": .string(id.uuidString)]
        )
    }

    @discardableResult
    func unregister(
        textView: SubtitleMultilineUITextView,
        segmentID: UUID
    ) -> Bool {
        let _ = logKeyboardLifecycleFunction()
        let isMatchingActiveTextView = activeTextView === textView
        let isLingeringRegistrationForSegment = activeTextView == nil && activeSegmentID == segmentID
        guard isMatchingActiveTextView || isLingeringRegistrationForSegment else {
            return false
        }
        if isExplicitKeyboardHideSuppressionActive {
            clearActiveRegistration()
            logLifecycle(
                phase: "text_view_unregistered_for_explicit_hide",
                fields: [
                    "segment_id": .string(segmentID.uuidString),
                    "is_dismantled": .bool(false)
                ],
                flush: true
            )
            return true
        }
        if shouldPreserveKeyboardDuringSubtitleEditorTransfer(from: segmentID)
            || shouldIgnoreFocusLossDuringSubtitleEditorAcquisition(for: segmentID) {
            clearActiveRegistration()
            activateKeyboardRetention()
            logLifecycle(
                phase: "text_view_unregistered_preserved",
                fields: [
                    "segment_id": .string(segmentID.uuidString),
                    "is_dismantled": .bool(false)
                ],
                flush: true
            )
            return true
        }
        if shouldPreserveStateForStaleUnregister(segmentID: segmentID) {
            clearActiveRegistration()
            activateKeyboardRetention()
            logLifecycle(
                phase: "text_view_unregistered_stale_preserved",
                fields: [
                    "segment_id": .string(segmentID.uuidString),
                    "is_dismantled": .bool(false)
                ],
                flush: true
            )
            return true
        }
        if hasRecentKeyboardPreservingTouch() {
            clearActiveRegistration()
            activateKeyboardRetention()
            logLifecycle(
                phase: "text_view_unregistered_recent_touch_preserved",
                fields: [
                    "segment_id": .string(segmentID.uuidString),
                    "is_dismantled": .bool(false)
                ],
                flush: true
            )
            return true
        }
        clear()
        logLifecycle(
            phase: "text_view_unregistered_cleared",
            fields: [
                "segment_id": .string(segmentID.uuidString),
                "is_dismantled": .bool(false)
            ],
            flush: true
        )
        return true
    }

    @discardableResult
    func unregisterDismantledTextView(
        _ textView: SubtitleMultilineUITextView,
        segmentID: UUID
    ) -> Bool {
        let _ = logKeyboardLifecycleFunction()
        let isMatchingActiveTextView = activeTextView === textView
        let isLingeringRegistrationForSegment = activeTextView == nil && activeSegmentID == segmentID
        guard isMatchingActiveTextView || isLingeringRegistrationForSegment else {
            return false
        }
        clearActiveRegistration()
        if isExplicitKeyboardHideSuppressionActive {
            logLifecycle(
                phase: "text_view_dismantled_for_explicit_hide",
                fields: [
                    "segment_id": .string(segmentID.uuidString),
                    "is_dismantled": .bool(true)
                ],
                flush: true
            )
        } else if shouldPreserveKeyboardDuringSubtitleEditorTransfer(from: segmentID)
            || shouldIgnoreFocusLossDuringSubtitleEditorAcquisition(for: segmentID) {
            // Lesson: when SwiftUI replaces the active editor UITextView, the
            // hidden retention field must claim first responder before UIKit
            // emits a keyboard hide. Otherwise << / >> navigation visibly
            // drops and recreates the iPad/iPhone keyboard.
            activateKeyboardRetention()
            logLifecycle(
                phase: "text_view_dismantled_preserved",
                fields: [
                    "segment_id": .string(segmentID.uuidString),
                    "is_dismantled": .bool(true)
                ],
                flush: true
            )
        } else if shouldPreserveStateForStaleUnregister(segmentID: segmentID) {
            activateKeyboardRetention()
            logLifecycle(
                phase: "text_view_dismantled_stale_preserved",
                fields: [
                    "segment_id": .string(segmentID.uuidString),
                    "is_dismantled": .bool(true)
                ],
                flush: true
            )
        } else if hasRecentKeyboardPreservingTouch() {
            activateKeyboardRetention()
            logLifecycle(
                phase: "text_view_dismantled_recent_touch_preserved",
                fields: [
                    "segment_id": .string(segmentID.uuidString),
                    "is_dismantled": .bool(true)
                ],
                flush: true
            )
        } else if hasRecentSubtitleListScroll() {
            // Owner (07-18, v353 device log): the focused row was virtualized out
            // of the subtitle list by a manual scroll. Claim retention so the
            // keyboard survives and edit mode stays active until the row returns to
            // the window or another row takes focus.
            activateKeyboardRetention()
            logLifecycle(
                phase: "text_view_dismantled_subtitle_scroll_preserved",
                fields: [
                    "segment_id": .string(segmentID.uuidString),
                    "is_dismantled": .bool(true)
                ],
                flush: true
            )
        } else {
            logLifecycle(
                phase: "text_view_dismantled_unregistered",
                fields: [
                    "segment_id": .string(segmentID.uuidString),
                    "is_dismantled": .bool(true)
                ],
                flush: true
            )
        }
        return true
    }

    func clear(
        preservingExplicitKeyboardHide: Bool = false,
        preservingKeyboardRetentionHold: Bool = false
    ) {
        let _ = logKeyboardLifecycleFunction()
        cancelPendingKeyboardRetentionRelease()
        cancelPendingBoundaryDragKeyboardPreservationRelease()
        cancelPendingFocusAcquisitionShieldRelease()
        clearActiveRegistration()
        pendingSubtitleEditorTransferTargetID = nil
        armKeyboardNavigationInteractionSource(nil)
        keyboardNavigationResignShieldSegmentID = nil
        keyboardRetentionInputSegmentID = nil
        pendingDocumentEndFocusSegmentID = nil
        pendingFocusCaretUTF16Offset = nil
        clearFocusAcquisitionShield()
        clearResponderReplacementHideShield()
        clearBoundaryDragKeyboardPreservation()
        subtitleTextInputFocusTargetID = nil
        subtitleTextInputFocusTargetMode = nil
        clearSubtitleTextInputFocusOwner()
        if !preservingExplicitKeyboardHide {
            clearExplicitKeyboardHideRequest()
            disarmExplicitKeyboardHideLatch()
            // The withhold belongs to the editing session. A teardown that is
            // not preserving the hide ends the session, so it ends here too.
            withholdsSoftwareKeyboardForEditingSession = false
        }
        // Owner (07-18): an internal-keyboard edit exit keeps the soft
        // keyboard via the retention hold — the session state above is torn
        // down either way, but the hidden field stays first responder.
        if !preservingKeyboardRetentionHold {
            deactivateKeyboardRetentionImmediately()
        }
        textSynchronizationStore.clear()
    }

    func synchronizeTextState(
        segmentID: UUID,
        text: String,
        selectedRange: NSRange
    ) {
        let state = EditorSynchronizedTextState(
            segmentID: segmentID,
            text: text,
            selectedRange: selectedRange
        )
        textSynchronizationStore.synchronize(state)
    }

    func requestDocumentEndCaretOnNextFocus(for segmentID: UUID, utf16Offset: Int? = nil) {
        pendingDocumentEndFocusSegmentID = segmentID
        pendingFocusCaretUTF16Offset = utf16Offset
        logLifecycle(
            phase: "document_end_caret_requested",
            fields: ["target_segment_id": .string(segmentID.uuidString)],
            flush: true
        )
    }

    @discardableResult
    func applyPendingDocumentEndCaretIfNeeded(
        to textView: SubtitleMultilineUITextView,
        segmentID: UUID
    ) -> Bool {
        guard pendingDocumentEndFocusSegmentID == segmentID else { return false }
        let currentText = textView.text ?? ""
        guard !currentText.isEmpty else {
            logLifecycle(
                phase: "document_end_caret_deferred_empty",
                fields: [
                    "target_segment_id": .string(segmentID.uuidString),
                    "is_first_responder": .bool(textView.isFirstResponder)
                ],
                flush: true
            )
            return false
        }
        pendingDocumentEndFocusSegmentID = nil
        let moved: Bool
        if let offset = pendingFocusCaretUTF16Offset {
            pendingFocusCaretUTF16Offset = nil
            let location = min(max(0, offset), (currentText as NSString).length)
            moved = textView.selectedRange != NSRange(location: location, length: 0)
            textView.selectedRange = NSRange(location: location, length: 0)
        } else {
            moved = textView.moveCursorToDocumentEnd()
        }
        synchronizeTextState(
            segmentID: segmentID,
            text: currentText,
            selectedRange: textView.selectedRange
        )
        logLifecycle(
            phase: "document_end_caret_applied",
            fields: [
                "target_segment_id": .string(segmentID.uuidString),
                "caret_moved": .bool(moved),
                "selection_location": .int(textView.selectedRange.location)
            ],
            flush: true
        )
        return true
    }

    @discardableResult
    func releaseTransientStateForNormalTimelineNavigation(reason: String) -> Bool {
        let _ = logKeyboardLifecycleFunction()
        if isBoundaryDragKeyboardPreservationActive {
            logLifecycle(
                phase: "normal_timeline_navigation_release_skipped_boundary_drag",
                fields: [
                    "reason": .string(reason),
                    "boundary_drag_keyboard_preservation_active": .bool(true),
                    "keyboard_retention_active": .bool(isKeyboardRetentionActive),
                    "will_clear_boundary_preservation": .bool(false)
                ],
                flush: true
            )
            return false
        }

        let hadActiveRegistration = hasAnyActiveTextInputRegistration
        let hadPendingTransfer = pendingSubtitleEditorTransferTargetID != nil
        let hadKeyboardNavigationSource = keyboardNavigationInteractionSourceID != nil
        let hadKeyboardResignShield = keyboardNavigationResignShieldSegmentID != nil
        let hadRetentionInput = keyboardRetentionInputSegmentID != nil
        let hadFocusAcquisitionShield = focusAcquisitionShieldSegmentID != nil
        let hadBoundaryDragKeyboardPreservation = boundaryDragKeyboardPreservationSegmentID != nil
        // Owner (07-18): the edit-exit hold is the residual-keyboard
        // substate — ordinary navigation must leave it alone (only the hide
        // key / new session / HW connect end it).
        let releasesKeyboardRetention =
            isKeyboardRetentionActive && !isEditExitKeyboardRetentionHoldActive
        let hadKeyboardRetention = releasesKeyboardRetention
        let hadTransientState =
            hadActiveRegistration
            || hadPendingTransfer
            || hadKeyboardNavigationSource
            || hadKeyboardResignShield
            || hadRetentionInput
            || hadFocusAcquisitionShield
            || hadBoundaryDragKeyboardPreservation
            || hadKeyboardRetention
        guard hadTransientState else {
            return false
        }

        cancelPendingKeyboardRetentionRelease()
        cancelPendingFocusAcquisitionShieldRelease()
        clearActiveRegistration()
        pendingSubtitleEditorTransferTargetID = nil
        armKeyboardNavigationInteractionSource(nil)
        keyboardNavigationResignShieldSegmentID = nil
        keyboardRetentionInputSegmentID = nil
        clearFocusAcquisitionShield()
        clearResponderReplacementHideShield()
        clearBoundaryDragKeyboardPreservation()
        if releasesKeyboardRetention {
            deactivateKeyboardRetentionImmediately()
        }
        logLifecycle(
            phase: "normal_timeline_navigation_state_released",
            fields: [
                "reason": .string(reason),
                "had_active_registration": .bool(hadActiveRegistration),
                "had_pending_transfer": .bool(hadPendingTransfer),
                "had_keyboard_navigation_source": .bool(hadKeyboardNavigationSource),
                "had_keyboard_resign_shield": .bool(hadKeyboardResignShield),
                "had_retention_input": .bool(hadRetentionInput),
                "had_focus_acquisition_shield": .bool(hadFocusAcquisitionShield),
                "had_boundary_drag_keyboard_preservation": .bool(hadBoundaryDragKeyboardPreservation),
                "had_keyboard_retention": .bool(hadKeyboardRetention)
            ],
            flush: true
        )
        return true
    }

    func clearLifecycleCallbacks() {
        onMoveUp = nil
        onMoveDown = nil
        onKeyboardRetentionTextInput = nil
        onHardwareReturnRequested = nil
        onSoftwareKeyboardDismissRequested = nil
        classifiedResponderKeyboardHideIntent = nil
    }

    /// Runs synchronously inside the responder's `resignFirstResponder()`
    /// override, before that override decides whether to queue a Hide callback.
    /// Internal focus handoffs are rejected here and therefore queue nothing.
    /// A successful classification creates a durable, one-shot intent for the
    /// callback that arrives on the next main-actor turn.
    func classifySoftwareKeyboardDismissFromResponder(
        source: String,
        focusOwnerID: UUID? = nil
    ) -> Bool {
        let _ = logKeyboardLifecycleFunction()
        // Boundary drags hand first-responder ownership to the retention
        // field. Retire the completed-drag shields before that responder's
        // handoff gate runs; otherwise the real keyboard Hide press is rejected
        // as if the drag were still transferring focus. For visible text views,
        // keep the delayed-remount rejection first so a stale outgoing resign
        // can never be promoted to a user action.
        if source == "keyboard_retention_text_field" {
            retireCompletedBoundaryDragPreservationForKeyboardHideIfNeeded(
                source: source
            )
        }
        // A delayed resign from the outgoing UIKit view can arrive after the
        // incoming view has become authoritative.  Consume that exact owner
        // before the stale-owner gate; the incoming owner's real Hide must
        // never be mistaken for the remount callback.
        if rejectInternalResponderReplacementDismissIfNeeded(
            source: source,
            focusOwnerID: focusOwnerID
        ) {
            return false
        }
        // A finished boundary drag deliberately keeps retention alive for a
        // short focus-settle window. If the user presses Hide inside that
        // window, those now-obsolete shields used to reject the intent and the
        // retention responder immediately raised the keyboard again. The
        // pending release task proves the finger is already up; retire only
        // that completed-drag state before classifying the authoritative Hide.
        if source != "keyboard_retention_text_field" {
            retireCompletedBoundaryDragPreservationForKeyboardHideIfNeeded(
                source: source
            )
        }
        if let focusOwnerID,
           !isAuthoritativeSubtitleTextInputFocusOwner(id: focusOwnerID) {
            logLifecycle(
                phase: "software_keyboard_dismiss_classification_rejected_stale_focus_owner",
                fields: [
                    "source": .string(source),
                    "candidate_owner_id": .string(focusOwnerID.uuidString),
                    "authoritative_owner_id": .string(
                        authoritativeTextInputFocusOwnerID?.uuidString ?? ""
                    ),
                    "authoritative_surface": .string(
                        authoritativeTextInputFocusSurface?.rawValue ?? ""
                    )
                ],
                flush: true
            )
            return false
        }
        // Once the incoming view owns the completed handoff, its resign is a
        // real Hide request even while the short acquisition grace still
        // protects the outgoing view.  The owner-specific replacement shield
        // remains armed only for the outgoing UUID and cannot swallow this
        // authoritative responder's user action.
        let isSettledIncomingReplacementOwner =
            focusOwnerID != nil
            && focusOwnerID == authoritativeTextInputFocusOwnerID
            && focusOwnerID != responderReplacementHideShieldOutgoingOwnerID
            && responderReplacementHideShieldOutgoingOwnerID != nil
            && textViewFocusHandoffTargetID == nil
            && !isKeyboardNavigationInteractionActive
            && pendingSubtitleEditorTransferTargetID == nil
        // If a cancelled release raced a same-segment remount, the transfer
        // can temporarily remain while its shield is already gone. With no
        // live shield left, the retention responder's resign is the user's
        // Hide action rather than an internal handoff.
        let isRetentionResponderWithoutLiveHandoffShield =
            source == "keyboard_retention_text_field"
            && pendingSubtitleEditorTransferTargetID != nil
            && effectiveFocusAcquisitionShieldSegmentID == nil
        guard shouldClassifyBlockedResignAsUserKeyboardDismiss
                || isSettledIncomingReplacementOwner
                || isRetentionResponderWithoutLiveHandoffShield else {
            logLifecycle(
                phase: "software_keyboard_dismiss_classification_rejected_internal_handoff",
                fields: ["source": .string(source)],
                flush: true
            )
            return false
        }

        if classifiedResponderKeyboardHideIntent == nil {
            classifiedResponderKeyboardHideIntent = .init(
                id: UUID(),
                source: source
            )
        }
        markExplicitKeyboardHideRequestOrigin(source: source)
        logLifecycle(
            phase: "software_keyboard_dismiss_intent_classified",
            fields: [
                "source": .string(source),
                "intent_id": .string(
                    classifiedResponderKeyboardHideIntent?.id.uuidString ?? ""
                )
            ],
            flush: true
        )
        return true
    }

    private func retireCompletedBoundaryDragPreservationForKeyboardHideIfNeeded(
        source: String
    ) {
        guard boundaryDragKeyboardPreservationSegmentID != nil,
              pendingBoundaryDragKeyboardPreservationReleaseTask != nil else {
            return
        }
        let segmentID = boundaryDragKeyboardPreservationSegmentID
        clearBoundaryDragKeyboardPreservation()
        pendingSubtitleEditorTransferTargetID = nil
        keyboardRetentionInputSegmentID = nil
        armKeyboardNavigationInteractionSource(nil)
        keyboardNavigationResignShieldSegmentID = nil
        clearFocusAcquisitionShield()
        clearResponderReplacementHideShield()
        logLifecycle(
            phase: "completed_boundary_drag_retired_for_keyboard_hide",
            fields: [
                "source": .string(source),
                "segment_id": .string(segmentID?.uuidString ?? "")
            ],
            flush: true
        )
    }

    @discardableResult
    func requestSoftwareKeyboardDismissFromResponder(source: String) -> Bool {
        let _ = logKeyboardLifecycleFunction()
        // Do not re-read responder ownership or focus-transfer shields here.
        // The classification above is the one responder-boundary proof of the
        // Hide key. Deliver it in the same main-actor call so normal mode is
        // published before UIKit finishes the resignation transaction.
        guard let intent = classifiedResponderKeyboardHideIntent else {
            logLifecycle(
                phase: "software_keyboard_dismiss_ignored_without_classified_intent",
                fields: ["source": .string(source)],
                flush: true
            )
            return false
        }
        classifiedResponderKeyboardHideIntent = nil
        logLifecycle(
            phase: "software_keyboard_dismiss_requested_from_responder",
            fields: [
                "source": .string(intent.source),
                "callback_source": .string(source),
                "intent_id": .string(intent.id.uuidString)
            ],
            flush: true
        )
        isDeliveringResponderKeyboardHideIntent = true
        defer { isDeliveringResponderKeyboardHideIntent = false }
        onSoftwareKeyboardDismissRequested?(intent)
        // A classified user action always permits the originating UIKit
        // responder to forward its own resignation, even if its canvas has
        // already disappeared during the same transaction.
        return true
    }

    /// B-6 measurement. Stamp the moment the user's hide press reached the app
    /// so `beginExplicitKeyboardHideRequest` can report
    /// `explicit_hide_request_to_resign_ms` — press → `resignFirstResponder` —
    /// in the next device log.
    ///
    /// The EARLIEST stamp inside one hide wins: the responder path marks the
    /// press, and the view-side handlers mark again a runloop turn later. Two
    /// stamps for one press must measure the press, not the second mark.
    func markExplicitKeyboardHideRequestOrigin(source: String) {
        let now = ProcessInfo.processInfo.systemUptime
        if explicitKeyboardHideRequestOriginUptime > 0,
           now - explicitKeyboardHideRequestOriginUptime
            <= Self.explicitKeyboardHideRequestOriginLifetime {
            return
        }
        explicitKeyboardHideRequestOriginUptime = now
        explicitKeyboardHideRequestOriginSource = source
    }

    /// Milliseconds since the stamped press, or -1 when no fresh press is
    /// attributable (a programmatic or notification-driven hide).
    var explicitKeyboardHideRequestAgeMilliseconds: Int {
        guard explicitKeyboardHideRequestOriginUptime > 0 else { return -1 }
        let elapsed = ProcessInfo.processInfo.systemUptime
            - explicitKeyboardHideRequestOriginUptime
        guard elapsed >= 0,
              elapsed <= Self.explicitKeyboardHideRequestOriginLifetime else {
            return -1
        }
        return Int((elapsed * 1000).rounded())
    }

    private func clearExplicitKeyboardHideRequestOrigin() {
        explicitKeyboardHideRequestOriginUptime = 0
        explicitKeyboardHideRequestOriginSource = nil
    }

    private func clearActiveRegistration() {
        activeTextView = nil
        activeMode = nil
        activeSegmentID = nil
    }

    private func clearSubtitleTextInputFocusOwner() {
        authoritativeTextInputFocusOwnerView = nil
        authoritativeTextInputFocusOwnerID = nil
        authoritativeTextInputFocusSurface = nil
        authoritativeTextInputFocusMode = nil
        authoritativeTextInputFocusSegmentID = nil
    }

    private func shouldPreserveStateForStaleUnregister(segmentID: UUID) -> Bool {
        let transitionIDs = [
            pendingSubtitleEditorTransferTargetID,
            keyboardNavigationInteractionSourceID,
            keyboardNavigationResignShieldSegmentID,
            keyboardRetentionInputSegmentID,
            focusAcquisitionShieldSegmentID
        ].compactMap { $0 }
        guard !transitionIDs.isEmpty else {
            return false
        }
        return !transitionIDs.contains(segmentID)
    }

    func beginKeyboardNavigationInteraction(from segmentID: UUID?) {
        let _ = logKeyboardLifecycleFunction()
        guard !isExplicitKeyboardHideLatched else {
            logLifecycle(
                phase: "keyboard_navigation_interaction_suppressed_explicit_hide_latch",
                flush: true
            )
            return
        }
        armKeyboardNavigationInteractionSource(segmentID ?? activeSegmentID)
        guard keyboardNavigationInteractionSourceID != nil else {
            logLifecycle(phase: "keyboard_navigation_interaction_ignored_no_source", flush: true)
            return
        }
        lastKeyboardPreservingTouchSegmentID = keyboardNavigationInteractionSourceID
        lastKeyboardPreservingTouchUptime = ProcessInfo.processInfo.systemUptime
        activateKeyboardRetention()
        logLifecycle(
            phase: "keyboard_navigation_interaction_began",
            fields: [
                "source_segment_id": .string(keyboardNavigationInteractionSourceID?.uuidString ?? "")
            ]
        )
    }

    func endKeyboardNavigationInteraction(preserveRetention: Bool = false) {
        let _ = logKeyboardLifecycleFunction()
        armKeyboardNavigationInteractionSource(nil)
        guard pendingSubtitleEditorTransferTargetID == nil else {
            return
        }
        if preserveRetention {
            if focusAcquisitionShieldSegmentID == nil {
                keyboardNavigationResignShieldSegmentID = nil
            }
            activateKeyboardRetention()
            logLifecycle(
                phase: "keyboard_navigation_interaction_ended_preserved",
                fields: ["preserve_retention": .bool(true)],
                flush: true
            )
            return
        }
        scheduleKeyboardRetentionReleaseIfNeeded()
        logLifecycle(
            phase: "keyboard_navigation_interaction_ended",
            fields: ["preserve_retention": .bool(false)]
        )
    }

    func beginBoundaryDragKeyboardPreservation(
        segmentID: UUID,
        edge: String,
        behavior: String
    ) {
        let _ = logKeyboardLifecycleFunction()
        let previousSegmentID = boundaryDragKeyboardPreservationSegmentID
        let previousSequence = boundaryDragKeyboardPreservationSequence
        let hadPendingReleaseTask = pendingBoundaryDragKeyboardPreservationReleaseTask != nil
        cancelPendingBoundaryDragKeyboardPreservationRelease()
        boundaryDragKeyboardPreservationSequence += 1
        boundaryDragKeyboardPreservationSegmentID = segmentID
        boundaryDragKeyboardPreservationEdge = edge
        boundaryDragKeyboardPreservationBehavior = behavior
        boundaryDragKeyboardPreservationStartedUptime = ProcessInfo.processInfo.systemUptime
        lastKeyboardPreservingTouchSegmentID = segmentID
        lastKeyboardPreservingTouchUptime = ProcessInfo.processInfo.systemUptime
        activateKeyboardRetention()
        logLifecycle(
            phase: "boundary_drag_keyboard_preservation_began",
            fields: [
                "segment_id": .string(segmentID.uuidString),
                "boundary_edge": .string(edge),
                "boundary_behavior": .string(behavior),
                "boundary_preservation_sequence": .int(boundaryDragKeyboardPreservationSequence),
                "previous_boundary_preservation_sequence": .int(previousSequence),
                "previous_boundary_segment_id": .string(previousSegmentID?.uuidString ?? ""),
                "replaced_existing_boundary_preservation": .bool(previousSegmentID != nil),
                "cancelled_pending_boundary_release_before_begin": .bool(hadPendingReleaseTask)
            ],
            flush: true
        )
    }

    func endBoundaryDragKeyboardPreservation(segmentID: UUID?) {
        let _ = logKeyboardLifecycleFunction()
        guard let activeSegmentID = boundaryDragKeyboardPreservationSegmentID else {
            logLifecycle(
                phase: "boundary_drag_keyboard_preservation_end_ignored",
                fields: [
                    "segment_id": .string(segmentID?.uuidString ?? "")
                ],
                flush: true
            )
            return
        }
        lastKeyboardPreservingTouchSegmentID = activeSegmentID
        lastKeyboardPreservingTouchUptime = ProcessInfo.processInfo.systemUptime
        boundaryDragKeyboardPreservationReleaseSequence += 1
        let releaseSequence = boundaryDragKeyboardPreservationReleaseSequence
        let preservationSequence = boundaryDragKeyboardPreservationSequence
        let scheduledUptime = ProcessInfo.processInfo.systemUptime
        logLifecycle(
            phase: "boundary_drag_keyboard_preservation_end_scheduled",
            fields: [
                "segment_id": .string(segmentID?.uuidString ?? ""),
                "active_boundary_segment_id": .string(activeSegmentID.uuidString),
                "active_retention_segment_id": .string(activeSegmentID.uuidString),
                "boundary_preservation_sequence": .int(preservationSequence),
                "boundary_release_sequence": .int(releaseSequence),
                "retention_release_scheduled": .bool(true),
                "retention_release_status": .string("scheduled"),
                "release_delay_ms": .int(Int(Self.boundaryDragKeyboardPreservationReleaseDelayNanoseconds / 1_000_000)),
                "elapsed_since_boundary_begin_ms": .int(
                    Int((scheduledUptime - boundaryDragKeyboardPreservationStartedUptime) * 1000)
                )
            ],
            flush: true
        )
        cancelPendingBoundaryDragKeyboardPreservationRelease()
        pendingBoundaryDragKeyboardPreservationReleaseTask = Task { @MainActor [weak self] in
            do {
                try await Task.sleep(nanoseconds: Self.boundaryDragKeyboardPreservationReleaseDelayNanoseconds)
            } catch {
                guard let self else {
                    return
                }
                self.logLifecycle(
                    phase: "boundary_drag_keyboard_preservation_release_skipped",
                    fields: [
                        "skip_reason": .string("cancelled"),
                        "scheduled_boundary_segment_id": .string(activeSegmentID.uuidString),
                        "current_boundary_segment_id": .string(
                            self.boundaryDragKeyboardPreservationSegmentID?.uuidString ?? ""
                        ),
                        "boundary_preservation_sequence": .int(preservationSequence),
                        "current_boundary_preservation_sequence": .int(
                            self.boundaryDragKeyboardPreservationSequence
                        ),
                        "boundary_release_sequence": .int(releaseSequence),
                        "retention_release_status": .string("skipped"),
                        "task_cancelled": .bool(true)
                    ],
                    flush: true
                )
                return
            }
            guard let self else {
                return
            }
            guard !Task.isCancelled else {
                self.logLifecycle(
                    phase: "boundary_drag_keyboard_preservation_release_skipped",
                    fields: [
                        "skip_reason": .string("cancelled"),
                        "scheduled_boundary_segment_id": .string(activeSegmentID.uuidString),
                        "current_boundary_segment_id": .string(
                            self.boundaryDragKeyboardPreservationSegmentID?.uuidString ?? ""
                        ),
                        "boundary_preservation_sequence": .int(preservationSequence),
                        "current_boundary_preservation_sequence": .int(
                            self.boundaryDragKeyboardPreservationSequence
                        ),
                        "boundary_release_sequence": .int(releaseSequence),
                        "retention_release_status": .string("skipped"),
                        "task_cancelled": .bool(true)
                    ],
                    flush: true
                )
                return
            }
            let taskWasCancelled = Task.isCancelled
            let currentSegmentID = self.boundaryDragKeyboardPreservationSegmentID
            let matchesActiveSegment = currentSegmentID == activeSegmentID
            let matchesPreservationSequence =
                self.boundaryDragKeyboardPreservationSequence == preservationSequence
            let elapsedSinceScheduleMS = Int((ProcessInfo.processInfo.systemUptime - scheduledUptime) * 1000)
            self.logLifecycle(
                phase: "boundary_drag_keyboard_preservation_release_attempt",
                fields: [
                    "scheduled_boundary_segment_id": .string(activeSegmentID.uuidString),
                    "current_boundary_segment_id": .string(currentSegmentID?.uuidString ?? ""),
                    "boundary_preservation_sequence": .int(preservationSequence),
                    "current_boundary_preservation_sequence": .int(self.boundaryDragKeyboardPreservationSequence),
                    "boundary_release_sequence": .int(releaseSequence),
                    "retention_release_status": .string("fired"),
                    "task_cancelled": .bool(taskWasCancelled),
                    "matches_active_segment": .bool(matchesActiveSegment),
                    "matches_preservation_sequence": .bool(matchesPreservationSequence),
                    "elapsed_since_schedule_ms": .int(elapsedSinceScheduleMS)
                ],
                flush: true
            )
            guard matchesActiveSegment else {
                self.logLifecycle(
                    phase: "boundary_drag_keyboard_preservation_release_skipped",
                    fields: [
                        "skip_reason": .string("segment_mismatch"),
                        "scheduled_boundary_segment_id": .string(activeSegmentID.uuidString),
                        "current_boundary_segment_id": .string(currentSegmentID?.uuidString ?? ""),
                        "boundary_release_sequence": .int(releaseSequence),
                        "retention_release_status": .string("skipped"),
                        "task_cancelled": .bool(taskWasCancelled)
                    ],
                    flush: true
                )
                return
            }
            guard matchesPreservationSequence else {
                self.logLifecycle(
                    phase: "boundary_drag_keyboard_preservation_release_skipped",
                    fields: [
                        "skip_reason": .string("sequence_mismatch"),
                        "scheduled_boundary_segment_id": .string(activeSegmentID.uuidString),
                        "current_boundary_segment_id": .string(currentSegmentID?.uuidString ?? ""),
                        "boundary_preservation_sequence": .int(preservationSequence),
                        "current_boundary_preservation_sequence": .int(
                            self.boundaryDragKeyboardPreservationSequence
                        ),
                        "boundary_release_sequence": .int(releaseSequence),
                        "retention_release_status": .string("skipped"),
                        "task_cancelled": .bool(taskWasCancelled)
                    ],
                    flush: true
                )
                return
            }
            self.clearBoundaryDragKeyboardPreservation()
            self.scheduleKeyboardRetentionReleaseIfNeeded()
            self.pendingBoundaryDragKeyboardPreservationReleaseTask = nil
            self.logLifecycle(
                phase: "boundary_drag_keyboard_preservation_release_completed",
                fields: [
                    "active_boundary_segment_id": .string(activeSegmentID.uuidString),
                    "active_retention_segment_id": .string(activeSegmentID.uuidString),
                    "boundary_preservation_sequence": .int(preservationSequence),
                    "boundary_release_sequence": .int(releaseSequence),
                    "retention_release_status": .string("completed"),
                    "task_cancelled": .bool(taskWasCancelled),
                    "matches_preservation_sequence": .bool(matchesPreservationSequence)
                ],
                flush: true
            )
        }
    }

    func prepareSubtitleEditorTransfer(to segmentID: UUID, preserveKeyboard: Bool = true) {
        let _ = logKeyboardLifecycleFunction()
        let replacesLiveResponder = hasAnyActiveTextInputRegistration
            || authoritativeTextInputFocusOwnerID != nil
            || isKeyboardRetentionActive
        if preserveKeyboard, replacesLiveResponder {
            armResponderReplacementHideShield(for: segmentID)
        }
        subtitleTextInputFocusTargetID = segmentID
        cancelPendingFocusAcquisitionShieldRelease()
        keyboardRetentionInputSegmentID = nil
        pendingSubtitleEditorTransferTargetID = segmentID
        if preserveKeyboard {
            markRecentKeyboardPreservingTarget(segmentID)
        }
        armFocusAcquisitionShield(for: segmentID)
        if preserveKeyboard {
            activateKeyboardRetention()
            // Owner keyboard-flicker fix: claim the hidden retention field
            // SYNCHRONOUSLY (while the source row is still first responder), the
            // same as beginFastVerticalNavigation. Otherwise the source resigns
            // this runloop turn while the retention field's async claim lands on
            // the next turn — leaving one empty-responder turn that posts
            // keyboardWillHide and produces the disappear-then-reappear flicker.
            prepareKeyboardRetentionForViewReplacement()
        }
        logLifecycle(
            phase: "focus_transfer_prepared",
            fields: [
                "target_segment_id": .string(segmentID.uuidString),
                "preserve_keyboard": .bool(preserveKeyboard)
            ],
            flush: true
        )
    }

    func beginFastVerticalNavigation(to segmentID: UUID, from sourceSegmentID: UUID? = nil) {
        let _ = logKeyboardLifecycleFunction()
        guard !suppressesUnsolicitedSoftwareKeyboardRaise else {
            logLifecycle(
                phase: "fast_vertical_navigation_suppressed_explicit_hide_latch",
                fields: ["target_segment_id": .string(segmentID.uuidString)],
                flush: true
            )
            return
        }
        if sourceSegmentID != nil
            || activeSegmentID != nil
            || authoritativeTextInputFocusOwnerID != nil
            || isKeyboardRetentionActive {
            armResponderReplacementHideShield(for: segmentID)
        }
        subtitleTextInputFocusTargetID = segmentID
        cancelPendingFocusAcquisitionShieldRelease()
        pendingSubtitleEditorTransferTargetID = nil
        keyboardRetentionInputSegmentID = nil
        keyboardNavigationResignShieldSegmentID = sourceSegmentID ?? activeSegmentID
        armKeyboardNavigationInteractionSource(segmentID)
        armFocusAcquisitionShield(for: segmentID)
        activateKeyboardRetention()
        prepareKeyboardRetentionForViewReplacement()
        logLifecycle(
            phase: "fast_vertical_navigation_began",
            fields: [
                "target_segment_id": .string(segmentID.uuidString),
                "source_segment_id": .string((sourceSegmentID ?? activeSegmentID)?.uuidString ?? "")
            ],
            flush: true
        )
    }

    func prepareFastNavigationFocusAcquisition(to segmentID: UUID) {
        let _ = logKeyboardLifecycleFunction()
        guard !shouldSuppressRefocusAfterExplicitHide(for: segmentID) else {
            logLifecycle(
                phase: "suppressed_focus_acquisition_for_explicit_hide",
                fields: ["target_segment_id": .string(segmentID.uuidString)],
                flush: true
            )
            return
        }
        if hasAnyActiveTextInputRegistration
            || authoritativeTextInputFocusOwnerID != nil
            || isKeyboardRetentionActive {
            armResponderReplacementHideShield(for: segmentID)
        }
        subtitleTextInputFocusTargetID = segmentID
        if isBoundaryDragKeyboardPreservationActive {
            markRecentKeyboardPreservingTarget(segmentID)
            activateKeyboardRetention()
            logLifecycle(
                phase: "suppressed_focus_acquisition_for_boundary_drag",
                fields: ["target_segment_id": .string(segmentID.uuidString)],
                flush: true
            )
            return
        }
        cancelPendingFocusAcquisitionShieldRelease()
        pendingSubtitleEditorTransferTargetID = nil
        keyboardRetentionInputSegmentID = nil
        markRecentKeyboardPreservingTarget(segmentID)
        armFocusAcquisitionShield(for: segmentID)
        activateKeyboardRetention()
        logLifecycle(
            phase: "fast_focus_acquisition_prepared",
            fields: ["target_segment_id": .string(segmentID.uuidString)],
            flush: true
        )
    }

    func prepareSyntheticLateSameSegmentBlurState(for segmentID: UUID) {
        let _ = logKeyboardLifecycleFunction()
        armResponderReplacementHideShield(for: segmentID)
        clearActiveRegistration()
        pendingSubtitleEditorTransferTargetID = nil
        armKeyboardNavigationInteractionSource(nil)
        keyboardNavigationResignShieldSegmentID = nil
        keyboardRetentionInputSegmentID = nil
        clearFocusAcquisitionShield()
        deactivateKeyboardRetentionImmediately()
        markRecentKeyboardPreservingTarget(segmentID)
        logLifecycle(
            phase: "synthetic_same_segment_blur_state_prepared",
            fields: ["segment_id": .string(segmentID.uuidString)],
            flush: true
        )
    }

    func shouldPrepareSubtitleEditorFocusAcquisition(
        currentEditingSegmentID: UUID?,
        targetSegmentID: UUID,
        hasActiveTargetRegistration: Bool
    ) -> Bool {
        let _ = logKeyboardLifecycleFunction()
        if let currentEditingSegmentID {
            if currentEditingSegmentID != targetSegmentID {
                return true
            }
            if hasActiveTargetRegistration {
                return false
            }
        }
        return pendingSubtitleEditorTransferTargetID != targetSegmentID
    }

    func completeSubtitleEditorTransferIfNeeded(focusedSegmentID: UUID) {
        let _ = logKeyboardLifecycleFunction()
        // B-5: run BEFORE the match guard. A shield left pointing at the
        // outgoing row is exactly the case this guard rejects, so releasing it
        // below the guard would leave it with no clearer at all.
        retireStaleFocusAcquisitionShieldIfNeeded(
            focusedSegmentID: focusedSegmentID,
            reason: "focus_transfer_completed"
        )
        guard pendingSubtitleEditorTransferTargetID == focusedSegmentID
            || focusAcquisitionShieldSegmentID == focusedSegmentID else {
            return
        }
        pendingSubtitleEditorTransferTargetID = nil
        keyboardNavigationResignShieldSegmentID = nil
        if keyboardRetentionInputSegmentID == focusedSegmentID {
            keyboardRetentionInputSegmentID = nil
        }
        scheduleFocusAcquisitionShieldReleaseIfNeeded(for: focusedSegmentID)
        endKeyboardNavigationInteraction()
        logLifecycle(
            phase: "focus_transfer_completed",
            fields: [
                "focused_segment_id": .string(focusedSegmentID.uuidString)
            ],
            flush: true
        )
    }

    func cancelPendingSubtitleEditorTransfer(preservingKeyboardFor segmentID: UUID? = nil) {
        let _ = logKeyboardLifecycleFunction()
        pendingSubtitleEditorTransferTargetID = nil
        keyboardRetentionInputSegmentID = nil
        cancelPendingFocusAcquisitionShieldRelease()
        if let segmentID {
            armKeyboardNavigationInteractionSource(nil)
            keyboardNavigationResignShieldSegmentID = segmentID
            armFocusAcquisitionShield(for: segmentID)
            activateKeyboardRetention()
            logLifecycle(
                phase: "focus_transfer_cancelled_preserved",
                fields: [
                    "preserved_segment_id": .string(segmentID.uuidString)
                ],
                flush: true
            )
            return
        }
        keyboardNavigationResignShieldSegmentID = nil
        clearFocusAcquisitionShield()
        endKeyboardNavigationInteraction()
        logLifecycle(phase: "focus_transfer_cancelled", flush: true)
    }

    func armKeyboardRetentionInput(for segmentID: UUID) {
        let _ = logKeyboardLifecycleFunction()
        keyboardRetentionInputSegmentID = segmentID
        activateKeyboardRetention()
        logLifecycle(
            phase: "keyboard_retention_input_armed",
            fields: ["segment_id": .string(segmentID.uuidString)],
            flush: true
        )
    }

    func keepKeyboardRetentionActive() {
        let _ = logKeyboardLifecycleFunction()
        let wasActive = isKeyboardRetentionActive
        let hadPendingRelease = pendingKeyboardRetentionReleaseTask != nil
        let wasEditExitHold = isEditExitKeyboardRetentionHoldActive
        activateKeyboardRetention()
        guard !wasActive || hadPendingRelease || wasEditExitHold else {
            return
        }
        logLifecycle(phase: "keyboard_retention_kept_active")
    }

    /// After pencil entry publishes its logical edit session, it asks the
    /// stable hidden responder to raise the software keyboard before SwiftUI
    /// can reconcile the editing branch. The visible text view then takes over
    /// the same responder session after its cached frame is mounted, avoiding a
    /// blank/edit-layout-first transition without leaking focus from a rejected
    /// entry.
    @discardableResult
    func prewarmSoftwareKeyboardForEditingEntry(to segmentID: UUID) -> Bool {
        let _ = logKeyboardLifecycleFunction()
        guard !suppressesUnsolicitedSoftwareKeyboardRaise else { return false }
        subtitleTextInputFocusTargetID = segmentID
        keyboardRetentionInputSegmentID = nil
        activateKeyboardRetention()
        let claimed = keyboardRetentionTextField?.isFirstResponder == true
        logLifecycle(
            phase: "editing_entry_keyboard_prewarmed",
            fields: [
                "target_segment_id": .string(segmentID.uuidString),
                "first_responder_claimed": .bool(claimed)
            ],
            flush: true
        )
        return claimed
    }

    func handleKeyboardRetentionHardwareCommand(_ command: SubtitleHardwareTextCommand) {
        guard isKeyboardRetentionActive else { return }
        switch command {
        case .commitAndExitEditing:
            onHardwareReturnRequested?()
        case .commitAndInsertSoftBreak:
            // A gap has no subtitle text to break. Never seed a new subtitle
            // from a Return chord or edit an outgoing transfer's stale view.
            guard keyboardRetentionInputSegmentID == nil,
                  activeSegmentID == subtitleTextInputFocusTargetID,
                  let activeTextView else { return }
            activeTextView.handleShiftReturnKeyCommand()
        case .undo, .redo:
            break
        }
    }

    func handleKeyboardRetentionTextInput(_ text: String) {
        guard let segmentID = keyboardRetentionInputSegmentID,
              !text.isEmpty else {
            return
        }
        logLifecycle(
            phase: "keyboard_retention_text_input",
            fields: [
                "segment_id": .string(segmentID.uuidString),
                "text_length": .int(text.count)
            ],
            flush: true
        )
        onKeyboardRetentionTextInput?(segmentID, text)
    }

    func shouldPreserveKeyboardDuringSubtitleEditorTransfer(from segmentID: UUID) -> Bool {
        let _ = logKeyboardLifecycleFunction()
        if let pendingSubtitleEditorTransferTargetID {
            return pendingSubtitleEditorTransferTargetID != segmentID
        }
        return activeKeyboardNavigationInteractionSourceID() == segmentID
            || keyboardNavigationResignShieldSegmentID == segmentID
    }

    func keyboardNavigationCurrentSegmentID(fallback: UUID?) -> UUID? {
        pendingSubtitleEditorTransferTargetID
            ?? keyboardNavigationInteractionSourceID
            ?? keyboardRetentionInputSegmentID
            ?? fallback
            ?? activeSegmentID
    }

    /// Syncs the navigation TARGET for a text-editing entry.
    ///
    /// This used to arm `keyboardNavigationInteractionSourceID`. That is an
    /// *interaction* claim, and an interaction is owned by
    /// `beginKeyboardNavigationInteraction` / `beginFastVerticalNavigation`,
    /// each paired with a release. Armed from here it had none: a same-segment
    /// re-entry takes the `skipped_same_target` branch in
    /// `prepareTextEditingTransferIfNeeded`, so no transfer is pending and
    /// `completeSubtitleEditorTransferIfNeeded` early-returns forever. The latch
    /// then made `shouldBlockKeyboardResignDuringNavigation` true, so
    /// `resignFirstResponder()` returned false until an unrelated second touch
    /// reached `endKeyboardNavigationInteraction` — the owner's "one extra touch
    /// before the keyboard hides".
    ///
    /// The arm was doing double duty: it was also the token that kept the
    /// keyboard alive when SwiftUI replaced the row's UITextView during a
    /// same-segment re-entry (via `shouldPreserveKeyboardDuringSubtitleEditorTransfer`).
    /// `markRecentKeyboardPreservingTarget` carries that half — it feeds the
    /// preservation ladder in `unregisterTextView` / `unregisterDismantledTextView`
    /// but NOT the resign block, and it expires on its own clock.
    func syncNavigationTargetForEditingEntry(
        to segmentID: UUID,
        isGap: Bool,
        mode: KeyboardNavigationOverlayMode? = nil
    ) {
        let _ = logKeyboardLifecycleFunction()
        subtitleTextInputFocusTargetID = segmentID
        subtitleTextInputFocusTargetMode = mode
        if let mode,
           let currentOwnerMode = authoritativeTextInputFocusMode,
           currentOwnerMode != mode {
            let replacedOwnerID = authoritativeTextInputFocusOwnerID
            let replacedSurface = authoritativeTextInputFocusSurface
            clearSubtitleTextInputFocusOwner()
            logLifecycle(
                phase: "text_input_focus_owner_cleared_for_target_mode",
                fields: [
                    "focus_target_mode": .string("\(mode)"),
                    "replaced_owner_id": .string(replacedOwnerID?.uuidString ?? ""),
                    "replaced_surface": .string(replacedSurface?.rawValue ?? "")
                ],
                flush: true
            )
        }
        pendingSubtitleEditorTransferTargetID = nil
        // B-6: the second gate where "a different row is now editing" is proven.
        // This is the exact step that stranded the shield in the field
        // sequence (log 20260729-001210): a late dismantle re-armed the shield
        // for the OUTGOING row, then this entry cleared the pending transfer
        // and left the shield with no clearer but its 2s expiry.
        // `completeSubtitleEditorTransferIfNeeded` cannot help there — the
        // incoming row had already begun editing before the shield was armed.
        retireStaleFocusAcquisitionShieldIfNeeded(
            focusedSegmentID: segmentID,
            reason: "editing_entry_synced"
        )
        markRecentKeyboardPreservingTarget(segmentID)
        if isGap {
            keyboardRetentionInputSegmentID = segmentID
        } else if keyboardRetentionInputSegmentID != segmentID {
            keyboardRetentionInputSegmentID = nil
        }
        logLifecycle(
            phase: "navigation_target_synced_for_editing_entry",
            fields: [
                "segment_id": .string(segmentID.uuidString),
                "is_gap": .bool(isGap),
                "target_mode": .string(mode.map { "\($0)" } ?? "")
            ],
            flush: true
        )
    }

    /// The max-age applies to the latch term ONLY. The resign shield is armed on
    /// the SOURCE row of a transfer — the row UIKit asks to resign — and is
    /// released by focus arrival on the target, so ageing it would drop the
    /// <</>> source shield mid-transfer.
    /// True only while `beginEditExitKeyboardRetentionHold` is handing the
    /// first responder to the hidden field — the resign shield exists to keep
    /// the keyboard alive DURING navigation, and blocking this hand-off made
    /// the shield defeat the very keyboard it protects (device log 07-18:
    /// `first_responder_claimed=false` → system hide → hold killed).
    private var isPerformingEditExitRetentionClaim = false
    /// A terminal user hide must be able to resign the live text view even
    /// when a navigation shield was armed one run-loop turn earlier. Keep this
    /// separate from the retention hand-off above: retention preserves the
    /// keyboard, explicit hide is the only path that must tear it down.
    private var isPerformingExplicitKeyboardHideResign = false

    /// Runs the one UIKit responder transaction that replaces a subtitle text
    /// view. The token is deliberately scoped to the synchronous
    /// `becomeFirstResponder()` call, so it cannot strand a keyboard-preserving
    /// latch or suppress a later, genuine hide-key request.
    @discardableResult
    func performTextViewFocusHandoff(
        to segmentID: UUID,
        _ claimFocus: () -> Bool
    ) -> Bool {
        let previousTargetID = textViewFocusHandoffTargetID
        textViewFocusHandoffTargetID = segmentID
        defer { textViewFocusHandoffTargetID = previousTargetID }
        return claimFocus()
    }

    func shouldBlockKeyboardResignDuringNavigation(
        for segmentID: UUID,
        keepsPersistentSoftwareKeyboardSession: Bool = false
    ) -> Bool {
        let _ = logKeyboardLifecycleFunction()
        guard !isPerformingEditExitRetentionClaim,
              !isPerformingExplicitKeyboardHideResign,
              textViewFocusHandoffTargetID == nil else {
            return false
        }
        if keepsPersistentSoftwareKeyboardSession {
            // A same-session row/view replacement must be allowed to transfer
            // first responder. Every unrelated resign remains blocked until
            // beginExplicitKeyboardHideRequest opens the terminal exit path.
            return pendingSubtitleEditorTransferTargetID == nil
        }
        return pendingSubtitleEditorTransferTargetID == nil
            && (
                activeKeyboardNavigationInteractionSourceID() == segmentID
                || keyboardNavigationResignShieldSegmentID == segmentID
            )
    }

    /// A blocked resign is a user keyboard-dismiss request only after every
    /// row-to-row navigation/focus handoff has settled. UIKit also asks the
    /// outgoing subtitle view to resign while `<<` / `>>` replaces that row;
    /// classifying that internal handoff as user intent exits edit mode.
    ///
    /// B-6: the focus-acquisition term is read through
    /// `isBlockingFocusAcquisitionForUserKeyboardHideClassification`, so a
    /// settled shield cannot make the user wait out a two-second clock before
    /// the hide key is even recognised. The other two terms are unchanged.
    var shouldClassifyBlockedResignAsUserKeyboardDismiss: Bool {
        textViewFocusHandoffTargetID == nil
            && !isKeyboardNavigationInteractionActive
            && pendingSubtitleEditorTransferTargetID == nil
            && !isBlockingFocusAcquisitionForUserKeyboardHideClassification
    }

    func hasActiveTextInputRegistration(
        mode: KeyboardNavigationOverlayMode,
        segmentID: UUID
    ) -> Bool {
        activeMode == mode && activeSegmentID == segmentID && activeTextView != nil
    }

    var hasAnyActiveTextInputRegistration: Bool {
        activeMode != nil && activeSegmentID != nil && activeTextView != nil
    }

    var hasFocusedTextInputRegistration: Bool {
        activeTextView?.isFirstResponder == true
    }

    func ownsFocusedTextInput(_ textView: SubtitleMultilineUITextView) -> Bool {
        activeTextView === textView && activeSegmentID != nil && textView.isFirstResponder
    }

    var activeTextViewIsFirstResponderForDiagnostics: Bool {
        activeTextView?.isFirstResponder == true
    }

    var activeTextViewIsWindowAttachedForDiagnostics: Bool {
        activeTextView?.window != nil
    }

    #if DEBUG
    func runBetaDeviceTestShiftArrowSelectionSequence()
        -> BetaDeviceTestShiftArrowSelectionEvidence {
        guard let activeTextView,
              activeTextView.isFirstResponder else {
            return .unavailable
        }
        return activeTextView.runBetaDeviceTestShiftArrowSelectionSequence()
    }
    #endif

    var keyboardRetentionTextFieldIsFirstResponderForDiagnostics: Bool {
        keyboardRetentionTextField?.isFirstResponder == true
    }

    var keyboardRetentionTextFieldIsWindowAttachedForDiagnostics: Bool {
        keyboardRetentionTextField?.window != nil
    }

    var boundaryDragKeyboardPreservationElapsedMillisecondsForDiagnostics: Int {
        guard isBoundaryDragKeyboardPreservationActive,
              boundaryDragKeyboardPreservationStartedUptime > 0 else {
            return -1
        }
        let elapsed = ProcessInfo.processInfo.systemUptime - boundaryDragKeyboardPreservationStartedUptime
        return max(0, Int((elapsed * 1000).rounded()))
    }

    var shouldPreserveFocusTransitionState: Bool {
        guard !isExplicitKeyboardHideLatched else { return false }
        return pendingSubtitleEditorTransferTargetID != nil
            || keyboardNavigationInteractionSourceID != nil
            || keyboardNavigationResignShieldSegmentID != nil
            || keyboardRetentionInputSegmentID != nil
            || focusAcquisitionShieldSegmentID != nil
            || isKeyboardRetentionActive
            || hasAnyActiveTextInputRegistration
    }

    var shouldRouteSpecialNavigationToTextEditing: Bool {
        guard !isExplicitKeyboardHideLatched else { return false }
        // Owner (07-18): the edit-exit hold is residual-keyboard PLAYBACK,
        // not an editing route — counting it here re-lit editing chrome,
        // re-routed the play button, and let the keyboard-navigation
        // interaction destroy the hold it was standing on (review B1/B4).
        let sessionRetention = isKeyboardRetentionActive
            && !isEditExitKeyboardRetentionHoldActive
        return pendingSubtitleEditorTransferTargetID != nil
            || keyboardNavigationInteractionSourceID != nil
            || keyboardNavigationResignShieldSegmentID != nil
            || keyboardRetentionInputSegmentID != nil
            || focusAcquisitionShieldSegmentID != nil
            || sessionRetention
            || hasAnyActiveTextInputRegistration
    }

    var hasPendingSubtitleEditorFocusAcquisition: Bool {
        focusAcquisitionShieldSegmentID != nil
    }

    var hasPendingExplicitKeyboardHide: Bool {
        guard pendingExplicitKeyboardHideSegmentID != nil else {
            return false
        }
        return (ProcessInfo.processInfo.systemUptime - pendingExplicitKeyboardHideUptime)
            <= Self.explicitKeyboardHideIntentLifetime
    }

    /// The transient request is consumed once UIKit finishes hiding, while the
    /// latch remains until a deliberate text-edit entry. Focus/retention code
    /// must consult this broader value so delayed callbacks cannot reopen the
    /// keyboard after a successful hide.
    var isExplicitKeyboardHideSuppressionActive: Bool {
        isExplicitKeyboardHideLatched || hasPendingExplicitKeyboardHide
    }

    var isSettledFocusedSegmentForKeyboardHide: Bool {
        guard hasFocusedTextInputRegistration,
              let activeSegmentID else {
            return false
        }
        // B-5: an expired shield must not keep a settled, focused segment
        // looking un-settled forever — that is the state that disables the
        // explicit keyboard-hide button.
        if let shieldSegmentID = effectiveFocusAcquisitionShieldSegmentID {
            return shieldSegmentID == activeSegmentID
        }
        return true
    }

    var isBlockingFocusAcquisitionForKeyboardHide: Bool {
        if isBoundaryDragKeyboardPreservationActive {
            return true
        }
        guard !isSettledFocusedSegmentForKeyboardHide else {
            return false
        }
        if pendingSubtitleEditorTransferTargetID != nil {
            return true
        }
        guard effectiveFocusAcquisitionShieldSegmentID != nil else {
            return false
        }
        return !isLoneFocusAcquisitionShieldSettledOnRetentionResponderForKeyboardHide
    }

    private var isLoneFocusAcquisitionShieldSettledOnRetentionResponderForKeyboardHide: Bool {
        pendingSubtitleEditorTransferTargetID == nil
            && activeKeyboardNavigationInteractionSourceID() == nil
            && keyboardNavigationResignShieldSegmentID == nil
            && keyboardRetentionInputSegmentID == nil
            && isKeyboardRetentionActive
            && keyboardRetentionTextField?.isFirstResponder == true
    }

    var isKeyboardNavigationInteractionActive: Bool {
        activeKeyboardNavigationInteractionSourceID() != nil
    }

    var isBoundaryDragKeyboardPreservationActive: Bool {
        boundaryDragKeyboardPreservationSegmentID != nil
    }

    func beginExplicitKeyboardHideRequest(for segmentID: UUID?) {
        let _ = logKeyboardLifecycleFunction()
        armExplicitKeyboardHideLatch()
        // Owner 668: the clocked halves above cover the delayed callbacks; this
        // one covers the session, which outlives every clock.
        withholdsSoftwareKeyboardForEditingSession = true
        pendingExplicitKeyboardHideSegmentID = segmentID ?? activeSegmentID
        pendingExplicitKeyboardHideUptime = ProcessInfo.processInfo.systemUptime
        let activeTextViewBeforeHide = activeTextView
        let responderWillForwardCurrentHide = isDeliveringResponderKeyboardHideIntent
        let activeTextViewWasFirstResponder =
            activeTextViewBeforeHide?.isFirstResponder == true
        let wasBlockingFocusAcquisition = isBlockingFocusAcquisitionForKeyboardHide
        let wasSettledFocusedSegment = isSettledFocusedSegmentForKeyboardHide
        let wasBlockingUserHideClassification =
            isBlockingFocusAcquisitionForUserKeyboardHideClassification
        let hideRequestSource = explicitKeyboardHideRequestOriginSource ?? ""
        let hideRequestToResignMilliseconds = explicitKeyboardHideRequestAgeMilliseconds
        let focusAcquisitionShieldAgeAtHideMilliseconds =
            Int((focusAcquisitionShieldAge * 1000).rounded())
        cancelPendingKeyboardRetentionRelease()
        cancelPendingBoundaryDragKeyboardPreservationRelease()
        cancelPendingFocusAcquisitionShieldRelease()
        pendingSubtitleEditorTransferTargetID = nil
        armKeyboardNavigationInteractionSource(nil)
        keyboardRetentionInputSegmentID = nil
        lastKeyboardPreservingTouchSegmentID = nil
        lastKeyboardPreservingTouchUptime = 0
        clearBoundaryDragKeyboardPreservation()
        // The jump window was the one preservation NOT cleared on an explicit
        // hide (its touch/drag siblings are) — the asymmetry behind the
        // swallowed hide button.
        clearBoundaryJumpKeyboardPreservation()
        keyboardNavigationResignShieldSegmentID = nil
        clearFocusAcquisitionShield()
        clearResponderReplacementHideShield()
        deactivateKeyboardRetentionImmediately()
        // Do this while `activeTextView` is still registered. `clear()` runs
        // during the subsequent mode transition; clearing the weak pointer
        // first left UIKit's text view as first responder with no owner able
        // to resign it (pencil exit: normal chrome + keyboard still visible).
        let activeTextViewResignResult: Bool
        if responderWillForwardCurrentHide {
            // The user-originating override is still on the stack. Calling
            // `resignFirstResponder()` here would recursively enter that same
            // override, delay the state publication, and occasionally make the
            // keyboard rebuild before normal mode is visible. The responder
            // forwards `super.resignFirstResponder()` immediately after this
            // function returns.
            activeTextViewResignResult = false
            logLifecycle(
                phase: "explicit_keyboard_hide_resign_owned_by_originating_responder",
                fields: [
                    "segment_id": .string(
                        pendingExplicitKeyboardHideSegmentID?.uuidString ?? ""
                    )
                ],
                flush: true
            )
        } else {
            isPerformingExplicitKeyboardHideResign = true
            activeTextViewResignResult =
                activeTextViewBeforeHide?.resignFirstResponder() ?? false
            isPerformingExplicitKeyboardHideResign = false
        }
        logLifecycle(
            phase: "explicit_keyboard_hide_queued",
            fields: [
                "segment_id": .string(pendingExplicitKeyboardHideSegmentID?.uuidString ?? ""),
                "blocking_focus_acquisition_for_keyboard_hide": .bool(wasBlockingFocusAcquisition),
                "settled_focus_segment_for_keyboard_hide": .bool(wasSettledFocusedSegment),
                // B-6: the owner-visible latency. Press → the resign above.
                // -1 means no user press was attributable to this hide.
                "explicit_hide_request_to_resign_ms": .int(hideRequestToResignMilliseconds),
                "explicit_hide_request_source": .string(hideRequestSource),
                "blocking_focus_acquisition_for_user_hide_classification": .bool(
                    wasBlockingUserHideClassification
                ),
                "focus_acquisition_shield_age_at_hide_ms": .int(
                    focusAcquisitionShieldAgeAtHideMilliseconds
                ),
                "active_text_view_was_first_responder": .bool(activeTextViewWasFirstResponder),
                "active_text_view_resign_result": .bool(activeTextViewResignResult),
                "active_text_view_resign_owned_by_originating_responder": .bool(
                    responderWillForwardCurrentHide
                ),
                "active_text_view_is_first_responder_after_resign": .bool(
                    activeTextViewBeforeHide?.isFirstResponder == true
                )
            ],
            flush: true
        )
        clearExplicitKeyboardHideRequestOrigin()
    }

    func shouldSuppressRefocusAfterExplicitHide(for segmentID: UUID) -> Bool {
        let _ = logKeyboardLifecycleFunction()
        // Owner 668: a rebuilt text view is not a request from the user. While
        // the session withholds the keyboard, no segment may refocus itself,
        // however many times SwiftUI re-creates the view.
        if withholdsSoftwareKeyboardForEditingSession { return true }
        guard isExplicitKeyboardHideSuppressionActive else {
            return false
        }
        if isExplicitKeyboardHideLatched { return true }
        guard let pendingExplicitKeyboardHideSegmentID else {
            return true
        }
        return pendingExplicitKeyboardHideSegmentID == segmentID
            || activeSegmentID == segmentID
    }

    @discardableResult
    func consumeExplicitKeyboardHideIfReady(focusedSegmentID: UUID? = nil) -> Bool {
        let _ = logKeyboardLifecycleFunction()
        guard hasPendingExplicitKeyboardHide else {
            clearExplicitKeyboardHideRequest()
            return false
        }
        if let focusedSegmentID,
           let pendingExplicitKeyboardHideSegmentID,
           focusedSegmentID != pendingExplicitKeyboardHideSegmentID {
            return false
        }
        logLifecycle(
            phase: "explicit_keyboard_hide_consumed_after_transition",
            fields: [
                "focused_segment_id": .string(focusedSegmentID?.uuidString ?? ""),
                "segment_id": .string(pendingExplicitKeyboardHideSegmentID?.uuidString ?? "")
            ],
            flush: true
        )
        clearExplicitKeyboardHideRequest()
        return true
    }

    func clearExplicitKeyboardHideRequest() {
        let _ = logKeyboardLifecycleFunction()
        pendingExplicitKeyboardHideSegmentID = nil
        pendingExplicitKeyboardHideUptime = 0
    }

    /// A deliberate row / segment tap that asks for a caret. Upstream of every
    /// gate `withholdsSoftwareKeyboardForEditingSession` closes, so it is a
    /// reachable clearer rather than one sitting below its own blocker.
    func noteUserRequestedTextEditingEntry(source: String) {
        let _ = logKeyboardLifecycleFunction()
        guard withholdsSoftwareKeyboardForEditingSession else { return }
        withholdsSoftwareKeyboardForEditingSession = false
        logLifecycle(
            phase: "software_keyboard_withhold_released_for_user_entry",
            fields: ["software_keyboard_withhold_release_source": .string(source)],
            flush: true
        )
    }

    func resumeTextEditingAfterExplicitKeyboardHide() {
        let _ = logKeyboardLifecycleFunction()
        // The withhold is released by the same deliberate entry that releases
        // the latch — and released even when the latch has already expired,
        // which is exactly the window the withhold exists to cover.
        noteUserRequestedTextEditingEntry(source: "resume_text_editing")
        guard isExplicitKeyboardHideLatchArmed else { return }
        let age = explicitKeyboardHideLatchAge
        disarmExplicitKeyboardHideLatch()
        clearExplicitKeyboardHideRequest()
        logLifecycle(
            phase: "explicit_keyboard_hide_latch_cleared_for_direct_edit",
            fields: ["explicit_keyboard_hide_latch_age_ms": .int(Int((age * 1000).rounded()))],
            flush: true
        )
    }

    private func armExplicitKeyboardHideLatch() {
        isExplicitKeyboardHideLatchArmed = true
        explicitKeyboardHideLatchUptime = ProcessInfo.processInfo.systemUptime
    }

    private func disarmExplicitKeyboardHideLatch() {
        isExplicitKeyboardHideLatchArmed = false
        explicitKeyboardHideLatchUptime = 0
    }

    /// A physical keyboard reconnect starts a new responder lifetime. Explicit
    /// hide belongs to the disconnected lifetime and must not suppress the
    /// first F2/text-focus request after reconnect.
    func recoverFromHardwareKeyboardReconnect() {
        let _ = logKeyboardLifecycleFunction()
        let hadExplicitKeyboardHide = isExplicitKeyboardHideSuppressionActive
        disarmExplicitKeyboardHideLatch()
        clearExplicitKeyboardHideRequest()
        if hadExplicitKeyboardHide {
            logLifecycle(
                phase: "explicit_keyboard_hide_cleared_hardware_reconnect",
                flush: true
            )
        }
    }

    /// Restores UIKit's normal software-keyboard input view after an input
    /// device was proven to be only a connection candidate.  This is kept in
    /// the responder owner rather than deferred to a SwiftUI environment pass:
    /// a pointer can arrive while the visible subtitle view is already first
    /// responder, and the user must not need a second tap or drag before the
    /// full system keyboard is eligible to appear.
    ///
    /// An explicit Hide remains authoritative.  Pointer connection is never a
    /// reason to re-raise a keyboard the user deliberately dismissed.
    func restoreSystemSoftwareKeyboardInputViewsAfterNonTypingDeviceConnection() {
        let _ = logKeyboardLifecycleFunction()
        guard !suppressesUnsolicitedSoftwareKeyboardRaise else {
            logLifecycle(
                phase: "software_keyboard_restore_blocked_explicit_hide",
                flush: true
            )
            return
        }

        let textViewWasFirstResponder = activeTextView?.isFirstResponder == true
        let retentionFieldWasFirstResponder =
            keyboardRetentionTextField?.isFirstResponder == true

        activeTextView?.restoreSystemSoftwareKeyboardInputView()
        keyboardRetentionTextField?.restoreSystemSoftwareKeyboardInputView()
        logLifecycle(
            phase: "system_software_keyboard_input_views_restored_non_typing_device",
            fields: [
                "active_text_view_was_first_responder": .bool(textViewWasFirstResponder),
                "retention_text_field_was_first_responder": .bool(retentionFieldWasFirstResponder)
            ],
            flush: true
        )
    }

    func hadRecentKeyboardPreservingTouch(
        for segmentID: UUID,
        maximumAge: TimeInterval = 0.35
    ) -> Bool {
        let _ = logKeyboardLifecycleFunction()
        guard lastKeyboardPreservingTouchSegmentID == segmentID else {
            return false
        }
        return (ProcessInfo.processInfo.systemUptime - lastKeyboardPreservingTouchUptime) <= maximumAge
    }

    func hasRecentKeyboardPreservingTouch(
        maximumAge: TimeInterval = 0.35
    ) -> Bool {
        let _ = logKeyboardLifecycleFunction()
        return lastKeyboardPreservingTouchSegmentID != nil
            && (ProcessInfo.processInfo.systemUptime - lastKeyboardPreservingTouchUptime) <= maximumAge
    }

    /// Owner (07-18, v353 device log): a manual subtitle-list scroll that pushes
    /// the focused row out of the materialized viewport window dismantles its
    /// `UITextView`. The panel notes each manual-scroll movement here so the
    /// dismantle keeps the keyboard via the retention responder (row
    /// virtualization/retention owner, contract item 11) and the trailing
    /// will-hide is not misread as an explicit user hide (contract item 7).
    func noteSubtitleListScrollActivity() {
        let _ = logKeyboardLifecycleFunction()
        guard !isExplicitKeyboardHideSuppressionActive else { return }
        lastSubtitleListScrollUptime = ProcessInfo.processInfo.systemUptime
    }

    /// Grace window for the subtitle-list-scroll retention shield. Sized like the
    /// other transient-hide shields (0.4s) so it absorbs the virtualization-driven
    /// will-hide during and just after a manual scroll, while a settled user hide
    /// press still dismisses the keyboard and exits editing.
    nonisolated static let subtitleListScrollRetentionMaximumAge: TimeInterval = 0.4

    func hasRecentSubtitleListScroll(
        maximumAge: TimeInterval = EditorTextInputNavigationController.subtitleListScrollRetentionMaximumAge
    ) -> Bool {
        let _ = logKeyboardLifecycleFunction()
        return lastSubtitleListScrollUptime > 0
            && (ProcessInfo.processInfo.systemUptime - lastSubtitleListScrollUptime) <= maximumAge
    }

    /// Mark that a `<<` / `>>` boundary jump just moved the editing target so the
    /// keyboard-will-hide handler keeps the keyboard for a short grace window even
    /// after the shorter-lived focus/retention shields have expired.
    func noteBoundaryJumpKeyboardPreservation() {
        let _ = logKeyboardLifecycleFunction()
        guard !isExplicitKeyboardHideSuppressionActive else { return }
        lastBoundaryJumpKeyboardPreservationUptime = ProcessInfo.processInfo.systemUptime
    }

    /// Shield age for a user hide after a <</>> jump. 1.5s swallowed the very
    /// next hide press for a second and a half after every jump (owner bug,
    /// 2026-07-17): the window's job is only to absorb the OS's trailing
    /// transient will-hide around the jump's refocus (settle debounce is
    /// 150ms), so 0.4s covers it while a settled user press dismisses.
    static let boundaryJumpUserHideShieldMaximumAge: TimeInterval = 0.4

    /// Shield age for a user hide after a keyboard-preserving touch — the twin of
    /// `boundaryJumpUserHideShieldMaximumAge`, sized to match it for the same
    /// reason. Was three bare `0.8` literals at the call sites, which swallowed
    /// the hide press for most of a second after any preserving touch. The
    /// window's only job is to absorb the OS's trailing transient will-hide
    /// around the touch's refocus, so 0.4s covers it while a settled user press
    /// still dismisses on the first press.
    static let preservingTouchUserHideShieldMaximumAge: TimeInterval = 0.4

    func clearBoundaryJumpKeyboardPreservation() {
        let _ = logKeyboardLifecycleFunction()
        lastBoundaryJumpKeyboardPreservationUptime = 0
    }

    func hasRecentBoundaryJumpKeyboardPreservation(maximumAge: TimeInterval) -> Bool {
        let _ = logKeyboardLifecycleFunction()
        return lastBoundaryJumpKeyboardPreservationUptime > 0
            && (ProcessInfo.processInfo.systemUptime - lastBoundaryJumpKeyboardPreservationUptime) <= maximumAge
    }

    /// ipad-boundary-jump-input-throttle (owner: "일정 숫자 이하로 빠르게 들어온
    /// 값은 무시해"): accept a `<<` / `>>` boundary jump only when at least
    /// `minimumInterval` has passed since the last accepted one, so a rapid burst
    /// is thinned to spaced jumps instead of queueing every press. Returns true when
    /// the jump should be accepted (and stamps the time); false to ignore it.
    func acceptBoundaryJumpInputIfNotThrottled(minimumInterval: TimeInterval) -> Bool {
        let now = ProcessInfo.processInfo.systemUptime
        if lastBoundaryJumpInputUptime > 0, now - lastBoundaryJumpInputUptime < minimumInterval {
            return false
        }
        lastBoundaryJumpInputUptime = now
        return true
    }

    private func markRecentKeyboardPreservingTarget(_ segmentID: UUID) {
        lastKeyboardPreservingTouchSegmentID = segmentID
        lastKeyboardPreservingTouchUptime = ProcessInfo.processInfo.systemUptime
    }

    /// The single writer for the interaction latch. `beginKeyboardNavigationInteraction`
    /// and `beginFastVerticalNavigation` both route here so the age stamp can never
    /// diverge from the field — `beginFastVerticalNavigation` used to assign the
    /// field directly, which under the max-age would make its latch born-expired
    /// and silently drop the <</>> timeline resign shield.
    private func armKeyboardNavigationInteractionSource(_ segmentID: UUID?) {
        keyboardNavigationInteractionSourceID = segmentID
        keyboardNavigationInteractionArmedUptime = segmentID == nil
            ? 0
            : ProcessInfo.processInfo.systemUptime
    }

    /// The latch as the keyboard-HOLDING predicates should see it: nil once it has
    /// outlived any legitimate handoff. `keyboardNavigationInteractionSourceID`
    /// stays raw for diagnostics, navigation targeting and stale-unregister
    /// bookkeeping. `maximumAge` is injectable so expiry is testable without
    /// sleeping, mirroring `hasRecentBoundaryJumpKeyboardPreservation(maximumAge:)`.
    func activeKeyboardNavigationInteractionSourceID(
        maximumAge: TimeInterval = EditorTextInputNavigationController.keyboardNavigationInteractionLatchMaximumAge
    ) -> UUID? {
        let _ = logKeyboardLifecycleFunction()
        guard let keyboardNavigationInteractionSourceID,
              keyboardNavigationInteractionArmedUptime > 0,
              (ProcessInfo.processInfo.systemUptime - keyboardNavigationInteractionArmedUptime) <= maximumAge else {
            return nil
        }
        return keyboardNavigationInteractionSourceID
    }

    func shouldIgnoreFocusLossDuringSubtitleEditorAcquisition(for segmentID: UUID) -> Bool {
        let _ = logKeyboardLifecycleFunction()
        return focusAcquisitionShieldSegmentID == segmentID
            || textViewFocusHandoffTargetID == segmentID
    }

    func isFastNavigationFocusTarget(_ segmentID: UUID) -> Bool {
        pendingSubtitleEditorTransferTargetID == nil
            && focusAcquisitionShieldSegmentID == segmentID
            && isKeyboardRetentionActive
    }

    @discardableResult
    func moveCursorLeft() -> Bool {
        applySpecialCursorMove(direction: "left") { $0.moveCursorLeft() }
    }

    @discardableResult
    func moveCursorRight() -> Bool {
        applySpecialCursorMove(direction: "right") { $0.moveCursorRight() }
    }

    enum HardwareEditingCaretBoundaryOutcome: Equatable {
        case movedWithinCurrentText
        case alreadyAtBoundary
        case unavailable
    }

    @discardableResult
    func moveHardwareEditingCaretToBoundaryOutcome(towardEnd: Bool) -> HardwareEditingCaretBoundaryOutcome {
        guard let textView = activeTextView,
              let segmentID = activeSegmentID,
              keyboardNavigationCurrentSegmentID(fallback: segmentID) == segmentID,
              textView.isFirstResponder,
              textView.isEditable,
              !isExplicitKeyboardHideSuppressionActive else { return .unavailable }
        let beforeRange = textView.selectedRange
        let hadMarkedText = textView.markedTextRange != nil
        let consumed = textView.handleHardwareVerticalArrow(
            keyCode: towardEnd ? .keyboardDownArrow : .keyboardUpArrow,
            allowsAdjacentRowNavigation: false
        )
        guard consumed else { return .unavailable }
        synchronizeTextState(
            segmentID: segmentID,
            text: textView.text ?? "",
            selectedRange: textView.selectedRange
        )
        return (hadMarkedText || textView.selectedRange != beforeRange)
            ? .movedWithinCurrentText
            : .alreadyAtBoundary
    }

    @discardableResult
    func moveHardwareEditingCaretToBoundary(towardEnd: Bool) -> Bool {
        moveHardwareEditingCaretToBoundaryOutcome(towardEnd: towardEnd) != .unavailable
    }

    func handleKeyboardRetentionVerticalArrow(towardEnd: Bool) {
        guard isKeyboardRetentionActive,
              !isExplicitKeyboardHideSuppressionActive else { return }
        if towardEnd {
            onMoveDown?()
        } else {
            onMoveUp?()
        }
    }

    /// Owner report: the special widget's `←` / `→` (one-character caret move)
    /// buttons do nothing. The wire from the button to here is intact
    /// (`TrackpadSpecialTouchAreaView` → `onCursorLeft` →
    /// `EditorCanvasView.moveKeyboardNavigationLeft` → this), so the two
    /// remaining candidates are (a) no registered text view to move the caret
    /// in and (b) a move that lands but is not published, leaving the caret to
    /// snap back on the next representable update.
    ///
    /// (b) is closed here: `moveCursorLeft` / `moveCursorRight` on the text
    /// view were the only caret movers in this file that did not publish the
    /// new selection — `moveCursorToDocumentStart` / `moveCursorToDocumentEnd`
    /// and the hardware selection commands all do. Publishing keeps
    /// `textSynchronizationStore` (and therefore `mirroredCaretRange` and the
    /// non-first-responder render) in step with the caret.
    ///
    /// (a) is made readable in the next device log instead of guessed at.
    private func applySpecialCursorMove(
        direction: String,
        _ move: (SubtitleMultilineUITextView) -> Bool
    ) -> Bool {
        let _ = logKeyboardLifecycleFunction()
        guard let activeTextView else {
            logLifecycle(
                phase: "special_cursor_move_without_active_text_view",
                fields: [
                    "cursor_direction": .string(direction),
                    "has_active_registration": .bool(hasAnyActiveTextInputRegistration),
                    "active_segment_id": .string(activeSegmentID?.uuidString ?? "")
                ],
                flush: true
            )
            return false
        }
        let moved = move(activeTextView)
        if moved, let activeSegmentID {
            synchronizeTextState(
                segmentID: activeSegmentID,
                text: activeTextView.text ?? "",
                selectedRange: activeTextView.selectedRange
            )
        }
        logLifecycle(
            phase: "special_cursor_move_applied",
            fields: [
                "cursor_direction": .string(direction),
                "cursor_moved": .bool(moved),
                "cursor_selection_location": .int(activeTextView.selectedRange.location),
                "text_view_is_first_responder": .bool(activeTextView.isFirstResponder)
            ],
            flush: !moved
        )
        return moved
    }

    @discardableResult
    func performSoftwareKeyboardAction(
        _ action: SubtitleSoftwareKeyboardAction,
        for segmentID: UUID
    ) -> Bool {
        guard activeSegmentID == segmentID,
              let textView = activeTextView,
              textView.isFirstResponder,
              textView.isEditable,
              !isExplicitKeyboardHideSuppressionActive else {
            return false
        }
        let applied: Bool
        switch action {
        case .backspace:
            textView.deleteBackward()
            applied = true
        case .cursorLeft:
            applied = textView.moveCursorLeft()
        case .lineBreak:
            // This is a software-keyboard edit, not a hardware Return event
            // or the software Return delegate's subtitle-split command.
            applied = textView.insertSoftBreakAtSelection()
        case .cursorRight:
            applied = textView.moveCursorRight()
        case .space:
            textView.insertText(" ")
            applied = true
        }
        // Deletion at the start can merge rows and transfer focus. Do not
        // publish the outgoing row over the newly registered target.
        if applied, activeSegmentID == segmentID, activeTextView === textView {
            synchronizeTextState(
                segmentID: segmentID,
                text: textView.text ?? "",
                selectedRange: textView.selectedRange
            )
        }
        return applied
    }

    /// `KAO1125A01`: insert a picked snippet (a kaomoji) at the caret of the
    /// subtitle being edited, replacing any selection, as one typing edit.
    /// Same guards as the toolbar actions; the text view keeps first responder.
    ///
    /// `KAOSRC1208`: `range` is the search word typed for the picker; the
    /// snippet replaces it, so it lands where the caret was before the search.
    @discardableResult
    func insertSoftwareKeyboardSnippet(
        _ snippet: String,
        for segmentID: UUID,
        replacing range: NSRange? = nil
    ) -> Bool {
        guard !snippet.isEmpty,
              activeSegmentID == segmentID,
              let textView = activeTextView,
              textView.isFirstResponder,
              textView.isEditable,
              !isExplicitKeyboardHideSuppressionActive else {
            return false
        }
        if let range {
            guard Self.isValid(range, in: textView.text ?? "") else { return false }
            if textView.markedTextRange != nil { textView.unmarkText() }
            textView.selectedRange = range
        }
        textView.insertText(snippet)
        if activeSegmentID == segmentID, activeTextView === textView {
            synchronizeTextState(
                segmentID: segmentID,
                text: textView.text ?? "",
                selectedRange: textView.selectedRange
            )
        }
        return true
    }

    /// `KAOCLR1208`: take the word typed to search the picker out of the
    /// subtitle again, as one typing edit, leaving the caret where the word
    /// began. Same guards as a pick; a syllable still being composed is
    /// committed first so the whole word goes.
    @discardableResult
    func removeSoftwareKeyboardTypedSearch(_ range: NSRange, for segmentID: UUID) -> Bool {
        guard range.length > 0,
              activeSegmentID == segmentID,
              let textView = activeTextView,
              textView.isFirstResponder,
              textView.isEditable,
              !isExplicitKeyboardHideSuppressionActive,
              Self.isValid(range, in: textView.text ?? "") else {
            return false
        }
        if textView.markedTextRange != nil { textView.unmarkText() }
        textView.selectedRange = range
        textView.deleteBackward()
        if activeSegmentID == segmentID, activeTextView === textView {
            synchronizeTextState(
                segmentID: segmentID,
                text: textView.text ?? "",
                selectedRange: textView.selectedRange
            )
        }
        return true
    }

    /// `FEAT-030`: insert a text art on its own lines. Refused when the caption
    /// would exceed the line limit.
    @discardableResult
    func insertSoftwareKeyboardArt(
        _ lines: [String],
        for segmentID: UUID,
        replacing range: NSRange? = nil
    ) -> Bool {
        guard activeSegmentID == segmentID,
              let textView = activeTextView,
              range.map({ Self.isValid($0, in: textView.text ?? "") }) ?? true,
              let snippet = FeaturePhoneArtPolicy.insertionSnippet(
                lines, into: textView.text ?? "", selection: range ?? textView.selectedRange
              ) else {
            return false
        }
        return insertSoftwareKeyboardSnippet(snippet, for: segmentID, replacing: range)
    }

    /// `KAOSRC1208`: the text and caret of the subtitle being typed, which the
    /// picker reads to find the search word typed since it opened.
    func softwareKeyboardSnippetContext(for segmentID: UUID) -> (text: String, selection: NSRange)? {
        guard activeSegmentID == segmentID,
              let textView = activeTextView,
              textView.isFirstResponder else { return nil }
        return (textView.text ?? "", textView.selectedRange)
    }

    private static func isValid(_ range: NSRange, in text: String) -> Bool {
        let length = (text as NSString).length
        return range.location >= 0 && range.length >= 0
            && range.location <= length && range.length <= length - range.location
    }

    @discardableResult
    func deleteBackward() -> Bool {
        guard let activeTextView else { return false }
        activeTextView.deleteBackward()
        return true
    }

    @discardableResult
    func insertSpace() -> Bool {
        guard let activeTextView else { return false }
        activeTextView.insertText(" ")
        return true
    }

    func activeTextDraft(for segmentID: UUID) -> String? {
        guard activeSegmentID == segmentID,
              let activeTextView else {
            return nil
        }
        return activeTextView.text
    }

    func registerKeyboardRetentionTextField(_ textField: KeyboardRetentionUITextField) {
        let _ = logKeyboardLifecycleFunction()
        keyboardRetentionTextFieldRegistrations.removeAll {
            $0.field == nil || $0.field === textField
        }
        keyboardRetentionTextFieldRegistrations.append(
            WeakKeyboardRetentionTextField(field: textField)
        )
    }

    private func activateKeyboardRetention() {
        let _ = logKeyboardLifecycleFunction()
        guard !suppressesUnsolicitedSoftwareKeyboardRaise else { return }
        let wasActive = isKeyboardRetentionActive
        cancelPendingKeyboardRetentionRelease()
        // IMPORTANT!! Timeline navigation calls this on every input frame.
        // Re-publishing the same `true` value invalidates the entire observed
        // editor even though keyboard ownership did not change.
        if !wasActive {
            isKeyboardRetentionActive = true
        }
        // A session-driven transfer owns retention again — the post-exit hold
        // semantics end here.
        isEditExitKeyboardRetentionHoldActive = false
        if !wasActive {
            logLifecycle(phase: "keyboard_retention_activated", flush: true)
        }
        guard !hasFocusedTextInputRegistration else {
            return
        }
        guard keyboardRetentionTextField?.isFirstResponder != true else {
            return
        }
        let claimed = claimKeyboardRetentionResponder()
        logLifecycle(
            phase: "keyboard_retention_first_responder_claimed",
            fields: ["first_responder_claimed": .bool(claimed)],
            flush: true
        )
    }

    /// Owner (07-18, KEYBOARD_INPUT_SCENES.md): an internal-keyboard edit
    /// exit keeps the soft keyboard up — the hidden retention field claims
    /// first responder while the session's text view is still focused, and
    /// holds it until the system hide key or the next pencil entry takes
    /// over. Unlike transfer retention this hold has NO auto-release timer;
    /// call before the session teardown resigns the text view.
    /// True while the retention field holds the keyboard AFTER an edit-exit
    /// (KEYBOARD_INPUT_SCENES.md residual-keyboard substate). Ordinary
    /// navigation must not tear this hold down — only the hide key, a new
    /// editing session, or a hardware-keyboard connect ends it.
    private(set) var isEditExitKeyboardRetentionHoldActive = false

    /// Returns whether the hidden field actually holds first responder —
    /// callers fall back to a full-release exit when the claim fails, so the
    /// user never sees a keyboard that LOOKS held but dies on the next
    /// system hide.
    @discardableResult
    func beginEditExitKeyboardRetentionHold() -> Bool {
        let _ = logKeyboardLifecycleFunction()
        guard !suppressesUnsolicitedSoftwareKeyboardRaise else { return false }
        cancelPendingKeyboardRetentionRelease()
        let wasActive = isKeyboardRetentionActive
        isKeyboardRetentionActive = true
        isEditExitKeyboardRetentionHoldActive = true
        guard keyboardRetentionTextField?.window != nil else {
            logLifecycle(
                phase: "keyboard_retention_edit_exit_hold",
                fields: ["first_responder_claimed": .bool(false), "was_active": .bool(wasActive)],
                flush: true
            )
            isEditExitKeyboardRetentionHoldActive = false
            return false
        }
        if keyboardRetentionTextField?.isFirstResponder == true {
            logLifecycle(phase: "keyboard_retention_edit_exit_hold", flush: true)
            return true
        }
        // The hand-off resigns the editing text view; its resign shield must
        // stand down for exactly this transfer.
        isPerformingEditExitRetentionClaim = true
        let claimed = claimKeyboardRetentionResponder()
        isPerformingEditExitRetentionClaim = false
        logLifecycle(
            phase: "keyboard_retention_edit_exit_hold",
            fields: [
                "first_responder_claimed": .bool(claimed),
                "was_active": .bool(wasActive)
            ],
            flush: true
        )
        if !claimed {
            isEditExitKeyboardRetentionHoldActive = false
        }
        return claimed
    }

    /// The system hide key was pressed while only the residual hold kept
    /// the keyboard up (no session): end the hold so the keyboard stays
    /// down instead of resurrecting on the next play/pause press.
    func endEditExitKeyboardRetentionHoldForUserHide() {
        let _ = logKeyboardLifecycleFunction()
        guard isEditExitKeyboardRetentionHoldActive else { return }
        deactivateKeyboardRetentionImmediately()
        logLifecycle(phase: "keyboard_retention_edit_exit_hold_ended_user_hide", flush: true)
    }

    /// A hardware keyboard just became active: the soft-keyboard hold has
    /// nothing to hold any more, and leaving the hidden field as first
    /// responder would starve the global shortcut responder (Space/F2 dead).
    func endEditExitKeyboardRetentionHoldForHardwareKeyboard() {
        let _ = logKeyboardLifecycleFunction()
        guard isEditExitKeyboardRetentionHoldActive else { return }
        deactivateKeyboardRetentionImmediately()
        logLifecycle(phase: "keyboard_retention_edit_exit_hold_ended_hardware", flush: true)
    }

    /// Hands responder ownership to the stable hidden field immediately before
    /// a navigation action replaces the active UITextView. Generic touch-down
    /// must not call this because left/right caret buttons keep the same view.
    func prepareKeyboardRetentionForViewReplacement() {
        let _ = logKeyboardLifecycleFunction()
        guard !suppressesUnsolicitedSoftwareKeyboardRaise,
              activeTextView?.isFirstResponder == true,
              keyboardRetentionTextField?.window != nil,
              keyboardRetentionTextField?.isFirstResponder != true else {
            return
        }
        let claimed = claimKeyboardRetentionResponder()
        logLifecycle(
            phase: "keyboard_retention_vertical_transfer_claimed",
            fields: ["first_responder_claimed": .bool(claimed)],
            flush: true
        )
    }

    private func scheduleKeyboardRetentionReleaseIfNeeded() {
        let _ = logKeyboardLifecycleFunction()
        guard isKeyboardRetentionActive else { return }
        cancelPendingKeyboardRetentionRelease()
        logLifecycle(phase: "keyboard_retention_release_scheduled")
        pendingKeyboardRetentionReleaseTask = Task { @MainActor [weak self] in
            do {
                try await Task.sleep(
                    nanoseconds: Self.keyboardRetentionReleaseDelayNanoseconds
                )
            } catch {
                self?.logLifecycle(
                    phase: "keyboard_retention_release_cancelled_during_sleep"
                )
                return
            }
            guard !Task.isCancelled else {
                self?.logLifecycle(
                    phase: "keyboard_retention_release_skipped_cancelled_task"
                )
                return
            }
            guard let self,
                  self.activeKeyboardNavigationInteractionSourceID() == nil,
                  self.pendingSubtitleEditorTransferTargetID == nil,
                  self.keyboardRetentionInputSegmentID == nil,
                  self.boundaryDragKeyboardPreservationSegmentID == nil,
                  !self.isEditExitKeyboardRetentionHoldActive else {
                self?.logLifecycle(
                    phase: "keyboard_retention_release_skipped_active_owner"
                )
                return
            }
            self.logLifecycle(phase: "keyboard_retention_release_firing")
            self.deactivateKeyboardRetentionImmediately()
            self.keyboardNavigationResignShieldSegmentID = nil
            self.pendingKeyboardRetentionReleaseTask = nil
            self.logLifecycle(phase: "keyboard_retention_release_completed", flush: true)
        }
    }

    private func cancelPendingKeyboardRetentionRelease() {
        let _ = logKeyboardLifecycleFunction()
        if pendingKeyboardRetentionReleaseTask != nil {
            logLifecycle(phase: "keyboard_retention_release_cancel_requested")
        }
        pendingKeyboardRetentionReleaseTask?.cancel()
        pendingKeyboardRetentionReleaseTask = nil
    }

    private func cancelPendingBoundaryDragKeyboardPreservationRelease() {
        pendingBoundaryDragKeyboardPreservationReleaseTask?.cancel()
        pendingBoundaryDragKeyboardPreservationReleaseTask = nil
    }

    private func clearBoundaryDragKeyboardPreservation() {
        cancelPendingBoundaryDragKeyboardPreservationRelease()
        boundaryDragKeyboardPreservationSegmentID = nil
        boundaryDragKeyboardPreservationEdge = nil
        boundaryDragKeyboardPreservationBehavior = nil
        boundaryDragKeyboardPreservationStartedUptime = 0
    }

    private func scheduleFocusAcquisitionShieldReleaseIfNeeded(for segmentID: UUID) {
        let _ = logKeyboardLifecycleFunction()
        guard focusAcquisitionShieldSegmentID == segmentID else {
            return
        }
        cancelPendingFocusAcquisitionShieldRelease()
        pendingFocusAcquisitionShieldReleaseTask = Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: Self.focusAcquisitionShieldReleaseDelayNanoseconds)
            guard !Task.isCancelled,
                  let self,
                  self.focusAcquisitionShieldSegmentID == segmentID else {
                return
            }
            self.clearFocusAcquisitionShield()
            self.pendingFocusAcquisitionShieldReleaseTask = nil
        }
    }

    /// Single choke point for arming the shield, so it can never be armed
    /// without a clock (B-5).
    private func armFocusAcquisitionShield(for segmentID: UUID) {
        focusAcquisitionShieldSegmentID = segmentID
        focusAcquisitionShieldArmedUptime = ProcessInfo.processInfo.systemUptime
    }

    private func clearFocusAcquisitionShield() {
        focusAcquisitionShieldSegmentID = nil
        focusAcquisitionShieldArmedUptime = 0
    }

    private func armResponderReplacementHideShield(for segmentID: UUID) {
        guard let outgoingOwnerID = authoritativeTextInputFocusOwnerID else {
            clearResponderReplacementHideShield()
            return
        }
        responderReplacementHideShieldSegmentID =
            authoritativeTextInputFocusSegmentID ?? activeSegmentID ?? segmentID
        responderReplacementHideShieldOutgoingOwnerID = outgoingOwnerID
        responderReplacementHideShieldArmedUptime =
            ProcessInfo.processInfo.systemUptime
        logLifecycle(
            phase: "responder_replacement_hide_shield_armed",
            fields: [
                "segment_id": .string(
                    responderReplacementHideShieldSegmentID?.uuidString ?? ""
                ),
                "target_segment_id": .string(segmentID.uuidString),
                "outgoing_owner_id": .string(outgoingOwnerID.uuidString)
            ],
            flush: true
        )
    }

    private func clearResponderReplacementHideShield() {
        responderReplacementHideShieldSegmentID = nil
        responderReplacementHideShieldOutgoingOwnerID = nil
        responderReplacementHideShieldArmedUptime = 0
    }

    /// Rejects only responder resigns that are attributable to a live UIKit
    /// view replacement. The previous generic settled-focus classifier treated
    /// the delayed resign as the software-keyboard Hide key and published
    /// normal mode even though no user input had occurred.
    private func rejectInternalResponderReplacementDismissIfNeeded(
        source: String,
        focusOwnerID: UUID?
    ) -> Bool {
        // A pending transfer is internal only while its acquisition shield is
        // live. If no replacement arrives before that bounded clock expires,
        // the retention field is the authoritative responder and its next raw
        // resign is the user's software-keyboard Hide action.
        if source == "keyboard_retention_text_field",
           effectiveFocusAcquisitionShieldSegmentID != nil {
            logLifecycle(
                phase: "software_keyboard_dismiss_classification_rejected_retention_handoff",
                fields: ["source": .string(source)],
                flush: true
            )
            return true
        }

        guard source == "subtitle_text_view",
              let shieldSegmentID = responderReplacementHideShieldSegmentID,
              let shieldOutgoingOwnerID =
                  responderReplacementHideShieldOutgoingOwnerID,
              focusOwnerID == shieldOutgoingOwnerID,
              responderReplacementHideShieldArmedUptime > 0 else {
            return false
        }
        let shieldAge = max(
            0,
            ProcessInfo.processInfo.systemUptime
                - responderReplacementHideShieldArmedUptime
        )
        guard shieldAge <= Self.responderReplacementHideShieldMaximumAge else {
            clearResponderReplacementHideShield()
            return false
        }

        clearResponderReplacementHideShield()
        logLifecycle(
            phase: "software_keyboard_dismiss_classification_rejected_delayed_remount_resign",
            fields: [
                "source": .string(source),
                "segment_id": .string(shieldSegmentID.uuidString),
                "candidate_owner_id": .string(shieldOutgoingOwnerID.uuidString),
                "replacement_shield_age_ms": .int(
                    Int((shieldAge * 1000).rounded())
                )
            ],
            flush: true
        )
        return true
    }

    /// B-5 unconditional upstream release, made IMMEDIATE by B-6.
    ///
    /// The shield guards ONE in-flight acquisition. Once a *different* segment
    /// has actually begun editing, that acquisition is over and the shield
    /// names a segment nothing is waiting for.
    ///
    /// B-5 scheduled the matching-case 1.15s release here, which left the
    /// hide key swallowed for that whole window. That delay bought nothing:
    /// the 1.15s exists to absorb late keyboard notifications for the segment
    /// that JUST acquired focus, and this shield names a different segment
    /// which is not acquiring anything. Clearing it on the spot removes the
    /// wait without touching the flicker window the shield exists for.
    ///
    /// The driver guards keep a genuinely live acquisition: if a pending
    /// transfer or a live navigation interaction still points at the shielded
    /// row, the shield stays.
    private func retireStaleFocusAcquisitionShieldIfNeeded(
        focusedSegmentID: UUID,
        reason: String
    ) {
        let _ = logKeyboardLifecycleFunction()
        guard let shieldSegmentID = focusAcquisitionShieldSegmentID,
              shieldSegmentID != focusedSegmentID,
              pendingSubtitleEditorTransferTargetID != shieldSegmentID,
              activeKeyboardNavigationInteractionSourceID() != shieldSegmentID else {
            return
        }
        let shieldAge = focusAcquisitionShieldAge
        cancelPendingFocusAcquisitionShieldRelease()
        clearFocusAcquisitionShield()
        logLifecycle(
            phase: "focus_acquisition_shield_stale_retired_immediately",
            fields: [
                "focus_acquisition_shield_id": .string(shieldSegmentID.uuidString),
                "focused_segment_id": .string(focusedSegmentID.uuidString),
                "focus_acquisition_shield_retire_reason": .string(reason),
                "focus_acquisition_shield_age_ms": .int(
                    Int((shieldAge * 1000).rounded())
                )
            ],
            flush: true
        )
    }

    private func cancelPendingFocusAcquisitionShieldRelease() {
        let _ = logKeyboardLifecycleFunction()
        pendingFocusAcquisitionShieldReleaseTask?.cancel()
        pendingFocusAcquisitionShieldReleaseTask = nil
    }

    /// The controller is the sole owner allowed to summon the software
    /// keyboard through the stable retention field. Callers decide *why* a
    /// transfer is needed and log that reason; this helper performs at most one
    /// UIKit responder claim.
    private func claimKeyboardRetentionResponder() -> Bool {
        let _ = logKeyboardLifecycleFunction()
        guard let keyboardRetentionTextField,
              keyboardRetentionTextField.window != nil else {
            return false
        }
        if keyboardRetentionTextField.isFirstResponder {
            return true
        }
        // Owner 668: the next device log must name WHO put the keyboard back on
        // screen. This is the app's only way to summon it through the retention
        // field, so every raise that is not a text view's own
        // `becomeFirstResponder` is attributed here.
        logLifecycle(
            phase: "software_keyboard_raise_attributed_to_retention_responder",
            flush: true
        )
        return keyboardRetentionTextField.becomeFirstResponder()
    }

    private func deactivateKeyboardRetentionImmediately() {
        let _ = logKeyboardLifecycleFunction()
        cancelPendingKeyboardRetentionRelease()
        isKeyboardRetentionActive = false
        isEditExitKeyboardRetentionHoldActive = false
        guard let keyboardRetentionTextField,
              keyboardRetentionTextField.isFirstResponder else {
            return
        }
        guard !isDeliveringResponderKeyboardHideIntent else {
            // The retention field's user Hide override is still executing.
            // It forwards its own `super.resignFirstResponder()` after the
            // synchronous normal-mode publication, so do not recurse into it.
            logLifecycle(
                phase: "keyboard_retention_deactivation_owned_by_originating_responder",
                flush: true
            )
            return
        }
        let resigned = keyboardRetentionTextField
            .resignFirstResponderForControllerTransition()
        logLifecycle(
            phase: "keyboard_retention_deactivated",
            fields: ["resign_first_responder_result": .bool(resigned)],
            flush: true
        )
    }

    private func logLifecycle(
        phase: String,
        fields additionalFields: [String: AutomationLogValue] = [:],
        flush: Bool = false
    ) {
        let activeTextViewIsFirstResponder = activeTextView?.isFirstResponder == true
        let activeTextViewWindowAttached = activeTextView?.window != nil
        let retentionTextFieldIsFirstResponder = keyboardRetentionTextField?.isFirstResponder == true
        let retentionTextFieldWindowAttached = keyboardRetentionTextField?.window != nil
        let textViewUnregisterContext: String
        if phase.hasPrefix("text_view_") {
            textViewUnregisterContext = [
                "active_text_view_first_responder=\(activeTextViewIsFirstResponder ? 1 : 0)",
                "active_text_view_window=\(activeTextViewWindowAttached ? 1 : 0)",
                "retention_text_field_first_responder=\(retentionTextFieldIsFirstResponder ? 1 : 0)",
                "visible_text_input_available=\(activeTextViewWindowAttached ? 1 : 0)",
                "active_text_input_segment_id=\(activeSegmentID?.uuidString ?? "")",
                "boundary_elapsed_ms=\(boundaryDragKeyboardPreservationElapsedMillisecondsForDiagnostics)"
            ].joined(separator: "|")
        } else {
            textViewUnregisterContext = ""
        }
        var fields: [String: AutomationLogValue] = [
            "trace_schema_version": .int(1),
            "input_kind": .string("text_input_navigation_lifecycle"),
            "screen": .string("editor"),
            "phase": .string(phase),
            "keyboard_lifecycle_id": .string(diagnosticLifecycleID.uuidString),
            "active_mode": .string(activeMode.map { "\($0)" } ?? ""),
            "active_segment_id": .string(activeSegmentID?.uuidString ?? ""),
            "pending_transfer_id": .string(pendingSubtitleEditorTransferTargetID?.uuidString ?? ""),
            "keyboard_navigation_interaction_source_id": .string(keyboardNavigationInteractionSourceID?.uuidString ?? ""),
            "keyboard_resign_shield_id": .string(keyboardNavigationResignShieldSegmentID?.uuidString ?? ""),
            "keyboard_retention_input_id": .string(keyboardRetentionInputSegmentID?.uuidString ?? ""),
            "focus_acquisition_shield_id": .string(focusAcquisitionShieldSegmentID?.uuidString ?? ""),
            // B-5 diagnostics: a shield stuck on a foreign segment is what
            // swallowed the hide key on build 656. Its age and expiry make that
            // state readable in the next device log.
            "focus_acquisition_shield_age_ms": .int(
                Int((focusAcquisitionShieldAge * 1000).rounded())
            ),
            "focus_acquisition_shield_expired": .bool(isFocusAcquisitionShieldExpired),
            // B-6: the shield as the hide classifier sees it. When these two
            // disagree with the raw shield above, the hide key is live while a
            // preservation shield is still standing — the intended state.
            "user_hide_classification_shield_id": .string(
                userKeyboardHideClassificationShieldSegmentID?.uuidString ?? ""
            ),
            "blocking_focus_acquisition_for_user_hide_classification": .bool(
                isBlockingFocusAcquisitionForUserKeyboardHideClassification
            ),
            "should_classify_blocked_resign_as_user_keyboard_dismiss": .bool(
                shouldClassifyBlockedResignAsUserKeyboardDismiss
            ),
            "boundary_drag_keyboard_preservation_id": .string(boundaryDragKeyboardPreservationSegmentID?.uuidString ?? ""),
            "boundary_drag_keyboard_preservation_edge": .string(boundaryDragKeyboardPreservationEdge ?? ""),
            "boundary_drag_keyboard_preservation_behavior": .string(boundaryDragKeyboardPreservationBehavior ?? ""),
            "boundary_drag_keyboard_preservation_active": .bool(isBoundaryDragKeyboardPreservationActive),
            "boundary_preservation_sequence": .int(boundaryDragKeyboardPreservationSequence),
            "boundary_release_sequence": .int(boundaryDragKeyboardPreservationReleaseSequence),
            "boundary_release_task_pending": .bool(pendingBoundaryDragKeyboardPreservationReleaseTask != nil),
            "is_boundary_drag_active": .bool(isBoundaryDragKeyboardPreservationActive),
            "keyboard_preservation_reason": .string(
                isBoundaryDragKeyboardPreservationActive ? "boundary_drag_active" : ""
            ),
            "pending_explicit_keyboard_hide_id": .string(pendingExplicitKeyboardHideSegmentID?.uuidString ?? ""),
            "has_pending_explicit_keyboard_hide": .bool(hasPendingExplicitKeyboardHide),
            // B-4 diagnostics: the latch half was previously invisible in device
            // logs, so a stuck latch could not be distinguished from a stuck
            // suspension. Both the armed flag and its age are now emitted.
            "explicit_keyboard_hide_latched": .bool(isExplicitKeyboardHideLatched),
            "explicit_keyboard_hide_latch_armed": .bool(isExplicitKeyboardHideLatchArmed),
            "explicit_keyboard_hide_latch_age_ms": .int(
                Int((explicitKeyboardHideLatchAge * 1000).rounded())
            ),
            // Owner 668 diagnostics: the clocked latch above and the clock-less
            // session withhold below are the two halves of "the user hid the
            // keyboard". When the latch reads false and this reads true, the
            // hide is older than 5s and only the withhold is still holding the
            // keyboard down — the exact state that used to be unrepresentable
            // and let a rebuilt text view raise it again.
            "software_keyboard_withheld_for_session": .bool(
                withholdsSoftwareKeyboardForEditingSession
            ),
            "suppresses_unsolicited_software_keyboard_raise": .bool(
                suppressesUnsolicitedSoftwareKeyboardRaise
            ),
            "blocking_focus_acquisition_for_keyboard_hide": .bool(isBlockingFocusAcquisitionForKeyboardHide),
            "settled_focus_segment_for_keyboard_hide": .bool(isSettledFocusedSegmentForKeyboardHide),
            "is_keyboard_retention_active": .bool(isKeyboardRetentionActive),
            "is_edit_exit_keyboard_retention_hold_active": .bool(
                isEditExitKeyboardRetentionHoldActive
            ),
            "has_active_text_input_registration": .bool(hasAnyActiveTextInputRegistration),
            "has_focused_text_input_registration": .bool(hasFocusedTextInputRegistration),
            "active_text_view_is_first_responder": .bool(activeTextViewIsFirstResponder),
            "active_text_view_window_attached": .bool(activeTextViewWindowAttached),
            "visible_text_input_available": .bool(activeTextViewWindowAttached),
            "active_text_input_segment_id": .string(activeSegmentID?.uuidString ?? ""),
            "focus_owner_id": .string(
                authoritativeTextInputFocusOwnerID?.uuidString ?? ""
            ),
            "focus_owner_surface": .string(
                authoritativeTextInputFocusSurface?.rawValue ?? ""
            ),
            "focus_owner_mode": .string(
                authoritativeTextInputFocusMode.map { "\($0)" } ?? ""
            ),
            "focus_owner_segment_id": .string(
                authoritativeTextInputFocusSegmentID?.uuidString ?? ""
            ),
            "focus_target_segment_id": .string(
                subtitleTextInputFocusTargetID?.uuidString ?? ""
            ),
            "focus_target_mode": .string(
                subtitleTextInputFocusTargetMode.map { "\($0)" } ?? ""
            ),
            "responder_replacement_hide_shield_id": .string(
                responderReplacementHideShieldSegmentID?.uuidString ?? ""
            ),
            "responder_replacement_hide_shield_outgoing_owner_id": .string(
                responderReplacementHideShieldOutgoingOwnerID?.uuidString ?? ""
            ),
            "responder_replacement_hide_shield_age_ms": .int(
                responderReplacementHideShieldArmedUptime > 0
                    ? Int(
                        max(
                            0,
                            ProcessInfo.processInfo.systemUptime
                                - responderReplacementHideShieldArmedUptime
                        ) * 1000
                    )
                    : -1
            ),
            "keyboard_retention_text_field_is_first_responder": .bool(retentionTextFieldIsFirstResponder),
            "keyboard_retention_text_field_window_attached": .bool(retentionTextFieldWindowAttached),
            "boundary_preservation_elapsed_ms": .int(
                boundaryDragKeyboardPreservationElapsedMillisecondsForDiagnostics
            ),
            "text_view_unregister_context": .string(textViewUnregisterContext)
        ]
        fields.merge(additionalFields, uniquingKeysWith: { _, new in new })
        InteractionDiagnosticsLogger.shared.log(
            "input_text_navigation_lifecycle",
            fields: fields,
            flush: flush
        )
    }

    func logKeyboardResponderLifecycle(
        phase: String,
        fields: [String: AutomationLogValue] = [:],
        flush: Bool = false
    ) {
        logLifecycle(phase: phase, fields: fields, flush: flush)
    }
}

extension EditorTextSynchronizationStore {
    /// Key paths of every `@Published` property, built at launch by
    /// `PublishedKeyPathPrewarm` (generated, REL1116ALL).
    static func publishedKeyPathsForPrewarm() -> [AnyKeyPath] {
        [
            \EditorTextSynchronizationStore.state,
            \EditorTextSynchronizationStore._state
        ]
    }
}

extension EditorTextInputNavigationController {
    /// Key paths of every `@Published` property, built at launch by
    /// `PublishedKeyPathPrewarm` (generated, REL1116ALL).
    static func publishedKeyPathsForPrewarm() -> [AnyKeyPath] {
        [
            \EditorTextInputNavigationController.isKeyboardRetentionActive,
            \EditorTextInputNavigationController._isKeyboardRetentionActive
        ]
    }
}
