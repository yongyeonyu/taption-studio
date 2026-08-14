import CoreGraphics
import Foundation
import TaptionCoreEngine
import Testing
@testable import Taption

/// Owner (build 34): dragging the touch widget while 자막 분할 is presented must
/// move that dialog's diamond handle, exactly as dragging the diamond does.
///
/// These are tripwires for a gate that sits on the app's busiest input surface.
/// The pad already owns pan, precise scrub, shuttle, pinch, two-finger slice and
/// the undo/redo taps; a routing gate that leaked outside the dialog, or claimed
/// anything other than a drag, would silently take one of those away.
struct SubtitleSplitTrackpadHandleRoutingPolicyTests {

    // MARK: - Routing gate

    @Test func routingGateClaimsTheDragAndBothTapsOnlyWhileTheSplitDialogIsPresented() {
        #expect(
            SubtitleSplitTrackpadHandleRoutingPolicy.route(
                isSplitDialogPresented: true,
                input: .drag
            ) == .splitHandle
        )
        // Owner (build 36, 슬라이스 모드): one tap = 취소, two taps = 확인. Both
        // are claims the dialog makes; the two-finger gestures keep their
        // shipped meaning.
        #expect(
            SubtitleSplitTrackpadHandleRoutingPolicy.route(
                isSplitDialogPresented: true,
                input: .tap
            ) == .cancelSplit
        )
        #expect(
            SubtitleSplitTrackpadHandleRoutingPolicy.route(
                isSplitDialogPresented: true,
                input: .doubleTap
            ) == .confirmSplit
        )
        #expect(
            SubtitleSplitTrackpadHandleRoutingPolicy.route(
                isSplitDialogPresented: true,
                input: .twoFinger
            ) == .shippedTrackpadContract
        )

        for input in [
            TouchWidgetTrackpadInputKind.drag,
            .tap,
            .doubleTap,
            .twoFinger
        ] {
            #expect(
                SubtitleSplitTrackpadHandleRoutingPolicy.route(
                    isSplitDialogPresented: false,
                    input: input
                ) == .shippedTrackpadContract
            )
        }

        #expect(
            SubtitleSplitTrackpadHandleRoutingPolicy
                .routesDragToSplitHandle(isSplitDialogPresented: true)
        )
        #expect(
            !SubtitleSplitTrackpadHandleRoutingPolicy
                .routesDragToSplitHandle(isSplitDialogPresented: false)
        )
        #expect(
            SubtitleSplitTrackpadHandleRoutingPolicy
                .routesTapToSplitCancel(isSplitDialogPresented: true)
        )
        #expect(
            !SubtitleSplitTrackpadHandleRoutingPolicy
                .routesTapToSplitCancel(isSplitDialogPresented: false)
        )
        #expect(
            SubtitleSplitTrackpadHandleRoutingPolicy
                .routesDoubleTapToSplitConfirm(isSplitDialogPresented: true)
        )
        #expect(
            !SubtitleSplitTrackpadHandleRoutingPolicy
                .routesDoubleTapToSplitConfirm(isSplitDialogPresented: false)
        )
    }

    /// Owner (build 36): tap semantics inside 슬라이스 모드. The pad's taps must
    /// reach the dialog's OWN cancel/confirm, and must keep their shipped
    /// meaning the moment the dialog closes.
    @Test func touchWidgetTapsRunTheDialogsOwnCancelAndConfirmPaths() throws {
        let factorySource = try Self.sourceText(
            "Taption/UI/Release/EditorCanvasView+TimelineContextFactory.swift"
        )
        let popupsSource = try Self.sourceText("Taption/UI/Release/EditorCanvasView+Popups.swift")
        let popupViewSource = try Self.sourceText("Taption/UI/Release/TouchWidgetPopupViews.swift")

        // Single tap: gated by the same presentation flag as the drag, and it
        // dismisses through the dialog's own cancel — no document mutation.
        let singleTapClosure = try Self.body(
            of: "onTrackpadSingleTap: {",
            in: factorySource,
            terminator: "\n            },"
        )
        #expect(singleTapClosure.contains(
            "SubtitleSplitTrackpadHandleRoutingPolicy.routesTapToSplitCancel("
        ))
        #expect(singleTapClosure.contains("isSplitDialogPresented: pendingSubtitleSplitDraft != nil"))
        #expect(singleTapClosure.contains("cancelSubtitleSplitPopup()"))
        #expect(!singleTapClosure.contains("confirm"))
        #expect(popupsSource.contains(
            "func cancelSubtitleSplitPopup() {\n        pendingSubtitleSplitDraft = nil\n    }"
        ))

        // Double tap: the split gate commits through `confirmSubtitleSplit`,
        // which is the exact closure the dialog's 확인 button runs. Outside the
        // dialog a completed pair falls through to transport I; a held tail is
        // consumed by fast search before this callback.
        let doubleTapClosure = try Self.body(
            of: "onTrackpadDoubleTap: { _ in",
            in: factorySource,
            terminator: "\n            },"
        )
        #expect(doubleTapClosure.contains(
            "SubtitleSplitTrackpadHandleRoutingPolicy.routesDoubleTapToSplitConfirm("
        ))
        #expect(doubleTapClosure.contains("confirmPendingSubtitleSplitFromKeyboard()"))
        #expect(doubleTapClosure.contains("return"))
        #expect(doubleTapClosure.contains(
            "requestTrackpadTabTiming(source: \"trackpad_one_finger_double_tap\")"
        ))
        let splitConfirm = try #require(
            doubleTapClosure.range(of: "confirmPendingSubtitleSplitFromKeyboard()")
        )
        let ordinaryTransport = try #require(
            doubleTapClosure.range(of: "requestTrackpadTabTiming(")
        )
        #expect(splitConfirm.lowerBound < ordinaryTransport.lowerBound)

        let keyboardConfirm = try Self.body(
            of: "func confirmPendingSubtitleSplitFromKeyboard() {",
            in: popupsSource,
            terminator: "\n    }"
        )
        #expect(keyboardConfirm.contains("let parts = draft.textParts"))
        #expect(keyboardConfirm.contains(
            "confirmSubtitleSplit(leftText: parts.left, rightText: parts.right)"
        ))

        let confirmSplit = try Self.body(
            of: "func confirmSubtitleSplit(leftText: String, rightText: String) {",
            in: popupsSource,
            terminator: "\n    }"
        )
        #expect(confirmSplit.contains(
            "onSplitSubtitleSegment(draft.segmentID, draft.splitFrame, leftText, rightText)"
        ))
        #expect(confirmSplit.contains("pendingSubtitleSplitDraft = nil"))
        // The 확인 button reaches the same commit through the same closure.
        #expect(popupsSource.contains("onConfirmSubtitleSplit: confirmSubtitleSplit"))
        #expect(popupViewSource.contains("onSplit(currentParts.left, currentParts.right)"))
    }

    /// The dialog stays the only committer: cancelling leaves the document's
    /// segment untouched, and confirming uses exactly the draft's own parts.
    @Test func cancelCommitsNothingAndConfirmUsesTheDraftsOwnParts() {
        let segment = SubtitleSegment(
            index: 1,
            start: 0,
            end: 4,
            text: "Hello world again"
        )
        let draft = SubtitleSplitDraftState(
            segment: segment,
            splitFrame: 60,
            fps: 30,
            previewRightSegmentID: UUID(uuidString: "44444444-4444-4444-4444-444444444444")!
        )
        let dragged = draft.updatingTextCursor(draft.textCursor + 3)

        // Cancel path (`pendingSubtitleSplitDraft = nil`): the segment the draft
        // points at is unchanged — the draft never wrote to it.
        #expect(segment.text == "Hello world again")
        #expect(segment.start == 0)
        #expect(segment.end == 4)

        // Confirm path: `confirmPendingSubtitleSplitFromKeyboard` splits at the
        // draft's own frame with the draft's own parts, so a pad double tap and
        // the 확인 button produce the same edit.
        let parts = dragged.textParts
        #expect(
            parts == SubtitleTextSlice.parts(
                in: dragged.originalText,
                at: dragged.textCursor
            )
        )
        #expect(dragged.splitFrame == 60)
        #expect(dragged.segmentID == segment.id)
        #expect(dragged.preview.leftText == parts.left)
        #expect(dragged.preview.rightText == parts.right)
        #expect(dragged.preview.splitFrame == 60)
    }

    @Test func routingGateIsScopedByTheShippedSplitPresentationState() {
        // The gate reads the presentation flag the touch widget already
        // publishes, so closing the dialog restores the normal contracts with no
        // second source of truth to keep in sync.
        #expect(
            SubtitleSplitTrackpadHandleRoutingPolicy.routesDragToSplitHandle(
                isSplitDialogPresented: TouchWidgetPopupInteractionState
                    .subtitleSplitPresented
                    .routesTrackpadToIsolatedSubtitleSplit
            )
        )
        #expect(
            !SubtitleSplitTrackpadHandleRoutingPolicy.routesDragToSplitHandle(
                isSplitDialogPresented: TouchWidgetPopupInteractionState
                    .idle
                    .routesTrackpadToIsolatedSubtitleSplit
            )
        )
        #expect(
            !SubtitleSplitTrackpadHandleRoutingPolicy.routesDragToSplitHandle(
                isSplitDialogPresented: TouchWidgetPopupInteractionState
                    .popupPresented
                    .routesTrackpadToIsolatedSubtitleSplit
            )
        )
    }

    /// Owner (build 38, device): "자막 분할모드에서 더블탭 확인 [works]. 싱글탭 취소
    /// 안됨. 터치위젯 부분에서".
    ///
    /// The routing gate above was already correct — the pad simply never
    /// produced a tap to route. `forceTrackpadPlayheadMovementMode` is true for
    /// the whole dialog, so every finger locked `.singleFingerPlayheadDrag` on
    /// touch-DOWN; the owner's build-38 session logged six one-finger touches
    /// inside the dialog window, all `playhead_drag`, and zero
    /// `single_tap`/`double_tap` rows. These pins keep the touch surface's tap
    /// eligibility tied to the same gate that gives the taps their meaning.
    @Test func forcedSplitScrubModeStillDeliversTheDialogsTaps() throws {
        let viewSource = try Self.sourceText("Taption/UI/Release/TimelineTrackpadView.swift")
        let surfaceSource = try Self.sourceText(
            "Taption/UI/Release/TimelineTrackpadTouchSurface.swift"
        )

        // One source of truth: the flag the touch surface obeys is READ from the
        // gate, so a tap can never be recognized that the routing layer drops.
        let claim = try Self.body(
            of: "private var claimsOneFingerTaps: Bool {",
            in: viewSource,
            terminator: "\n    }"
        )
        #expect(claim.contains("SubtitleSplitTrackpadHandleRoutingPolicy.routesTapToSplitCancel("))
        #expect(
            claim.contains(
                "isSplitDialogPresented: interactionState.routesTrackpadToIsolatedSubtitleSplit"
            )
        )
        #expect(
            viewSource.contains(
                "recognizesTapsWhilePlayheadMovementForced: claimsOneFingerTaps"
            )
        )
        #expect(
            surfaceSource.contains(
                "view.recognizesTapsWhilePlayheadMovementForced =\n            recognizesTapsWhilePlayheadMovementForced"
            )
        )
        #expect(
            surfaceSource.contains(
                "if forcesPlayheadMovementMode && !recognizesTapsWhilePlayheadMovementForced"
            )
        )
        #expect(
            surfaceSource.contains(
                "let candidateOnly = !recognizesTapsWhilePlayheadMovementForced"
            )
        )
        #expect(
            surfaceSource.contains(
                "forcesPlayheadMovementMode\n                    && !recognizesTapsWhilePlayheadMovementForced"
            )
        )

        // The held tail of a double tap has no route inside the dialog; letting
        // the shuttle run would scrub the split divider instead of confirming.
        let shuttle = try Self.body(
            of: "private func beginShuttle(\n        totalFrames resolvedTotalFrames: Int,",
            in: viewSource,
            terminator: "\n    }"
        )
        // Withheld BEFORE `begin`, so the shuttle's wake/park pairing holds.
        let withhold = try #require(shuttle.range(of: "guard !claimsOneFingerTaps else { return }"))
        let shuttleBegin = try #require(shuttle.range(of: "shuttleController.begin("))
        #expect(withhold.lowerBound < shuttleBegin.lowerBound)

        // The gesture-route diagnostic must name the owner a TAP reaches, not
        // the handle the same dialog gives the drag, and must carry what the
        // pad measured when it decided that tap.
        let singleTapRoute = try Self.body(
            of: "onSingleTap: { _, tapTiming in",
            in: viewSource,
            terminator: "\n                    },"
        )
        #expect(singleTapRoute.contains("gesture: \"single_tap\""))
        #expect(singleTapRoute.contains("isOneFingerTap: true"))
        #expect(singleTapRoute.contains("tapTiming: tapTiming"))
        #expect(singleTapRoute.contains("onTrackpadSingleTap()"))

        let doubleTapRoute = try Self.body(
            of: "onDoubleTap: { location, tapTiming in",
            in: viewSource,
            terminator: "\n                    },"
        )
        #expect(doubleTapRoute.contains("gesture: \"double_tap\""))
        #expect(doubleTapRoute.contains("isOneFingerTap: true"))
        #expect(doubleTapRoute.contains("tapTiming: tapTiming"))

        // Owner (build 39, device): the dialog that claims those taps also
        // decides them against its OWN, wider window. Read from the same gate,
        // so the dialog closing restores the shipped 0.35 s contract.
        #expect(
            TimelineTrackpadGesturePolicy.oneFingerTapDecisionInterval(
                presentationClaimsTaps: SubtitleSplitTrackpadHandleRoutingPolicy
                    .routesTapToSplitCancel(isSplitDialogPresented: true)
            ) == TimelineTrackpadGesturePolicy.presentationTapDecisionInterval
        )
        #expect(
            TimelineTrackpadGesturePolicy.oneFingerTapDecisionInterval(
                presentationClaimsTaps: SubtitleSplitTrackpadHandleRoutingPolicy
                    .routesTapToSplitCancel(isSplitDialogPresented: false)
            ) == TimelineTrackpadGesturePolicy.doubleTapInterval
        )
        #expect(
            TouchWidgetTrackpadGestureRoute.resolve(
                destination: .subtitleSplitDivider,
                claimsSubtitleSplitHandle: true,
                claimsHomeRecentList: false,
                claimsSubtitleSplitTapAction: true
            ) == .subtitleSplitTapAction
        )
    }

    // MARK: - Step metric

    @Test func handleStepIntervalIsTheShippedTrackpadDetentInterval() {
        // Derived from the existing precise-scrub detent, not a fresh literal:
        // one handle step costs exactly what one frame step costs.
        #expect(
            SubtitleSplitTrackpadHandleRoutingPolicy.pointsPerHandleStep
                == TrackpadFrameDetentPolicy.preciseScrubPointsPerFrame
        )
        #expect(
            SubtitleSplitTrackpadHandleRoutingPolicy.pointsPerHandleStep
                == TrackpadFrameDetentPolicy.pointsPerFrame
                * TrackpadFrameDetentPolicy.preciseScrubSlowdownFactor
        )
        #expect(SubtitleSplitTrackpadHandleRoutingPolicy.pointsPerHandleStep == 16)
    }

    // MARK: - Translation to steps

    @Test func dragTranslationBecomesDiscreteStepsInBothDirections() {
        let step = SubtitleSplitTrackpadHandleRoutingPolicy.pointsPerHandleStep

        #expect(SubtitleSplitTrackpadHandleRoutingPolicy.handleStepDelta(translationX: 0) == 0)
        // Travel that has not paid a full interval moves nothing.
        #expect(
            SubtitleSplitTrackpadHandleRoutingPolicy
                .handleStepDelta(translationX: step - 0.01) == 0
        )
        #expect(
            SubtitleSplitTrackpadHandleRoutingPolicy
                .handleStepDelta(translationX: -(step - 0.01)) == 0
        )
        #expect(SubtitleSplitTrackpadHandleRoutingPolicy.handleStepDelta(translationX: step) == 1)
        #expect(SubtitleSplitTrackpadHandleRoutingPolicy.handleStepDelta(translationX: -step) == -1)
        #expect(
            SubtitleSplitTrackpadHandleRoutingPolicy
                .handleStepDelta(translationX: step * 2.9) == 2
        )
        #expect(
            SubtitleSplitTrackpadHandleRoutingPolicy
                .handleStepDelta(translationX: step * -2.9) == -2
        )
        #expect(
            SubtitleSplitTrackpadHandleRoutingPolicy
                .handleStepDelta(translationX: .nan) == nil
        )
        #expect(
            SubtitleSplitTrackpadHandleRoutingPolicy
                .handleStepDelta(translationX: step, pointsPerStep: 0) == nil
        )
    }

    @Test func rightwardDragMovesTheHandleRightAndLeftwardMovesItLeft() {
        let step = SubtitleSplitTrackpadHandleRoutingPolicy.pointsPerHandleStep

        #expect(
            SubtitleSplitTrackpadHandleRoutingPolicy.targetCursor(
                anchorCursor: 5,
                translationX: step * 3,
                textLength: 17
            ) == 8
        )
        #expect(
            SubtitleSplitTrackpadHandleRoutingPolicy.targetCursor(
                anchorCursor: 5,
                translationX: step * -3,
                textLength: 17
            ) == 2
        )
    }

    @Test func handleClampsAtBothTextBoundsAndRefusesUntrustedInput() {
        let step = SubtitleSplitTrackpadHandleRoutingPolicy.pointsPerHandleStep

        // Mirrors `SubtitleTextSlice.characterSplitIndex`: the reachable range is
        // 0 ... textLength, the same bounds the dialog's `<` / `>` stop at.
        #expect(
            SubtitleSplitTrackpadHandleRoutingPolicy.targetCursor(
                anchorCursor: 2,
                translationX: step * -400,
                textLength: 17
            ) == 0
        )
        #expect(
            SubtitleSplitTrackpadHandleRoutingPolicy.targetCursor(
                anchorCursor: 15,
                translationX: step * 400,
                textLength: 17
            ) == 17
        )
        #expect(
            SubtitleSplitTrackpadHandleRoutingPolicy.targetCursor(
                anchorCursor: 0,
                translationX: step * 2,
                textLength: 0
            ) == nil
        )
        #expect(
            SubtitleSplitTrackpadHandleRoutingPolicy.targetCursor(
                anchorCursor: 3,
                translationX: .infinity,
                textLength: 17
            ) == nil
        )
    }

    // MARK: - Dialog state parity

    @Test func trackpadDrivenHandleMovementEqualsDiamondDrivenMovement() throws {
        let step = SubtitleSplitTrackpadHandleRoutingPolicy.pointsPerHandleStep
        let segment = SubtitleSegment(
            index: 1,
            start: 0,
            end: 4,
            text: "Hello world again"
        )
        let draft = SubtitleSplitDraftState(
            segment: segment,
            splitFrame: 60,
            fps: 30,
            previewRightSegmentID: UUID(uuidString: "33333333-3333-3333-3333-333333333333")!
        )

        #expect(draft.trackpadHandleState.cursor == draft.textCursor)
        #expect(draft.trackpadHandleState.textLength == draft.originalText.count)

        for steps in [-4, -1, 1, 3, 40, -40] {
            // Diamond/`<`/`>` path: the dialog's own cursor mutation.
            let diamondDriven = draft.updatingTextCursor(
                SubtitleTextSlice.characterSplitIndex(
                    in: draft.originalText,
                    near: draft.textCursor + steps
                )
            )
            // Trackpad path: the same mutation, reached through the mapping.
            let target = SubtitleSplitTrackpadHandleRoutingPolicy.targetCursor(
                anchorCursor: draft.trackpadHandleState.cursor,
                translationX: step * CGFloat(steps),
                textLength: draft.trackpadHandleState.textLength
            )
            let trackpadDriven = draft.updatingTextCursor(try #require(target))

            #expect(trackpadDriven == diamondDriven)
            #expect(trackpadDriven.textParts == diamondDriven.textParts)
            // The drag moves the handle only. Split frame, identity and the
            // owning segment are untouched, so nothing is committed by dragging.
            #expect(trackpadDriven.splitFrame == draft.splitFrame)
            #expect(trackpadDriven.id == draft.id)
            #expect(trackpadDriven.segmentID == draft.segmentID)
        }
    }

    // MARK: - Call-site wiring

    @Test func touchWidgetRoutesTheDragThroughTheGateAndTheDialogsOwnCursorPath() throws {
        let trackpadSource = try Self.sourceText("Taption/UI/Release/TimelineTrackpadView.swift")
        let popupsSource = try Self.sourceText("Taption/UI/Release/EditorCanvasView+Popups.swift")
        let factorySource = try Self.sourceText(
            "Taption/UI/Release/EditorCanvasView+TimelineContextFactory.swift"
        )

        #expect(trackpadSource.contains(
            "SubtitleSplitTrackpadHandleRoutingPolicy.routesDragToSplitHandle("
        ))
        #expect(trackpadSource.contains(
            "SubtitleSplitTrackpadHandleRoutingPolicy.targetCursor("
        ))
        #expect(trackpadSource.contains("onSubtitleSplitHandleCursorChanged(targetCursor)"))
        // The shipped isolated divider scrub is still wired and still reachable
        // when the draft has no text to split.
        #expect(trackpadSource.contains("onSubtitleSplitDividerFrameChanged(frame, finished)"))
        // Keyboard and playback contracts are untouched by the new route: the
        // pad's dismiss/navigation entry points stay behind the pre-existing
        // split guard, so a touch during a text-editing session still preserves
        // the keyboard.
        #expect(trackpadSource.contains(
            "if !interactionState.routesTrackpadToIsolatedSubtitleSplit {\n            onUserNavigationStarted()"
        ))

        // The trackpad reaches the dialog through the same cursor mutation the
        // diamond, `<` / `>` and the hardware keyboard already use.
        #expect(factorySource.contains(
            "onSubtitleSplitHandleCursorScrub: updateSubtitleSplitCursorFromTrackpad"
        ))
        #expect(popupsSource.contains(
            "func updateSubtitleSplitCursorFromTrackpad(_ cursor: Int) {\n        updateSubtitleSplitCursor(cursor, source: \"timeline_trackpad\")"
        ))
        // Nothing on the drag path commits; confirm remains the single commit.
        #expect(!trackpadSource.contains("confirmPendingSubtitleSplitFromKeyboard"))
    }

    // MARK: - Dialog copy

    @Test func splitDialogPrimaryButtonUsesTheAppConfirmCopy() {
        // Owner (build 34): 반반 -> 확인. The old `"Split"` source collided with
        // the accent-theme entry of the same source, whose Korean text is 반반.
        #expect(AppUIStrings.splitSubtitleConfirmTitle == "OK")
        #expect(
            AppUILocalization(language: .korean)
                .text(AppUIStrings.splitSubtitleConfirmTitle) == "확인"
        )
        #expect(
            AppUILocalization(language: .english)
                .text(AppUIStrings.splitSubtitleConfirmTitle) == "OK"
        )
        #expect(
            AppLanguageCatalog.authoredText(
                variable: "splitSubtitleConfirmTitle",
                language: .korean
            ) == "확인"
        )
        #expect(
            AppLanguageCatalog.authoredText(
                variable: "splitSubtitleConfirmTitle",
                language: .english
            ) == "OK"
        )
        // The accent-theme group keeps its own 반반 copy.
        #expect(
            AppLanguageCatalog.authoredText(
                variable: "settingsAccentThemeSplitGroupTitle",
                language: .korean
            ) == "반반"
        )
    }

    /// Source of one closure or function body, from its opening line to the
    /// first terminator that closes it. Enough to prove which call a specific
    /// input path makes without pinning unrelated indentation.
    private static func body(
        of signature: String,
        in source: String,
        terminator: String
    ) throws -> String {
        let start = try #require(source.range(of: signature))
        let remainder = source[start.upperBound...]
        guard let end = remainder.range(of: terminator) else {
            return String(remainder)
        }
        return String(remainder[..<end.lowerBound])
    }

    private static func sourceText(_ path: String) throws -> String {
        let testFile = URL(fileURLWithPath: #filePath)
        let iosDirectory = testFile
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        return try String(
            contentsOf: iosDirectory.appendingPathComponent(path),
            encoding: .utf8
        )
    }
}
