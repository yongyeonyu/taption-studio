import CoreGraphics
import Foundation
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
        #expect(popupSource.contains("DispatchWorkItem { cancel(originalFrame) }"))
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
        #expect(confirmBody.contains("pendingTrackpadCancel?.cancel()"))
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
        // must not roll the playhead back over that result.
        #expect(editorSource.contains(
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
