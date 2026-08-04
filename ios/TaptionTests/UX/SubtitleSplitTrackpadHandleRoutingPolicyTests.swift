import CoreGraphics
import Foundation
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

    @Test func routingGateClaimsOnlyDragsAndOnlyWhileTheSplitDialogIsPresented() {
        #expect(
            SubtitleSplitTrackpadHandleRoutingPolicy.route(
                isSplitDialogPresented: true,
                input: .drag
            ) == .splitHandle
        )
        // The dialog's own tap contracts stay put: single tap cancels, double
        // tap confirms, and the two-finger gestures keep their shipped meaning.
        #expect(
            SubtitleSplitTrackpadHandleRoutingPolicy.route(
                isSplitDialogPresented: true,
                input: .tap
            ) == .shippedTrackpadContract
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
        #expect(!trackpadSource.contains("confirmSubtitleSplit"))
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
