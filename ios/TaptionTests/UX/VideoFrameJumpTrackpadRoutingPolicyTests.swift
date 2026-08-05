import CoreGraphics
import Foundation
import TaptionCoreEngine
import Testing
@testable import Taption

/// Owner (build 36): while the 프레임 이동 popup is up, a horizontal trackpad drag
/// must adjust the frame number, one tap must cancel and two taps must confirm —
/// the same three claims the 자막 분할 (슬라이스 모드) dialog already makes.
///
/// These are tripwires for a gate that sits on the app's busiest input surface.
/// A gate that leaked outside the popup, claimed a multi-finger gesture, or
/// invented its own step interval or range would silently take one of the pad's
/// shipped contracts away — or move the playhead to a frame the popup itself
/// cannot reach.
struct VideoFrameJumpTrackpadRoutingPolicyTests {

    // MARK: - Routing gate

    @Test func routingGateClaimsDragAndBothTapsOnlyWhileTheFrameJumpPopupIsPresented() {
        #expect(
            VideoFrameJumpTrackpadRoutingPolicy.route(
                isFrameJumpPopupPresented: true,
                input: .drag
            ) == .frameJumpValue
        )
        #expect(
            VideoFrameJumpTrackpadRoutingPolicy.route(
                isFrameJumpPopupPresented: true,
                input: .tap
            ) == .cancelFrameJump
        )
        #expect(
            VideoFrameJumpTrackpadRoutingPolicy.route(
                isFrameJumpPopupPresented: true,
                input: .doubleTap
            ) == .confirmFrameJump
        )
        // Undo/redo and the tab-timing two-finger taps keep their shipped
        // meaning while the popup is up.
        #expect(
            VideoFrameJumpTrackpadRoutingPolicy.route(
                isFrameJumpPopupPresented: true,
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
                VideoFrameJumpTrackpadRoutingPolicy.route(
                    isFrameJumpPopupPresented: false,
                    input: input
                ) == .shippedTrackpadContract
            )
        }
    }

    @Test func gateIsScopedByTheResolvedPresentationAndNeverBorrowsAnotherGatesTurn() {
        #expect(
            VideoFrameJumpTrackpadRoutingPolicy
                .routesDragToFrameJumpValue(presentation: .videoFrameJump)
        )
        #expect(
            VideoFrameJumpTrackpadRoutingPolicy
                .routesTapToFrameJumpCancel(presentation: .videoFrameJump)
        )
        #expect(
            VideoFrameJumpTrackpadRoutingPolicy
                .routesDoubleTapToFrameJumpConfirm(presentation: .videoFrameJump)
        )

        for presentation in [
            TouchWidgetTrackpadPresentation.none,
            .subtitleSplit,
            .homeRecentList
        ] {
            #expect(
                !VideoFrameJumpTrackpadRoutingPolicy
                    .routesDragToFrameJumpValue(presentation: presentation)
            )
            #expect(
                !VideoFrameJumpTrackpadRoutingPolicy
                    .routesTapToFrameJumpCancel(presentation: presentation)
            )
            #expect(
                !VideoFrameJumpTrackpadRoutingPolicy
                    .routesDoubleTapToFrameJumpConfirm(presentation: presentation)
            )
        }
    }

    // MARK: - Coexistence and priority

    @Test func onlyOnePresentationScopedGateCanOwnThePad() {
        #expect(
            TouchWidgetTrackpadPresentationPolicy.presentation(
                isSubtitleSplitPresented: false,
                isVideoFrameJumpPresented: false,
                isHomeRecentListVisible: false
            ) == TouchWidgetTrackpadPresentation.none
        )
        #expect(
            TouchWidgetTrackpadPresentationPolicy.presentation(
                isSubtitleSplitPresented: true,
                isVideoFrameJumpPresented: false,
                isHomeRecentListVisible: false
            ) == .subtitleSplit
        )
        #expect(
            TouchWidgetTrackpadPresentationPolicy.presentation(
                isSubtitleSplitPresented: false,
                isVideoFrameJumpPresented: true,
                isHomeRecentListVisible: false
            ) == .videoFrameJump
        )
        #expect(
            TouchWidgetTrackpadPresentationPolicy.presentation(
                isSubtitleSplitPresented: false,
                isVideoFrameJumpPresented: false,
                isHomeRecentListVisible: true
            ) == .homeRecentList
        )

        // Documented priority: split > frame jump > home. Reached only if the
        // editor's own exclusivity ever broke, and even then exactly one gate
        // wins.
        #expect(
            TouchWidgetTrackpadPresentationPolicy.presentation(
                isSubtitleSplitPresented: true,
                isVideoFrameJumpPresented: true,
                isHomeRecentListVisible: true
            ) == .subtitleSplit
        )
        #expect(
            TouchWidgetTrackpadPresentationPolicy.presentation(
                isSubtitleSplitPresented: false,
                isVideoFrameJumpPresented: true,
                isHomeRecentListVisible: true
            ) == .videoFrameJump
        )
        #expect(
            !TouchWidgetTrackpadPresentationPolicy.isMutuallyExclusive(
                isSubtitleSplitPresented: true,
                isVideoFrameJumpPresented: true,
                isHomeRecentListVisible: false
            )
        )
        for presentation in TouchWidgetTrackpadPresentation.allCases {
            #expect(
                TouchWidgetTrackpadPresentationPolicy.isMutuallyExclusive(
                    isSubtitleSplitPresented: presentation == .subtitleSplit,
                    isVideoFrameJumpPresented: presentation == .videoFrameJump,
                    isHomeRecentListVisible: presentation == .homeRecentList
                )
            )
        }
    }

    @Test func theEditorKeepsTheTwoEditorGatesMutuallyExclusive() throws {
        let popupsSource = try Self.sourceText("Taption/UI/Release/EditorCanvasView+Popups.swift")
        let actionsSource = try Self.sourceText("Taption/UI/Release/EditorCanvasView+Actions.swift")

        // 프레임 이동 clears the split draft before it seeds its own …
        let frameJumpBody = try Self.body(
            of: "func requestVideoFrameJump() {",
            in: popupsSource
        )
        #expect(frameJumpBody.contains("pendingSubtitleSplitDraft = nil"))
        #expect(frameJumpBody.contains("pendingVideoFrameJumpDraft = VideoFrameJumpDraftState("))

        // … and the split request clears the frame-jump draft before it seeds
        // the split draft, so neither gate can ever be live twice.
        let splitBody = try Self.body(
            of: "func requestSubtitleSplit(segmentID: UUID, splitFrame: Int) {",
            in: actionsSource
        )
        let clearIndex = try #require(
            splitBody.range(of: "pendingVideoFrameJumpDraft = nil")
        )
        let seedIndex = try #require(
            splitBody.range(of: "pendingSubtitleSplitDraft = SubtitleSplitDraftState(")
        )
        #expect(clearIndex.lowerBound < seedIndex.lowerBound)
    }

    // MARK: - Step metric

    @Test func frameStepIntervalIsTheShippedTrackpadDetentInterval() {
        // Derived from the existing precise-scrub detent, not a fresh literal:
        // one frame here costs exactly what one frame costs on the pad, and
        // exactly what one 자막 분할 handle step costs.
        #expect(
            VideoFrameJumpTrackpadRoutingPolicy.pointsPerFrameStep
                == TrackpadFrameDetentPolicy.preciseScrubPointsPerFrame
        )
        #expect(
            VideoFrameJumpTrackpadRoutingPolicy.pointsPerFrameStep
                == TrackpadFrameDetentPolicy.pointsPerFrame
                * TrackpadFrameDetentPolicy.preciseScrubSlowdownFactor
        )
        #expect(
            VideoFrameJumpTrackpadRoutingPolicy.pointsPerFrameStep
                == SubtitleSplitTrackpadHandleRoutingPolicy.pointsPerHandleStep
        )
        #expect(VideoFrameJumpTrackpadRoutingPolicy.pointsPerFrameStep == 16)
    }

    // MARK: - Translation to steps

    @Test func dragTranslationBecomesDiscreteFrameStepsInBothDirections() {
        let step = VideoFrameJumpTrackpadRoutingPolicy.pointsPerFrameStep

        #expect(VideoFrameJumpTrackpadRoutingPolicy.frameStepDelta(translationX: 0) == 0)
        // Travel that has not paid a full interval moves nothing.
        #expect(
            VideoFrameJumpTrackpadRoutingPolicy
                .frameStepDelta(translationX: step - 0.01) == 0
        )
        #expect(
            VideoFrameJumpTrackpadRoutingPolicy
                .frameStepDelta(translationX: -(step - 0.01)) == 0
        )
        #expect(VideoFrameJumpTrackpadRoutingPolicy.frameStepDelta(translationX: step) == 1)
        #expect(VideoFrameJumpTrackpadRoutingPolicy.frameStepDelta(translationX: -step) == -1)
        #expect(
            VideoFrameJumpTrackpadRoutingPolicy
                .frameStepDelta(translationX: step * 5.9) == 5
        )
        #expect(
            VideoFrameJumpTrackpadRoutingPolicy
                .frameStepDelta(translationX: step * -5.9) == -5
        )
        #expect(
            VideoFrameJumpTrackpadRoutingPolicy
                .frameStepDelta(translationX: .nan) == nil
        )
        #expect(
            VideoFrameJumpTrackpadRoutingPolicy
                .frameStepDelta(translationX: .infinity) == nil
        )
        #expect(
            VideoFrameJumpTrackpadRoutingPolicy
                .frameStepDelta(translationX: step, pointsPerStep: 0) == nil
        )
    }

    @Test func frameClampsToThePopupsOwnRangeAndRefusesUntrustedInput() {
        let step = VideoFrameJumpTrackpadRoutingPolicy.pointsPerFrameStep

        #expect(
            VideoFrameJumpTrackpadRoutingPolicy.targetFrame(
                anchorFrame: 120,
                translationX: step * 3,
                totalFrames: 300
            ) == 123
        )
        #expect(
            VideoFrameJumpTrackpadRoutingPolicy.targetFrame(
                anchorFrame: 120,
                translationX: step * -3,
                totalFrames: 300
            ) == 117
        )
        // The popup advertises `0-totalFrames` and its `<` / `>` stop there;
        // the drag must not reach a frame the popup itself cannot express.
        #expect(
            VideoFrameJumpTrackpadRoutingPolicy.targetFrame(
                anchorFrame: 10,
                translationX: step * -4_000,
                totalFrames: 300
            ) == 0
        )
        #expect(
            VideoFrameJumpTrackpadRoutingPolicy.targetFrame(
                anchorFrame: 290,
                translationX: step * 4_000,
                totalFrames: 300
            ) == 300
        )
        #expect(
            VideoFrameJumpTrackpadRoutingPolicy.targetFrame(
                anchorFrame: 0,
                translationX: step * 2,
                totalFrames: 0
            ) == nil
        )
        #expect(
            VideoFrameJumpTrackpadRoutingPolicy.targetFrame(
                anchorFrame: 3,
                translationX: .infinity,
                totalFrames: 300
            ) == nil
        )
    }

    // MARK: - Popup state parity

    @Test func trackpadDrivenNumberEqualsButtonDrivenNumberAndCommitsNothing() throws {
        let step = VideoFrameJumpTrackpadRoutingPolicy.pointsPerFrameStep

        for steps in [-4, -1, 1, 3, 400, -400] {
            // `<` / `>` path: the popup's own step mutation, pressed N times.
            var buttonDriven = VideoFrameJumpDraftState(
                currentFrame: 120,
                totalFrames: 300,
                fps: 30
            )
            for _ in 0..<abs(steps) {
                buttonDriven.step(steps < 0 ? -1 : 1)
            }

            // Trackpad path: the same mutation, reached through the mapping.
            var trackpadDriven = VideoFrameJumpDraftState(
                currentFrame: 120,
                totalFrames: 300,
                fps: 30
            )
            let target = try #require(
                VideoFrameJumpTrackpadRoutingPolicy.targetFrame(
                    anchorFrame: trackpadDriven.displayFrame,
                    translationX: step * CGFloat(steps),
                    totalFrames: trackpadDriven.totalFrames
                )
            )
            trackpadDriven.step(target - trackpadDriven.displayFrame)

            #expect(trackpadDriven.displayFrame == buttonDriven.displayFrame)
            #expect(trackpadDriven.committedFrame == buttonDriven.committedFrame)
            #expect(trackpadDriven.timeText == buttonDriven.timeText)
            // The drag previews only: the popup's original frame — the value a
            // cancel restores — is untouched, so nothing is committed by
            // dragging.
            #expect(trackpadDriven.originalFrame == 120)
            #expect(!trackpadDriven.isPrimedForReplacement)
        }
    }

    @Test func aDragShorterThanOneDetentLeavesTheNumberExactlyWhereItWas() {
        let step = VideoFrameJumpTrackpadRoutingPolicy.pointsPerFrameStep
        var draft = VideoFrameJumpDraftState(currentFrame: 120, totalFrames: 300, fps: 30)

        let target = VideoFrameJumpTrackpadRoutingPolicy.targetFrame(
            anchorFrame: draft.displayFrame,
            translationX: step * 0.9,
            totalFrames: draft.totalFrames
        )
        #expect(target == 120)
        if let target, target != draft.displayFrame {
            draft.step(target - draft.displayFrame)
        }
        #expect(draft.frameText == "120")
        // Untouched draft keeps its primed-for-replacement state, so the first
        // digit typed after an inert drag still replaces the whole number.
        #expect(draft.isPrimedForReplacement)
    }

    // MARK: - Debounced dismissal staleness

    @Test func onlyThePresentationThatScheduledADismissalMayBeDismissedByIt() {
        let live = VideoFrameJumpDraftState(currentFrame: 120, totalFrames: 300, fps: 30)
        let other = VideoFrameJumpDraftState(currentFrame: 120, totalFrames: 300, fps: 30)

        #expect(
            VideoFrameJumpTrackpadRoutingPolicy.allowsDebouncedCancel(
                scheduledPresentation: live.presentationToken,
                presentedPresentation: live.presentationToken
            )
        )
        // Nothing is presented any more: the popup was resolved by 확인, by the
        // OK button or by another request while the dismissal waited.
        #expect(
            !VideoFrameJumpTrackpadRoutingPolicy.allowsDebouncedCancel(
                scheduledPresentation: live.presentationToken,
                presentedPresentation: nil
            )
        )
        // A different presentation is up — and it is a different presentation
        // even though both drafts carry identical frame values, which is exactly
        // what a value-equality guard could not tell apart.
        #expect(live.originalFrame == other.originalFrame)
        #expect(live.presentationToken != other.presentationToken)
        #expect(
            !VideoFrameJumpTrackpadRoutingPolicy.allowsDebouncedCancel(
                scheduledPresentation: live.presentationToken,
                presentedPresentation: other.presentationToken
            )
        )
    }

    @Test func aDismissalThatOutlivesItsCommitCannotSeekThePlayheadBack() {
        var editor = FrameJumpEditorStub()
        // The popup keeps its own copy of the draft — that copy is what the
        // scheduled work item captured.
        let popupDraft = editor.present(currentFrame: 120)

        // Single tap on the scrim schedules the dismissal, then 확인 (or OK)
        // commits before the debounce expires. The work item is withdrawn on
        // commit; this test covers the one dispatch cannot withdraw, because it
        // had already been dequeued.
        editor.commit(frame: 240)
        editor.deliverDebouncedCancel(from: popupDraft)

        #expect(editor.seeks == [240])
        #expect(editor.rollbacks.isEmpty)
        #expect(editor.presented == nil)
    }

    @Test func aDismissalCannotResolveAPopupReopenedOnTheSameFrame() throws {
        var editor = FrameJumpEditorStub()
        let stalePopupDraft = editor.present(currentFrame: 120)
        editor.commit(frame: 240)

        // Reopened inside the debounce window, on the same original frame: the
        // values collide exactly, the presentations do not.
        let reopened = editor.present(currentFrame: 120)
        #expect(stalePopupDraft.originalFrame == reopened.originalFrame)
        #expect(stalePopupDraft.presentationToken != reopened.presentationToken)

        editor.deliverDebouncedCancel(from: stalePopupDraft)

        // The fresh popup is still up and the committed jump still stands.
        let presented = try #require(editor.presented)
        #expect(presented.presentationToken == reopened.presentationToken)
        #expect(editor.rollbacks.isEmpty)
        #expect(editor.seeks == [240])
    }

    @Test func aStrayDismissalScheduledAfterTheConfirmIsRejected() {
        // Platform ordering hazard: the `count: 2` handler runs before the
        // `count: 1` handler, so the popup commits first and the single tap that
        // follows schedules a dismissal behind the commit — from the popup's own
        // retained draft, which still looks live to the popup.
        var editor = FrameJumpEditorStub()
        let popupDraft = editor.present(currentFrame: 120)
        editor.commit(frame: 240)

        editor.deliverDebouncedCancel(from: popupDraft)

        #expect(editor.seeks == [240])
        #expect(editor.rollbacks.isEmpty)
        #expect(editor.presented == nil)
    }

    @Test func anUnresolvedPopupStillDismissesOnTheSingleTapDebounce() {
        var editor = FrameJumpEditorStub()
        var popupDraft = editor.present(currentFrame: 120)
        // The user dragged and typed before tapping once: the presentation is
        // the same one, so its dismissal must still run and must still roll back
        // to the frame the popup opened on.
        popupDraft.step(12)
        popupDraft.enterDigit(7)

        editor.deliverDebouncedCancel(from: popupDraft)

        #expect(editor.rollbacks == [120])
        #expect(editor.seeks.isEmpty)
        #expect(editor.presented == nil)
    }

    /// The editor half of the frame-jump popup: what is presented, plus the two
    /// shipped closures whose interaction the bug spans. `deliverDebouncedCancel`
    /// runs the same guard `EditorCanvasView+Popups` runs, so these sequences
    /// prove the guard rather than a mock of it.
    private struct FrameJumpEditorStub {
        private(set) var presented: VideoFrameJumpDraftState?
        private(set) var rollbacks: [Int] = []
        private(set) var seeks: [Int] = []

        mutating func present(currentFrame: Int) -> VideoFrameJumpDraftState {
            let draft = VideoFrameJumpDraftState(
                currentFrame: currentFrame,
                totalFrames: 300,
                fps: 30
            )
            presented = draft
            return draft
        }

        /// `onCommit`: idempotent, seeks once and clears the presentation.
        mutating func commit(frame: Int) {
            guard presented != nil else { return }
            seeks.append(frame)
            presented = nil
        }

        /// `onCancel`: the debounced work item's captured payload is the popup's
        /// retained draft — its original frame and its presentation token.
        mutating func deliverDebouncedCancel(from popupDraft: VideoFrameJumpDraftState) {
            guard VideoFrameJumpTrackpadRoutingPolicy.allowsDebouncedCancel(
                scheduledPresentation: popupDraft.presentationToken,
                presentedPresentation: presented?.presentationToken
            ) else {
                return
            }
            rollbacks.append(popupDraft.originalFrame)
            presented = nil
        }
    }

    // MARK: - Call-site wiring

    @Test func theFrameJumpPopupRoutesEveryClaimedInputThroughTheGate() throws {
        let popupSource = try Self.sourceText("Taption/UI/Release/VideoTimelinePopupViews.swift")
        let editorSource = try Self.sourceText("Taption/UI/Release/EditorCanvasView+Popups.swift")

        #expect(popupSource.contains(
            "VideoFrameJumpTrackpadRoutingPolicy.routesDragToFrameJumpValue("
        ))
        #expect(popupSource.contains(
            "VideoFrameJumpTrackpadRoutingPolicy.routesTapToFrameJumpCancel("
        ))
        #expect(popupSource.contains(
            "VideoFrameJumpTrackpadRoutingPolicy.routesDoubleTapToFrameJumpConfirm("
        ))
        #expect(popupSource.contains("VideoFrameJumpTrackpadRoutingPolicy.targetFrame("))
        // The drag reaches the number through the popup's own step mutation —
        // the same one `<` / `>` run — and therefore through the same clamp and
        // the same live preview.
        #expect(popupSource.contains("mutateDraft { $0.step(stepDelta) }"))
        // Cancel restores the popup's original frame; confirm runs the OK
        // button's own commit closure. No new mutation path.
        #expect(popupSource.contains("let originalFrame = draft.originalFrame"))
        // The dismissal is stamped with the presentation that scheduled it, so
        // the editor can reject one that outlived that presentation.
        #expect(popupSource.contains("let presentationToken = draft.presentationToken"))
        #expect(popupSource.contains(
            "DispatchWorkItem { cancel(originalFrame, presentationToken) }"
        ))
        #expect(popupSource.contains("draft.canCommit, let frame = draft.committedFrame"))
        #expect(popupSource.contains("onCommit(frame)"))
        // The double tap is attached first (priority) and the single tap's
        // dismissal is debounced by exactly one double-tap window — the same
        // interval the touch widget's own single tap waits — so a confirm can
        // withdraw a dismissal that has not run yet and can never also cancel.
        let doubleTapIndex = try #require(
            popupSource.range(of: ".onTapGesture(count: 2) { confirmFromTrackpadRoute() }")
        )
        let singleTapIndex = try #require(
            popupSource.range(of: ".onTapGesture(count: 1) { cancelFromTrackpadRoute() }")
        )
        #expect(doubleTapIndex.lowerBound < singleTapIndex.lowerBound)
        #expect(popupSource.contains(
            "deadline: .now() + TimelineTrackpadGesturePolicy.doubleTapInterval"
        ))
        let confirmBody = try Self.body(
            of: "private func confirmFromTrackpadRoute() {",
            in: popupSource
        )
        #expect(confirmBody.contains("cancelPendingTrackpadDismissal()"))
        let withdrawBody = try Self.body(
            of: "private func cancelPendingTrackpadDismissal() {",
            in: popupSource
        )
        #expect(withdrawBody.contains("pendingTrackpadCancel?.cancel()"))
        #expect(withdrawBody.contains("pendingTrackpadCancel = nil"))
        // Every commit path withdraws a dismissal that has not run yet — the
        // trackpad's 확인 and the OK button — and teardown withdraws whatever is
        // left, whichever path removed the popup.
        let okButtonBody = try Self.body(
            of: "Button(appUILocalization.text(AppUIStrings.frameJumpOKTitle)) {",
            in: popupSource
        )
        let withdrawIndex = try #require(
            okButtonBody.range(of: "cancelPendingTrackpadDismissal()")
        )
        let commitIndex = try #require(okButtonBody.range(of: "onCommit(frame)"))
        #expect(withdrawIndex.lowerBound < commitIndex.lowerBound)
        // Scoped to the 프레임 이동 popup: the same file also hosts the 영상 정보
        // card, whose own `.onDisappear` sits earlier in the file and would
        // otherwise be the first match.
        let frameJumpDeclaration = try #require(
            popupSource.range(of: "struct VideoFrameJumpPopupView: View {")
        )
        let disappearBody = try Self.body(
            of: ".onDisappear {",
            in: String(popupSource[frameJumpDeclaration.lowerBound...])
        )
        #expect(disappearBody.contains("pendingTrackpadCancel?.cancel()"))
        // A second tap inside the pending window is the confirm even if the
        // platform delivered two single taps instead of a double tap.
        let cancelBody = try Self.body(
            of: "private func cancelFromTrackpadRoute() {",
            in: popupSource
        )
        #expect(cancelBody.contains(
            "now - lastTrackpadTapTime <= TimelineTrackpadGesturePolicy.doubleTapInterval"
        ))
        #expect(cancelBody.contains("confirmFromTrackpadRoute()"))
        // Whichever tap resolves the popup first wins; a duplicate must not
        // seek twice.
        #expect(editorSource.contains("guard pendingVideoFrameJumpDraft != nil else { return }"))
        // A dismissal that still fires after the popup was resolved another way
        // must not roll the playhead back over that result — decided by
        // presentation identity, never by comparing frame values, because a
        // popup reopened on the same frame carries the same values.
        #expect(editorSource.contains("onCancel: { originalFrame, presentationToken in"))
        #expect(editorSource.contains(
            "guard VideoFrameJumpTrackpadRoutingPolicy.allowsDebouncedCancel("
        ))
        #expect(editorSource.contains("scheduledPresentation: presentationToken,"))
        #expect(editorSource.contains(
            "presentedPresentation: pendingVideoFrameJumpDraft?.presentationToken"
        ))
        #expect(!editorSource.contains(
            "guard pendingVideoFrameJumpDraft?.originalFrame == originalFrame else {"
        ))

        // The editor hands the popup the resolved presentation, so the gate can
        // never fire while another popup owns the pad.
        #expect(editorSource.contains("trackpadPresentation: touchWidgetTrackpadPresentation"))
        #expect(editorSource.contains("TouchWidgetTrackpadPresentationPolicy.presentation("))
    }

    @Test func theShippedTouchWidgetContractsAreUntouchedByTheFrameJumpGate() throws {
        let trackpadSource = try Self.sourceText("Taption/UI/Release/TimelineTrackpadView.swift")
        let gesturePolicySource = try Self.sourceText(
            "Taption/UX/Release/TimelineTrackpadGesturePolicy.swift"
        )

        // The pad itself gains no frame-jump claim: the popup's own modal layer
        // owns those touches, so scrub, shuttle, pinch, slice and the
        // undo/redo taps are exactly as shipped.
        #expect(!trackpadSource.contains("VideoFrameJumpTrackpadRoutingPolicy"))
        #expect(!gesturePolicySource.contains("VideoFrameJumpTrackpadRoutingPolicy"))
        #expect(!gesturePolicySource.contains("TouchWidgetTrackpadPresentation"))
    }

    /// Source of one function body, from its signature to the first line that
    /// closes it at function indentation. Enough to prove ordering inside a
    /// single request path without pinning unrelated lines.
    private static func body(of signature: String, in source: String) throws -> String {
        let start = try #require(source.range(of: signature))
        let remainder = source[start.upperBound...]
        guard let end = remainder.range(of: "\n    }\n") else {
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
