import CoreGraphics
import Foundation
import Testing
@testable import Taption

struct KeyboardNavigationOverlayPolicyTests {
    /// IPHNUX1107: the keyboard overlay must not branch the canvas. An
    /// `if`/`else` gave the editor two identities, so the first text focus
    /// rebuilt the canvas and removed the focused field (keyboard dropped).
    @Test func keyboardOverlayKeepsOneCanvasIdentity() throws {
        let source = try String(
            contentsOf: URL(fileURLWithPath: #filePath)
                .deletingLastPathComponent()
                .deletingLastPathComponent()
                .deletingLastPathComponent()
                .appendingPathComponent("Taption/UI/Release/TimelinePlayheadOverlayComponents.swift"),
            encoding: .utf8
        )
        let start = try #require(source.range(of: "struct SubtitleEditorKeyboardOverlayModifier"))
        let end = try #require(source.range(of: "nonisolated enum EditorOutsideRectDismissLayoutPolicy"))
        let body = String(source[start.upperBound..<end.lowerBound])
        #expect(body.contains("content.ignoresSafeArea(.keyboard, edges: ignoresKeyboard ? .bottom : [])"))
        #expect(!body.contains("if ignoresKeyboard"))
    }

    @Test func hardwareKeyboardNeverRetainsStaleSoftwareKeyboardLayoutHeight() {
        #expect(
            KeyboardNavigationOverlayPolicy.retainedSoftwareKeyboardHeight(
                current: 420,
                isHardwareKeyboardActive: true
            ) == 0
        )
        #expect(
            KeyboardNavigationOverlayPolicy.retainedSoftwareKeyboardHeight(
                current: 0,
                isHardwareKeyboardActive: false
            ) == KeyboardNavigationOverlayPolicy.simulatedKeyboardHeight
        )
    }

    @Test func globalCanvasScrubKeepsHighPriorityWhileSoftwareKeyboardEditing() {
        #expect(
            GlobalCanvasScrubGesturePriorityPolicy.prefersHighPriority(
                isTimelineTextEditingOrPreservingKeyboard: false
            )
        )
        #expect(
            GlobalCanvasScrubGesturePriorityPolicy.prefersHighPriority(
                isTimelineTextEditingOrPreservingKeyboard: true
            )
        )
    }

    @Test func pencilEntrySubtitleEditorSessionOverridesStaleTimelineFocusFlag() {
        #expect(
            !KeyboardNavigationOverlayPolicy.shouldSuppressSubtitleEditorRowTextFocus(
                hasActiveTimelineEditingSession: false,
                hasActiveSubtitleEditorEditingSession: true,
                isTimelineTextFocusFlagSet: true,
                isPlaying: false,
                hasPlaybackEditingSuspension: false
            )
        )
        #expect(
            KeyboardNavigationOverlayPolicy.shouldSuppressSubtitleEditorRowTextFocus(
                hasActiveTimelineEditingSession: true,
                hasActiveSubtitleEditorEditingSession: true,
                isTimelineTextFocusFlagSet: true,
                isPlaying: false,
                hasPlaybackEditingSuspension: false
            )
        )
        #expect(
            KeyboardNavigationOverlayPolicy.shouldSuppressSubtitleEditorRowTextFocus(
                hasActiveTimelineEditingSession: false,
                hasActiveSubtitleEditorEditingSession: false,
                isTimelineTextFocusFlagSet: true,
                isPlaying: false,
                hasPlaybackEditingSuspension: false
            )
        )
        #expect(
            KeyboardNavigationOverlayPolicy.shouldSuppressSubtitleEditorRowTextFocus(
                hasActiveTimelineEditingSession: false,
                hasActiveSubtitleEditorEditingSession: true,
                isTimelineTextFocusFlagSet: false,
                isPlaying: true,
                hasPlaybackEditingSuspension: false
            )
        )
    }

    @Test func focusedTextViewDismantlePreparesRetentionExceptForTerminalHide() {
        #expect(
            KeyboardNavigationOverlayPolicy
                .shouldPrepareKeyboardRetentionBeforeTextInputDismantle(
                    isTextViewFirstResponder: true,
                    isParentFocused: true,
                    allowsFocusAcquisition: true,
                    hasPendingExplicitKeyboardHide: false,
                    suppressesSoftwareKeyboard: false
                )
        )
        #expect(
            !KeyboardNavigationOverlayPolicy
                .shouldPrepareKeyboardRetentionBeforeTextInputDismantle(
                    isTextViewFirstResponder: true,
                    isParentFocused: true,
                    allowsFocusAcquisition: true,
                    hasPendingExplicitKeyboardHide: true,
                    suppressesSoftwareKeyboard: false
                )
        )
        #expect(
            !KeyboardNavigationOverlayPolicy
                .shouldPrepareKeyboardRetentionBeforeTextInputDismantle(
                    isTextViewFirstResponder: false,
                    isParentFocused: true,
                    allowsFocusAcquisition: true,
                    hasPendingExplicitKeyboardHide: false,
                    suppressesSoftwareKeyboard: false
                )
        )
        #expect(
            !KeyboardNavigationOverlayPolicy
                .shouldPrepareKeyboardRetentionBeforeTextInputDismantle(
                    isTextViewFirstResponder: true,
                    isParentFocused: true,
                    allowsFocusAcquisition: true,
                    hasPendingExplicitKeyboardHide: false,
                    suppressesSoftwareKeyboard: true
                )
        )
    }

    @Test func focusedTimelineSubtitleIDRejectsExplicitTargetDuringSuppressionHideOrExistingFocus() {
        let explicitID = UUID()
        let editingID = UUID()

        #expect(
            KeyboardNavigationOverlayPolicy.focusedTimelineSubtitleID(
                explicitFocusTargetID: explicitID,
                editingSubtitleID: editingID,
                suppressesFocusAcquisition: true,
                hasPendingExplicitKeyboardHide: true,
                hasFocusedTextInputRegistration: true
            ) == nil
        )
    }

    @Test func focusedTimelineSubtitleIDUsesExplicitTargetWhenAcquisitionIsAllowed() {
        let explicitID = UUID()
        let editingID = UUID()

        #expect(
            KeyboardNavigationOverlayPolicy.focusedTimelineSubtitleID(
                explicitFocusTargetID: explicitID,
                editingSubtitleID: editingID,
                suppressesFocusAcquisition: false,
                hasPendingExplicitKeyboardHide: false,
                hasFocusedTextInputRegistration: false
            ) == explicitID
        )
    }

    @Test func focusedTimelineSubtitleIDFallsBackToEditingTargetWhenKeyboardNeedsReacquisition() {
        let editingID = UUID()

        #expect(
            KeyboardNavigationOverlayPolicy.focusedTimelineSubtitleID(
                explicitFocusTargetID: nil,
                editingSubtitleID: editingID,
                suppressesFocusAcquisition: false,
                hasPendingExplicitKeyboardHide: false,
                hasFocusedTextInputRegistration: false
            ) == editingID
        )
    }

    @Test func focusedTimelineSubtitleIDDoesNotFallbackDuringSuppressionHideOrExistingFocus() {
        let editingID = UUID()

        #expect(
            KeyboardNavigationOverlayPolicy.focusedTimelineSubtitleID(
                explicitFocusTargetID: nil,
                editingSubtitleID: editingID,
                suppressesFocusAcquisition: true,
                hasPendingExplicitKeyboardHide: false,
                hasFocusedTextInputRegistration: false
            ) == nil
        )
        #expect(
            KeyboardNavigationOverlayPolicy.focusedTimelineSubtitleID(
                explicitFocusTargetID: nil,
                editingSubtitleID: editingID,
                suppressesFocusAcquisition: false,
                hasPendingExplicitKeyboardHide: true,
                hasFocusedTextInputRegistration: false
            ) == nil
        )
        #expect(
            KeyboardNavigationOverlayPolicy.focusedTimelineSubtitleID(
                explicitFocusTargetID: nil,
                editingSubtitleID: editingID,
                suppressesFocusAcquisition: false,
                hasPendingExplicitKeyboardHide: false,
                hasFocusedTextInputRegistration: true
            ) == nil
        )
    }

    @Test func forcedModeParsingAcceptsEditorAndTimelineHandles() {
        #expect(KeyboardNavigationOverlayMode(forcedEnvironmentValue: "subtitleEditor") == .subtitleEditor)
        #expect(KeyboardNavigationOverlayMode(forcedEnvironmentValue: "timeline") == .timeline)
        #expect(KeyboardNavigationOverlayMode(forcedEnvironmentValue: "unknown") == nil)
    }

    @Test func subtitleTextFocusAdmissionRejectsDormantAndExplicitlyHiddenViews() {
        #expect(
            KeyboardNavigationOverlayPolicy.subtitleTextFocusAdmissionDecision(
                allowsFocusAcquisition: false,
                hasPendingExplicitKeyboardHide: false,
                isParentFocused: false
            ) == .rejectDisallowedAcquisition
        )
        #expect(
            KeyboardNavigationOverlayPolicy.subtitleTextFocusAdmissionDecision(
                allowsFocusAcquisition: true,
                hasPendingExplicitKeyboardHide: true,
                isParentFocused: false
            ) == .rejectExplicitKeyboardHide
        )
    }

    @Test func subtitleTextFocusAdmissionAcceptsFocusedOrRequestsDeliberateEntry() {
        #expect(
            KeyboardNavigationOverlayPolicy.subtitleTextFocusAdmissionDecision(
                allowsFocusAcquisition: true,
                hasPendingExplicitKeyboardHide: false,
                isParentFocused: true
            ) == .acceptExistingFocus
        )
        #expect(
            KeyboardNavigationOverlayPolicy.subtitleTextFocusAdmissionDecision(
                allowsFocusAcquisition: true,
                hasPendingExplicitKeyboardHide: false,
                isParentFocused: false
            ) == .requestEditorModeEntry
        )
    }

    #if false // Removed notification-inference policy regression fixture.
    @Test func keyboardHideFinalizesOnlyWhenEditingSessionAndInputTargetAreBothGone() {
        let segmentID = UUID()

        #expect(
            KeyboardNavigationOverlayPolicy.shouldFinalizeKeyboardHideWithoutEditingTarget(
                hasEditingSession: false,
                activeTextInputSegmentID: nil
            )
        )
        #expect(
            !KeyboardNavigationOverlayPolicy.shouldFinalizeKeyboardHideWithoutEditingTarget(
                hasEditingSession: true,
                activeTextInputSegmentID: nil
            )
        )
        #expect(
            !KeyboardNavigationOverlayPolicy.shouldFinalizeKeyboardHideWithoutEditingTarget(
                hasEditingSession: false,
                activeTextInputSegmentID: segmentID
            )
        )
    }
    #endif

    @Test func liveFirstResponderRepairsTransientParentFocusWithoutReenteringEditorMode() {
        #expect(
            KeyboardNavigationOverlayPolicy.subtitleTextFocusAdmissionDecision(
                allowsFocusAcquisition: true,
                hasPendingExplicitKeyboardHide: false,
                isParentFocused: false,
                isTextViewFirstResponder: true
            ) == .acceptExistingFocus
        )
        #expect(
            KeyboardNavigationOverlayPolicy.subtitleTextFocusAdmissionDecision(
                allowsFocusAcquisition: true,
                hasPendingExplicitKeyboardHide: true,
                isParentFocused: false,
                isTextViewFirstResponder: true
            ) == .rejectExplicitKeyboardHide
        )
    }

    @Test func timelineTextInputExistsOnlyForTimelineOwnedEditingSession() {
        let editingID = UUID()
        let otherID = UUID()

        #expect(
            KeyboardNavigationOverlayPolicy.shouldRenderTimelineTextInput(
                editingSubtitleID: editingID,
                segmentID: editingID,
                keyboardNavigationMode: .timeline
            )
        )
        #expect(
            !KeyboardNavigationOverlayPolicy.shouldRenderTimelineTextInput(
                editingSubtitleID: editingID,
                segmentID: editingID,
                keyboardNavigationMode: .subtitleEditor
            )
        )
        #expect(
            !KeyboardNavigationOverlayPolicy.shouldRenderTimelineTextInput(
                editingSubtitleID: editingID,
                segmentID: editingID,
                keyboardNavigationMode: nil
            )
        )
        #expect(
            !KeyboardNavigationOverlayPolicy.shouldRenderTimelineTextInput(
                editingSubtitleID: editingID,
                segmentID: otherID,
                keyboardNavigationMode: .timeline
            )
        )
    }

    @Test func textEditingTransferPreservesKeyboardForExistingEditingTarget() {
        #expect(
            KeyboardNavigationOverlayPolicy.shouldPreserveKeyboardForTextEditingTransfer(
                hasCurrentEditingTarget: true,
                controllerRoutesSpecialNavigationToTextEditing: false
            )
        )
    }

    @Test func textEditingTransferPreservesKeyboardForSpecialNavigationRouteWithoutEditingID() {
        #expect(
            KeyboardNavigationOverlayPolicy.shouldPreserveKeyboardForTextEditingTransfer(
                hasCurrentEditingTarget: false,
                controllerRoutesSpecialNavigationToTextEditing: true
            )
        )
        #expect(
            !KeyboardNavigationOverlayPolicy.shouldPreserveKeyboardForTextEditingTransfer(
                hasCurrentEditingTarget: false,
                controllerRoutesSpecialNavigationToTextEditing: false
            )
        )
    }

    @Test func sameSegmentTimelineBlurPreservedForRecentKeyboardTouchFromIpadLogShape() {
        let selectedID = UUID()

        #expect(
            KeyboardNavigationOverlayPolicy.shouldPreserveTimelineBlurForSameSegmentRefocus(
                selectedSubtitleID: selectedID,
                blurredSegmentID: selectedID,
                keyboardHeight: 403,
                keyboardHideBeganWithActiveTextInput: false,
                hadRecentTargetKeyboardPreservingTouch: false,
                hadAnyRecentKeyboardPreservingTouch: true,
                isEditingTimelineSegment: true
            )
        )
    }

    @Test func sameSegmentTimelineBlurPreservedForDelayedActiveTimelineEditingBlur() {
        let selectedID = UUID()

        #expect(
            KeyboardNavigationOverlayPolicy.shouldPreserveTimelineBlurForSameSegmentRefocus(
                selectedSubtitleID: selectedID,
                blurredSegmentID: selectedID,
                keyboardHeight: 0,
                keyboardHideBeganWithActiveTextInput: false,
                hadRecentTargetKeyboardPreservingTouch: false,
                hadAnyRecentKeyboardPreservingTouch: false,
                isEditingTimelineSegment: true
            )
        )
    }

    @Test func sameSegmentTimelineBlurNotPreservedWithoutRecentKeyboardTouchOrActiveSession() {
        let selectedID = UUID()

        #expect(
            !KeyboardNavigationOverlayPolicy.shouldPreserveTimelineBlurForSameSegmentRefocus(
                selectedSubtitleID: selectedID,
                blurredSegmentID: selectedID,
                keyboardHeight: 403,
                keyboardHideBeganWithActiveTextInput: false,
                hadRecentTargetKeyboardPreservingTouch: false,
                hadAnyRecentKeyboardPreservingTouch: false,
                isEditingTimelineSegment: false
            )
        )
    }

    @Test func sameSegmentTimelineBlurNotPreservedAfterKeyboardHideBegins() {
        let selectedID = UUID()

        #expect(
            !KeyboardNavigationOverlayPolicy.shouldPreserveTimelineBlurForSameSegmentRefocus(
                selectedSubtitleID: selectedID,
                blurredSegmentID: selectedID,
                keyboardHeight: 403,
                keyboardHideBeganWithActiveTextInput: true,
                hadRecentTargetKeyboardPreservingTouch: true,
                hadAnyRecentKeyboardPreservingTouch: true,
                isEditingTimelineSegment: true
            )
        )
    }

    @Test func sameSegmentTimelineBlurNotPreservedDuringExplicitKeyboardHideIntent() {
        let selectedID = UUID()

        #expect(
            !KeyboardNavigationOverlayPolicy.shouldPreserveTimelineBlurForSameSegmentRefocus(
                selectedSubtitleID: selectedID,
                blurredSegmentID: selectedID,
                keyboardHeight: 403,
                keyboardHideBeganWithActiveTextInput: false,
                hadRecentTargetKeyboardPreservingTouch: true,
                hadAnyRecentKeyboardPreservingTouch: true,
                isEditingTimelineSegment: true,
                hasPendingExplicitKeyboardHide: true
            )
        )
    }

    @Test func portraitIntegratedTouchWidgetRejectedWhenLandscapeLayoutIsActive() {
        #expect(
            !KeyboardNavigationOverlayPolicy.shouldUsePortraitIntegratedTouchWidget(
                padLandscapeLayoutIsActive: true,
                containerHeight: 834,
                subtitleSegmentsSurfaceWidth: 760,
                keyboardHeight: 403,
                preservesTimelineTextEditing: true
            )
        )
    }

    @Test func portraitIntegratedTouchWidgetAcceptedOnlyForPortraitEditing() {
        #expect(
            KeyboardNavigationOverlayPolicy.shouldUsePortraitIntegratedTouchWidget(
                padLandscapeLayoutIsActive: false,
                containerHeight: 1366,
                subtitleSegmentsSurfaceWidth: 1024,
                keyboardHeight: 420,
                preservesTimelineTextEditing: true
            )
        )

        #expect(
            !KeyboardNavigationOverlayPolicy.shouldUsePortraitIntegratedTouchWidget(
                padLandscapeLayoutIsActive: false,
                containerHeight: 1366,
                subtitleSegmentsSurfaceWidth: 1024,
                keyboardHeight: 0,
                preservesTimelineTextEditing: true
            )
        )
    }

    @Test func portraitIntegratedTouchWidgetKeepsHardwareKeyboardEditingOnIPad() {
        #expect(
            KeyboardNavigationOverlayPolicy.shouldUsePortraitIntegratedTouchWidget(
                padLandscapeLayoutIsActive: false,
                containerHeight: 1366,
                subtitleSegmentsSurfaceWidth: 1024,
                keyboardHeight: 0,
                preservesTimelineTextEditing: true,
                allowsHardwareKeyboardEditing: true
            )
        )

        #expect(
            !KeyboardNavigationOverlayPolicy.shouldUsePortraitIntegratedTouchWidget(
                padLandscapeLayoutIsActive: false,
                containerHeight: 1366,
                subtitleSegmentsSurfaceWidth: 1024,
                keyboardHeight: 0,
                preservesTimelineTextEditing: false,
                allowsHardwareKeyboardEditing: true
            )
        )
    }

    @Test func portraitIntegratedAutomationOverrideStillRequiresKeyboardEditing() {
        #expect(
            KeyboardNavigationOverlayPolicy.shouldUsePortraitIntegratedTouchWidget(
                padLandscapeLayoutIsActive: true,
                containerHeight: 820,
                subtitleSegmentsSurfaceWidth: 1180,
                keyboardHeight: 403,
                preservesTimelineTextEditing: true,
                forcesPortraitIntegratedMode: true
            )
        )

        #expect(
            !KeyboardNavigationOverlayPolicy.shouldUsePortraitIntegratedTouchWidget(
                padLandscapeLayoutIsActive: true,
                containerHeight: 820,
                subtitleSegmentsSurfaceWidth: 1180,
                keyboardHeight: 0,
                preservesTimelineTextEditing: true,
                forcesPortraitIntegratedMode: true
            )
        )

        #expect(
            !KeyboardNavigationOverlayPolicy.shouldUsePortraitIntegratedTouchWidget(
                padLandscapeLayoutIsActive: true,
                containerHeight: 820,
                subtitleSegmentsSurfaceWidth: 1180,
                keyboardHeight: 403,
                preservesTimelineTextEditing: false,
                forcesPortraitIntegratedMode: true
            )
        )
    }

    @Test func phoneOutsideKeyboardEditDismissOverlayOnlyCoversPhoneTextEditingAboveKeyboard() {
        let segmentID = UUID()

        #expect(
            KeyboardNavigationOverlayPolicy.shouldUsePhoneOutsideKeyboardEditDismissOverlay(
                baseMode: .phonePortrait,
                keyboardHeight: 336,
                isSubtitleEditorTextFocused: false,
                isTimelineSubtitleTextFocused: true,
                editingSubtitleEditorID: nil,
                editingTimelineSubtitleID: segmentID
            )
        )
        #expect(
            KeyboardNavigationOverlayPolicy.shouldUsePhoneOutsideKeyboardEditDismissOverlay(
                baseMode: .phonePortrait,
                keyboardHeight: 336,
                isSubtitleEditorTextFocused: false,
                isTimelineSubtitleTextFocused: false,
                editingSubtitleEditorID: nil,
                editingTimelineSubtitleID: segmentID
            )
        )
        #expect(
            !KeyboardNavigationOverlayPolicy.shouldUsePhoneOutsideKeyboardEditDismissOverlay(
                baseMode: .padPortraitIntegrated,
                keyboardHeight: 336,
                isSubtitleEditorTextFocused: false,
                isTimelineSubtitleTextFocused: true,
                editingSubtitleEditorID: nil,
                editingTimelineSubtitleID: segmentID
            )
        )
        #expect(
            !KeyboardNavigationOverlayPolicy.shouldUsePhoneOutsideKeyboardEditDismissOverlay(
                baseMode: .phonePortrait,
                keyboardHeight: 0,
                isSubtitleEditorTextFocused: false,
                isTimelineSubtitleTextFocused: true,
                editingSubtitleEditorID: nil,
                editingTimelineSubtitleID: segmentID
            )
        )
        #expect(
            !KeyboardNavigationOverlayPolicy.shouldUsePhoneOutsideKeyboardEditDismissOverlay(
                baseMode: .phonePortrait,
                keyboardHeight: 336,
                isSubtitleEditorTextFocused: false,
                isTimelineSubtitleTextFocused: false,
                editingSubtitleEditorID: nil,
                editingTimelineSubtitleID: nil
            )
        )
    }

    @Test func phoneOutsideKeyboardEditDismissFrameStopsAtKeyboardTop() throws {
        let frame = try #require(
            KeyboardNavigationOverlayPolicy.phoneOutsideKeyboardEditDismissFrame(
                containerSize: CGSize(width: 393, height: 852),
                keyboardHeight: 336
            )
        )

        #expect(frame.origin == .zero)
        #expect(frame.width == 393)
        #expect(frame.height == 516)
        #expect(
            KeyboardNavigationOverlayPolicy.phoneOutsideKeyboardEditDismissFrame(
                containerSize: CGSize(width: 393, height: 852),
                keyboardHeight: 80
            ) == nil
        )
        #expect(
            KeyboardNavigationOverlayPolicy.phoneOutsideKeyboardEditDismissFrame(
                containerSize: CGSize(width: 393, height: 852),
                keyboardHeight: 900
            ) == nil
        )
    }

    @Test func resolvedCenterKeepsMoveHandleAboveKeyboardBounds() {
        let container = CGSize(width: 1194, height: 834)
        let keyboardHeight: CGFloat = 320
        let center = KeyboardNavigationOverlayPolicy.resolvedCenter(
            preferred: CGPoint(x: 2000, y: 2000),
            in: container,
            keyboardHeight: keyboardHeight
        )

        #expect(center.x <= container.width - KeyboardNavigationOverlayPolicy.overlaySize.width / 2 - KeyboardNavigationOverlayPolicy.edgePadding)
        #expect(
            center.y <= container.height
                - keyboardHeight
                - KeyboardNavigationOverlayPolicy.centerDiameter / 2
                - KeyboardNavigationOverlayPolicy.bottomPadding
        )
    }

    @Test func normalArrowsStepToEdgeThenAdjacentSubtitleIncludingSilenceGaps() throws {
        let subA = SubtitleSegment(index: 1, start: 0, end: 1, text: "A")
        let gap = SubtitleSegment(index: 2, start: 1, end: 2, text: "", isGap: true)
        let subB = SubtitleSegment(index: 3, start: 2, end: 3, text: "B")
        let subtitles = [subA, gap, subB]

        // Forward traversal: A(15) -> A(29) -> gap(30) -> gap(59) -> B(60) -> B(89) -> B(89)
        var currentID = subA.id
        var frame = 15
        let downExpected: [(UUID, Int)] = [
            (subA.id, 29),
            (gap.id, 30),
            (gap.id, 59),
            (subB.id, 60),
            (subB.id, 89),
            (subB.id, 89)
        ]
        for (expectedID, expectedFrame) in downExpected {
            let target = try #require(KeyboardNavigationOverlayPolicy.currentSubtitleBoundaryTarget(
                in: subtitles, selectedID: currentID, activeID: currentID,
                currentFrame: frame, fps: 30, direction: .down
            ))
            #expect(target.segmentID == expectedID)
            #expect(target.frame == expectedFrame)
            currentID = target.segmentID
            frame = target.frame
        }

        // Reverse traversal: B(89) -> B(60) -> gap(59) -> gap(30) -> A(29) -> A(0) -> A(0)
        let upExpected: [(UUID, Int)] = [
            (subB.id, 60),
            (gap.id, 59),
            (gap.id, 30),
            (subA.id, 29),
            (subA.id, 0),
            (subA.id, 0)
        ]
        for (expectedID, expectedFrame) in upExpected {
            let target = try #require(KeyboardNavigationOverlayPolicy.currentSubtitleBoundaryTarget(
                in: subtitles, selectedID: currentID, activeID: currentID,
                currentFrame: frame, fps: 30, direction: .up
            ))
            #expect(target.segmentID == expectedID)
            #expect(target.frame == expectedFrame)
            currentID = target.segmentID
            frame = target.frame
        }
    }

    @Test func normalArrowsKeepExplicitSelectionAtTouchingSubtitleSeam() throws {
        let subtitles = [
            SubtitleSegment(index: 1, start: 0, end: 1, text: "Selected"),
            SubtitleSegment(index: 2, start: 1, end: 2, text: "Next")
        ]
        let upTarget = try #require(KeyboardNavigationOverlayPolicy.currentSubtitleBoundaryTarget(
            in: subtitles, selectedID: subtitles[0].id, activeID: subtitles[1].id,
            currentFrame: 30, fps: 30, direction: .up
        ))
        #expect(upTarget.segmentID == subtitles[0].id && upTarget.frame == 0)

        let firstDown = try #require(KeyboardNavigationOverlayPolicy.currentSubtitleBoundaryTarget(
            in: subtitles, selectedID: subtitles[0].id, activeID: subtitles[1].id,
            currentFrame: 30, fps: 30, direction: .down
        ))
        #expect(firstDown.segmentID == subtitles[0].id && firstDown.frame == 29)

        let secondDown = try #require(KeyboardNavigationOverlayPolicy.currentSubtitleBoundaryTarget(
            in: subtitles, selectedID: firstDown.segmentID, activeID: firstDown.segmentID,
            currentFrame: firstDown.frame, fps: 30, direction: .down
        ))
        #expect(secondDown.segmentID == subtitles[1].id && secondDown.frame == 30)
    }

    @Test func normalArrowsUseActiveOrPlayheadSubtitleWithoutInventingAnAdjacentTarget() throws {
        let subtitle = SubtitleSegment(index: 1, start: 2, end: 3, text: "Current")
        for selectedID in [Optional<UUID>.none, UUID()] {
            for activeID in [Optional<UUID>.none, subtitle.id] {
                let target = try #require(KeyboardNavigationOverlayPolicy.currentSubtitleBoundaryTarget(
                    in: [subtitle], selectedID: selectedID, activeID: activeID,
                    currentFrame: 75, fps: 30, direction: .up
                ))
                #expect(target.segmentID == subtitle.id)
                #expect(target.frame == 60)
            }
        }
        #expect(KeyboardNavigationOverlayPolicy.currentSubtitleBoundaryTarget(
            in: [subtitle], selectedID: nil, activeID: nil,
            currentFrame: 90, fps: 30, direction: .down
        ) == nil)
    }

    @Test func normalArrowsTreatSilenceGapsLikeEmptySubtitleSegments() throws {
        let prev = SubtitleSegment(index: 1, start: 0, end: 1, text: "Prev")
        let gap = SubtitleSegment(index: 2, start: 1, end: 2, text: "", isGap: true)
        let next = SubtitleSegment(index: 3, start: 2, end: 3, text: "Next")
        let subtitles = [prev, gap, next]

        let gapStart = try #require(KeyboardNavigationOverlayPolicy.currentSubtitleBoundaryTarget(
            in: subtitles, selectedID: gap.id, activeID: nil,
            currentFrame: 45, fps: 30, direction: .up
        ))
        #expect(gapStart.segmentID == gap.id && gapStart.frame == 30)

        let toPrev = try #require(KeyboardNavigationOverlayPolicy.currentSubtitleBoundaryTarget(
            in: subtitles, selectedID: gap.id, activeID: nil,
            currentFrame: 30, fps: 30, direction: .up
        ))
        #expect(toPrev.segmentID == prev.id && toPrev.frame == 29)

        let gapEnd = try #require(KeyboardNavigationOverlayPolicy.currentSubtitleBoundaryTarget(
            in: subtitles, selectedID: nil, activeID: nil,
            currentFrame: 45, fps: 30, direction: .down
        ))
        #expect(gapEnd.segmentID == gap.id && gapEnd.frame == 59)

        let toNext = try #require(KeyboardNavigationOverlayPolicy.currentSubtitleBoundaryTarget(
            in: subtitles, selectedID: gap.id, activeID: nil,
            currentFrame: 59, fps: 30, direction: .down
        ))
        #expect(toNext.segmentID == next.id && toNext.frame == 60)
    }

    @Test func normalArrowsUseExactFramesAtFractionalSourceRates() throws {
        for numerator in [30_000, 60_000] {
            let subtitle = SubtitleSegment(
                index: 1, start: 107_660.0 * 1_001 / Double(numerator),
                end: 107_669.0 * 1_001 / Double(numerator), text: "Final"
            )
            for (direction, frame) in [(KeyboardNavigationOverlayVerticalDirection.up, 107_660), (.down, 107_668)] {
                let target = try #require(KeyboardNavigationOverlayPolicy.currentSubtitleBoundaryTarget(
                    in: [subtitle], selectedID: subtitle.id, activeID: nil,
                    currentFrame: 107_665, fps: Double(numerator) / 1_001, direction: direction
                ))
                #expect(target.frame == frame)
            }
        }
    }

    @Test func normalArrowsKeepSingleFrameSubtitleInBoundsOrStepToNeighbors() throws {
        for start in [0, 29] {
            let subtitle = SubtitleSegment(
                index: 1, start: Double(start) / 30, end: Double(start + 1) / 30, text: "One frame"
            )
            for direction in [KeyboardNavigationOverlayVerticalDirection.up, .down] {
                let target = try #require(KeyboardNavigationOverlayPolicy.currentSubtitleBoundaryTarget(
                    in: [subtitle], selectedID: subtitle.id, activeID: nil,
                    currentFrame: start, fps: 30, direction: direction
                ))
                #expect(target.frame == start)
            }
        }

        let prev = SubtitleSegment(index: 1, start: 0, end: 1, text: "Prev")
        let single = SubtitleSegment(index: 2, start: 1, end: 31.0 / 30.0, text: "One")
        let next = SubtitleSegment(index: 3, start: 31.0 / 30.0, end: 2, text: "Next")
        let up = try #require(KeyboardNavigationOverlayPolicy.currentSubtitleBoundaryTarget(
            in: [prev, single, next], selectedID: single.id, activeID: nil,
            currentFrame: 30, fps: 30, direction: .up
        ))
        #expect(up.segmentID == prev.id && up.frame == 29)
        let down = try #require(KeyboardNavigationOverlayPolicy.currentSubtitleBoundaryTarget(
            in: [prev, single, next], selectedID: single.id, activeID: nil,
            currentFrame: 30, fps: 30, direction: .down
        ))
        #expect(down.segmentID == next.id && down.frame == 31)
    }

    @MainActor @Test func normalArrowSeekPublishesFrameAndSelectionAcrossGapWithoutChangingSubtitles() throws {
        let model = ContentViewModel(previewMode: false)
        model.videoState = VideoPresentationState(
            currentTime: 1.5, duration: 4, currentFrame: 45, totalFrames: 120,
            fps: 30, resolution: .zero, sourceName: "selected-boundary.mp4"
        )
        let prev = SubtitleSegment(index: 1, start: 0, end: 1, text: "Previous")
        let selected = SubtitleSegment(index: 2, start: 1, end: 2, text: "Selected")
        let gap = SubtitleSegment(index: 3, start: 2, end: 3, text: "", isGap: true)
        let next = SubtitleSegment(index: 4, start: 3, end: 4, text: "Next")
        let subtitles = [prev, selected, gap, next]
        model.subtitles = subtitles
        model.selectedSubtitleID = selected.id
        let steps: [(KeyboardNavigationOverlayVerticalDirection, UUID, Int)] = [
            (.down, selected.id, 59),
            (.down, gap.id, 60),
            (.down, gap.id, 89),
            (.down, next.id, 90),
            (.up, gap.id, 89),
            (.up, gap.id, 60),
            (.up, selected.id, 59),
            (.up, selected.id, 30),
            (.up, prev.id, 29)
        ]
        for (direction, expectedID, expectedFrame) in steps {
            let target = try #require(KeyboardNavigationOverlayPolicy.currentSubtitleBoundaryTarget(
                in: model.timelineSubtitles, selectedID: model.selectedSubtitleID,
                activeID: nil, currentFrame: model.videoState.currentFrame,
                fps: 30, direction: direction
            ))
            model.selectSubtitleAndSyncPlayback(target.segmentID, preferredFrame: target.frame)
            // No run-loop turn: the existing callback must publish both values.
            #expect(model.videoState.currentFrame == expectedFrame)
            #expect(model.selectedSubtitleID == expectedID)
            #expect(model.subtitles == subtitles)
        }
    }

    @Test func adjacentEditableSubtitleIncludesGapRows() {
        let subtitles = [
            SubtitleSegment(index: 1, start: 0, end: 1, text: "One"),
            SubtitleSegment(index: 2, start: 1, end: 2, text: "", isGap: true),
            SubtitleSegment(index: 3, start: 2, end: 3, text: "Two"),
            SubtitleSegment(index: 4, start: 3, end: 4, text: "Three")
        ]

        #expect(
            KeyboardNavigationOverlayPolicy.adjacentEditableSubtitleID(
                in: subtitles,
                currentID: subtitles[0].id,
                direction: .down
            ) == subtitles[1].id
        )
        #expect(
            KeyboardNavigationOverlayPolicy.adjacentEditableSubtitleID(
                in: subtitles,
                currentID: subtitles[2].id,
                direction: .up
            ) == subtitles[1].id
        )
    }

    @Test func nextClampedCenterIgnoresTinyMovementAndClampsLargeMovement() {
        let container = CGSize(width: 1024, height: 768)
        let origin = CGPoint(x: 512, y: 220)
        let keyboardHeight: CGFloat = 300

        #expect(
            KeyboardNavigationOverlayPolicy.nextClampedCenter(
                origin: origin,
                translation: CGSize(width: 0.005, height: 0.005),
                in: container,
                keyboardHeight: keyboardHeight
            ) == nil
        )

        let moved = KeyboardNavigationOverlayPolicy.nextClampedCenter(
            origin: origin,
            translation: CGSize(width: 900, height: 900),
            in: container,
            keyboardHeight: keyboardHeight
        )
        #expect(moved != nil)
        if let moved {
            #expect(moved.x <= container.width - KeyboardNavigationOverlayPolicy.overlaySize.width / 2 - KeyboardNavigationOverlayPolicy.edgePadding)
            #expect(
                moved.y <= container.height
                    - keyboardHeight
                    - KeyboardNavigationOverlayPolicy.centerDiameter / 2
                    - KeyboardNavigationOverlayPolicy.bottomPadding
            )
        }
    }

    @Test func nextClampedCenterUsesLowDeltaThresholdForRealtimeDrag() {
        let container = CGSize(width: 1024, height: 768)
        let origin = CGPoint(x: 512, y: 220)
        let moved = KeyboardNavigationOverlayPolicy.nextClampedCenter(
            origin: origin,
            translation: CGSize(width: 0.05, height: 0.05),
            in: container,
            keyboardHeight: 300
        )
        #expect(moved != nil)
    }

    @Test func timelineEditingUsesFixedTouchWidgetNavigationInsteadOfFloatingWindow() {
        let portrait = CGSize(width: 1024, height: 1366)
        let landscape = CGSize(width: 1366, height: 1024)

        #expect(
            KeyboardNavigationOverlayPolicy.usesFixedTouchWidgetNavigation(
                containerSize: portrait,
                keyboardHeight: 420,
                isTimelineEditing: true
            )
        )
        #expect(
            KeyboardNavigationOverlayPolicy.usesFixedTouchWidgetNavigation(
                containerSize: landscape,
                keyboardHeight: 420,
                isTimelineEditing: true
            )
        )
        #expect(
            KeyboardNavigationOverlayPolicy.usesFixedTouchWidgetNavigation(
                containerSize: portrait,
                keyboardHeight: 0,
                isTimelineEditing: true
            )
        )
        #expect(
            !KeyboardNavigationOverlayPolicy.usesFixedTouchWidgetNavigation(
                containerSize: portrait,
                keyboardHeight: 420,
                isTimelineEditing: false
            )
        )
    }

    @Test func fixedTouchWidgetSideClampsToTrackpadHeight() {
        let compact = KeyboardNavigationOverlayPolicy.fixedTouchWidgetSide(availableHeight: 120)
        let roomy = KeyboardNavigationOverlayPolicy.fixedTouchWidgetSide(availableHeight: 280)
        let tiny = KeyboardNavigationOverlayPolicy.fixedTouchWidgetSide(availableHeight: 60)

        #expect(compact == 100)
        #expect(roomy == KeyboardNavigationOverlayPolicy.fixedWidgetMaximumSide)
        #expect(tiny == KeyboardNavigationOverlayPolicy.fixedWidgetMinimumSide)
        #expect(
            KeyboardNavigationOverlayPolicy.fixedTouchWidgetArrowDiameter(side: compact) < compact / 2
        )
        #expect(
            KeyboardNavigationOverlayPolicy.fixedTouchWidgetCenterDiameter(side: compact) < compact / 2
        )
    }

    @Test func portraitFixedAnchorKeepsLegacyFloatingFallbackOppositeTrackpadToolColumn() {
        let container = CGSize(width: 1024, height: 1366)
        let keyboardHeight: CGFloat = 420
        let leftAnchor = KeyboardNavigationOverlayPolicy.fixedHorizontalAnchor(
            in: container,
            trackpadToolColumnSide: .right
        )
        let rightAnchor = KeyboardNavigationOverlayPolicy.fixedHorizontalAnchor(
            in: container,
            trackpadToolColumnSide: .left
        )

        let leftCenter = KeyboardNavigationOverlayPolicy.resolvedCenter(
            preferred: CGPoint(x: container.width - 1, y: 100),
            in: container,
            keyboardHeight: keyboardHeight,
            fixedHorizontalAnchor: leftAnchor
        )
        let rightCenter = KeyboardNavigationOverlayPolicy.resolvedCenter(
            preferred: CGPoint(x: 1, y: 100),
            in: container,
            keyboardHeight: keyboardHeight,
            fixedHorizontalAnchor: rightAnchor
        )

        #expect(leftCenter.x == KeyboardNavigationOverlayPolicy.overlaySize.width / 2 + KeyboardNavigationOverlayPolicy.edgePadding)
        #expect(rightCenter.x == container.width - KeyboardNavigationOverlayPolicy.overlaySize.width / 2 - KeyboardNavigationOverlayPolicy.edgePadding)
    }

    @Test func landscapeFloatingButtonsKeepMovableDefaultSide() {
        let container = CGSize(width: 1366, height: 1024)

        #expect(
            KeyboardNavigationOverlayPolicy.fixedHorizontalAnchor(
                in: container,
                trackpadToolColumnSide: .right
            ) == nil
        )
    }

    @Test func resolvedCenterAvoidsSubtitleSegmentSurfaceWhenPreferredCenterIntersectsIt() {
        let container = CGSize(width: 1194, height: 834)
        let subtitleSegmentsFrame = CGRect(x: 180, y: 520, width: 760, height: 180)
        let center = KeyboardNavigationOverlayPolicy.resolvedCenter(
            preferred: CGPoint(x: 860, y: 610),
            in: container,
            keyboardHeight: 0,
            avoiding: subtitleSegmentsFrame
        )
        let overlayRect = CGRect(
            x: center.x - KeyboardNavigationOverlayPolicy.overlaySize.width / 2,
            y: center.y - KeyboardNavigationOverlayPolicy.overlaySize.height / 2,
            width: KeyboardNavigationOverlayPolicy.overlaySize.width,
            height: KeyboardNavigationOverlayPolicy.overlaySize.height
        )

        #expect(!overlayRect.intersects(subtitleSegmentsFrame))
    }

    @Test func moveDragArmsOnlyAfterHalfSecondLongPress() {
        #expect(KeyboardNavigationOverlayPolicy.moveArmLongPressDuration == 0.3)
        #expect(!KeyboardNavigationOverlayPolicy.isMoveDragArmed(pressDuration: 0.29))
        #expect(KeyboardNavigationOverlayPolicy.isMoveDragArmed(pressDuration: 0.3))
        #expect(KeyboardNavigationOverlayPolicy.isMoveDragArmed(pressDuration: 0.75))
    }

    @Test func timelineLayoutUsesSameFourWayPadAsSegmentEditing() {
        let placements = KeyboardNavigationOverlayPolicy.controlPlacements(for: .timeline)

        #expect(placements.count == 4)
        #expect(placements[0].kind == .up)
        #expect(placements[1].kind == .down)
        #expect(placements[2].kind == .left)
        #expect(placements[3].kind == .right)
        #expect(placements[0].center.y == KeyboardNavigationOverlayPolicy.arrowDiameter / 2)
        #expect(placements[1].center.y == KeyboardNavigationOverlayPolicy.overlaySize.height - KeyboardNavigationOverlayPolicy.arrowDiameter / 2)
        #expect(placements[2].center.y == KeyboardNavigationOverlayPolicy.overlaySize.height / 2)
        #expect(placements[3].center.y == KeyboardNavigationOverlayPolicy.overlaySize.height / 2)
    }

    @Test func subtitleEditorLayoutPlacesUpAndDownButtonsInDiamondCrossLayout() {
        let placements = KeyboardNavigationOverlayPolicy.controlPlacements(for: .subtitleEditor)

        #expect(placements.count == 4)
        #expect(placements[0].kind == .up)
        #expect(placements[1].kind == .down)
        #expect(placements[2].kind == .left)
        #expect(placements[3].kind == .right)
        #expect(placements[0].center.y == KeyboardNavigationOverlayPolicy.arrowDiameter / 2)
        #expect(placements[1].center.y == KeyboardNavigationOverlayPolicy.overlaySize.height - KeyboardNavigationOverlayPolicy.arrowDiameter / 2)
        #expect(placements[2].center.y == KeyboardNavigationOverlayPolicy.overlaySize.height / 2)
        #expect(placements[3].center.y == KeyboardNavigationOverlayPolicy.overlaySize.height / 2)
    }

    @Test func subtitleEditorTouchSafeRectsCoverFullControlFramesAndCenterHandle() {
        let center = CGPoint(x: 500, y: 300)
        let rects = KeyboardNavigationOverlayPolicy.touchSafeRects(for: .subtitleEditor, center: center)

        #expect(rects.count == 5)
        #expect(rects[0].width == KeyboardNavigationOverlayPolicy.arrowDiameter + KeyboardNavigationOverlayPolicy.controlTouchSafeExpansion * 2)
        #expect(rects[0].height == KeyboardNavigationOverlayPolicy.arrowDiameter + KeyboardNavigationOverlayPolicy.controlTouchSafeExpansion * 2)
        #expect(rects[0].contains(CGPoint(x: center.x, y: center.y - KeyboardNavigationOverlayPolicy.overlaySize.height / 2 + KeyboardNavigationOverlayPolicy.arrowDiameter / 2)))
        #expect(rects[4].width == KeyboardNavigationOverlayPolicy.centerDiameter + KeyboardNavigationOverlayPolicy.controlTouchSafeExpansion * 2)
        #expect(rects[4].height == KeyboardNavigationOverlayPolicy.centerDiameter + KeyboardNavigationOverlayPolicy.controlTouchSafeExpansion * 2)
        #expect(rects[4].contains(center))
    }

    @Test func timelineTouchSafeRectsCoverSegmentJumpButtonsAndCursorButtons() {
        let center = CGPoint(x: 640, y: 420)
        let rects = KeyboardNavigationOverlayPolicy.touchSafeRects(for: .timeline, center: center)
        let overlayOrigin = CGPoint(
            x: center.x - KeyboardNavigationOverlayPolicy.overlaySize.width / 2,
            y: center.y - KeyboardNavigationOverlayPolicy.overlaySize.height / 2
        )
        let placements = KeyboardNavigationOverlayPolicy.controlPlacements(for: .timeline)

        #expect(rects.count == 5)
        for index in 0..<4 {
            let placement = placements[index]
            let absoluteCenter = CGPoint(
                x: overlayOrigin.x + placement.center.x,
                y: overlayOrigin.y + placement.center.y
            )
            #expect(rects[index].contains(absoluteCenter))
        }
        #expect(rects[4].contains(center))
    }

    @Test func resolvedFocusContextUsesRegisteredModeWhenNoLiveSessionExists() {
        let context = KeyboardNavigationOverlayPolicy.resolvedFocusContext(
            forcedMode: nil,
            activeRegisteredMode: .subtitleEditor,
            forceKeyboardLayout: false,
            isSubtitleEditorTextFocused: false,
            editingSubtitleEditorID: nil,
            isTimelineSubtitleTextFocused: false,
            editingTimelineSubtitleID: nil,
            keyboardHeight: 320
        )

        #expect(context == .subtitleEditor)
    }

    @Test func resolvedFocusContextKeepsLiveSubtitleEditorAboveStaleTimelineRegistration() {
        let context = KeyboardNavigationOverlayPolicy.resolvedFocusContext(
            forcedMode: nil,
            activeRegisteredMode: .timeline,
            forceKeyboardLayout: false,
            isSubtitleEditorTextFocused: true,
            editingSubtitleEditorID: UUID(),
            isTimelineSubtitleTextFocused: false,
            editingTimelineSubtitleID: nil,
            keyboardHeight: 320
        )

        #expect(context == .subtitleEditor)
    }

    @Test func resolvedFocusContextKeepsLiveTimelineAboveStaleSubtitleEditorRegistration() {
        let context = KeyboardNavigationOverlayPolicy.resolvedFocusContext(
            forcedMode: nil,
            activeRegisteredMode: .subtitleEditor,
            forceKeyboardLayout: false,
            isSubtitleEditorTextFocused: false,
            editingSubtitleEditorID: nil,
            isTimelineSubtitleTextFocused: true,
            editingTimelineSubtitleID: UUID(),
            keyboardHeight: 320
        )

        #expect(context == .timeline)
    }

    @Test func resolvedFocusContextKeepsTimelineEditingBeforeKeyboardFrameArrives() {
        let context = KeyboardNavigationOverlayPolicy.resolvedFocusContext(
            forcedMode: nil,
            activeRegisteredMode: nil,
            forceKeyboardLayout: false,
            isSubtitleEditorTextFocused: false,
            editingSubtitleEditorID: nil,
            isTimelineSubtitleTextFocused: false,
            editingTimelineSubtitleID: UUID(),
            keyboardHeight: 0
        )

        #expect(context == .timeline)
    }

    @Test func keyboardSafeAreaIgnoreRuleAlsoCoversTimelineSubtitleEditing() {
        #expect(
            KeyboardNavigationOverlayPolicy.shouldIgnoreKeyboardSafeAreaDuringTextEditing(
                isSubtitleEditorTextFocused: false,
                editingSubtitleEditorID: nil,
                isTimelineSubtitleTextFocused: true,
                editingTimelineSubtitleID: nil
            )
        )
        #expect(
            KeyboardNavigationOverlayPolicy.shouldIgnoreKeyboardSafeAreaDuringTextEditing(
                isSubtitleEditorTextFocused: false,
                editingSubtitleEditorID: nil,
                isTimelineSubtitleTextFocused: false,
                editingTimelineSubtitleID: UUID()
            )
        )
        #expect(
            !KeyboardNavigationOverlayPolicy.shouldIgnoreKeyboardSafeAreaDuringTextEditing(
                isSubtitleEditorTextFocused: false,
                editingSubtitleEditorID: nil,
                isTimelineSubtitleTextFocused: false,
                editingTimelineSubtitleID: nil
            )
        )
    }

    @Test func subtitleSegmentsKeyboardLiftFollowsOnlyTimelineSubtitleEditing() {
        #expect(
            KeyboardNavigationOverlayPolicy.subtitleSegmentsKeyboardLiftInset(
                keyboardHeight: 320,
                isSubtitleEditorTextFocused: false,
                editingSubtitleEditorID: nil,
                isTimelineSubtitleTextFocused: true,
                editingTimelineSubtitleID: nil
            ) == 320
        )
        #expect(
            KeyboardNavigationOverlayPolicy.subtitleSegmentsKeyboardLiftInset(
                keyboardHeight: 320,
                isSubtitleEditorTextFocused: false,
                editingSubtitleEditorID: nil,
                isTimelineSubtitleTextFocused: false,
                editingTimelineSubtitleID: UUID()
            ) == 320
        )
        #expect(
            KeyboardNavigationOverlayPolicy.subtitleSegmentsKeyboardLiftInset(
                keyboardHeight: 320,
                isSubtitleEditorTextFocused: true,
                editingSubtitleEditorID: nil,
                isTimelineSubtitleTextFocused: false,
                editingTimelineSubtitleID: nil
            ) == 0
        )
        #expect(
            KeyboardNavigationOverlayPolicy.subtitleSegmentsKeyboardLiftInset(
                keyboardHeight: 0,
                isSubtitleEditorTextFocused: false,
                editingSubtitleEditorID: nil,
                isTimelineSubtitleTextFocused: true,
                editingTimelineSubtitleID: UUID()
            ) == 0
        )
    }

    /// hardware-keyboard-inline-subtitle-edit-mode acceptance, on the exact
    /// function that renders the lift: with a hardware keyboard connected the OS
    /// only ever raises a low accessory/shortcut bar (<=80pt), which must NOT
    /// lift the subtitle track, while a real software keyboard (>80pt) must.
    /// The existing lift test only probes 0 and 320 — this pins the low-but-
    /// nonzero accessory-bar band (1...80) and the 80/81 boundary that separates
    /// "hardware present, no synthetic lift" from "software keyboard, lift".
    @Test func subtitleSegmentsKeyboardLiftSuppressedForHardwareAccessoryBarHeights() {
        let editingID = UUID()
        // Hardware accessory-bar band + boundary: no lift.
        for accessoryBarHeight in [CGFloat(1), 40, 55, 80] {
            #expect(
                KeyboardNavigationOverlayPolicy.subtitleSegmentsKeyboardLiftInset(
                    keyboardHeight: accessoryBarHeight,
                    isSubtitleEditorTextFocused: false,
                    editingSubtitleEditorID: nil,
                    isTimelineSubtitleTextFocused: false,
                    editingTimelineSubtitleID: editingID
                ) == 0
            )
        }
        // Just past the boundary and full software keyboard: lift == height.
        for softwareKeyboardHeight in [CGFloat(81), 216, 320] {
            #expect(
                KeyboardNavigationOverlayPolicy.subtitleSegmentsKeyboardLiftInset(
                    keyboardHeight: softwareKeyboardHeight,
                    isSubtitleEditorTextFocused: false,
                    editingSubtitleEditorID: nil,
                    isTimelineSubtitleTextFocused: false,
                    editingTimelineSubtitleID: editingID
                ) == softwareKeyboardHeight
            )
        }
    }

    /// Pairs the lift-geometry check above with the preservation seam at the
    /// same accessory-bar height: a hardware keyboard reporting a mid-band
    /// height (55pt) while a timeline subtitle is being edited must keep the
    /// inline editing session (yellow cursor) rather than dismiss it. Existing
    /// coverage only exercised 0 and 80; this fills the interior of the band.
    #if false // Removed notification-inference policy regression fixture.
    @Test func hardwareKeyboardAccessoryBarHeightPreservesInlineEditingSession() {
        #expect(
            !KeyboardNavigationOverlayPolicy.shouldDismissEditingOnSoftwareKeyboardHide(
                keyboardHeight: 55,
                isHardwareKeyboardActive: true,
                isFloatingNavigationInteractionActive: false,
                isKeyboardRetentionActive: false,
                isKeyboardPersistenceLocked: false,
                hasPendingSubtitleEditorTransfer: false,
                isBlockingFocusAcquisitionForKeyboardHide: false,
                isSubtitleEditorTextFocused: false,
                isTimelineSubtitleTextFocused: false,
                editingSubtitleEditorID: nil,
                editingTimelineSubtitleID: UUID()
            )
        )
    }
    #endif

    @Test func subtitleSegmentsKeyboardLiftMovesTrackFrameAboveKeyboard() {
        let frame = CGRect(x: 24, y: 520, width: 900, height: 210)
        let trackHeight: CGFloat = 72
        let lifted = KeyboardNavigationOverlayPolicy.subtitleSegmentsKeyboardLiftedFrame(
            frame,
            topReservedHeight: 72,
            containerHeight: 800,
            keyboardHeight: 320,
            focusedVisibleHeight: trackHeight,
            isSubtitleEditorTextFocused: false,
            editingSubtitleEditorID: nil,
            isTimelineSubtitleTextFocused: false,
            editingTimelineSubtitleID: UUID()
        )

        #expect(lifted.minX == frame.minX)
        #expect(lifted.width == frame.width)
        #expect(lifted.height == trackHeight)
        #expect(lifted.minY + trackHeight == 480)
        #expect(lifted.maxY == 480)
    }

    @Test func subtitleSegmentsKeyboardLiftClampsAtTopReservedHeight() {
        let frame = CGRect(x: 24, y: 180, width: 900, height: 210)
        let lifted = KeyboardNavigationOverlayPolicy.subtitleSegmentsKeyboardLiftedFrame(
            frame,
            topReservedHeight: 72,
            containerHeight: 500,
            keyboardHeight: 320,
            focusedVisibleHeight: 120,
            isSubtitleEditorTextFocused: false,
            editingSubtitleEditorID: nil,
            isTimelineSubtitleTextFocused: true,
            editingTimelineSubtitleID: nil
        )

        #expect(lifted.minY == 72)
    }

    @Test func subtitleEditorKeyboardClampKeepsTopPanelWhenItDoesNotIntersectKeyboard() {
        let frame = CGRect(x: 0, y: 150, width: 980, height: 520)
        let clamped = KeyboardNavigationOverlayPolicy.subtitleEditorKeyboardClampedFrame(
            frame,
            topReservedHeight: 120,
            containerHeight: 1366,
            keyboardHeight: 620
        )

        #expect(clamped == frame)
    }

    @Test func subtitleEditorKeyboardClampShrinksOnlyWhenPanelIntersectsKeyboard() {
        let frame = CGRect(x: 0, y: 500, width: 980, height: 400)
        let clamped = KeyboardNavigationOverlayPolicy.subtitleEditorKeyboardClampedFrame(
            frame,
            topReservedHeight: 80,
            containerHeight: 1000,
            keyboardHeight: 360
        )

        #expect(clamped.minY == frame.minY)
        #expect(clamped.height == 132)
        #expect(clamped.maxY == 632)
    }

    #if false // Removed notification-inference policy regression fixtures.
    /// ipad-keyboard-spurious-popup-stuck-dismissal: the keyboard-persistence
    /// LOCK guard must protect LOCK/continuous editing from a spurious dismissal
    /// on a software-keyboard hide notification. The baseline below
    /// (`softwareKeyboardHideDismissesOnlyActiveTextEditingSessions`, first case)
    /// dismisses (`true`) for an active editing session at height 320 with the
    /// lock off; flipping ONLY `isKeyboardPersistenceLocked` to true must make it
    /// NOT dismiss. The lock was previously only exercised together with
    /// `isSubtitleEditorTextFocused: true`, which also returns false, so the
    /// lock's own effect was never isolated — this pins the L619-621 guard.
    @Test func keyboardPersistenceLockAlonePreventsSpuriousDismissal() {
        #expect(
            !KeyboardNavigationOverlayPolicy.shouldDismissEditingOnSoftwareKeyboardHide(
                keyboardHeight: 320,
                isFloatingNavigationInteractionActive: false,
                isKeyboardRetentionActive: false,
                isKeyboardPersistenceLocked: true,
                hasPendingSubtitleEditorTransfer: false,
                isBlockingFocusAcquisitionForKeyboardHide: false,
                isSubtitleEditorTextFocused: false,
                isTimelineSubtitleTextFocused: false,
                editingSubtitleEditorID: UUID(),
                editingTimelineSubtitleID: nil
            )
        )
    }

    @Test func emptyDocumentTimelineBypassesSyntheticGapKeyboardRetention() {
        let timelineEditingID = UUID()

        #expect(
            KeyboardNavigationOverlayPolicy.shouldDismissEmptyTimelineEditingOnKeyboardHide(
                timelineSubtitleCount: 0,
                editingSubtitleEditorID: nil,
                editingTimelineSubtitleID: timelineEditingID
            )
        )
        #expect(
            KeyboardNavigationOverlayPolicy.shouldDismissEmptyTimelineEditingOnKeyboardHide(
                timelineSubtitleCount: 0,
                editingSubtitleEditorID: UUID(),
                editingTimelineSubtitleID: nil
            )
        )
        #expect(
            !KeyboardNavigationOverlayPolicy.shouldDismissEmptyTimelineEditingOnKeyboardHide(
                timelineSubtitleCount: 1,
                editingSubtitleEditorID: nil,
                editingTimelineSubtitleID: timelineEditingID
            )
        )
        #expect(
            !KeyboardNavigationOverlayPolicy.shouldDismissEmptyTimelineEditingOnKeyboardHide(
                timelineSubtitleCount: 0,
                editingSubtitleEditorID: nil,
                editingTimelineSubtitleID: nil
            )
        )
    }

    /// The empty-timeline hatch's sibling for a gap in a POPULATED timeline.
    /// A gap's input surface is the hidden retention field, so
    /// `keyboardRetentionInputSegmentID` stays armed for the whole gap edit and
    /// `isUserInitiatedKeyboardHide` reads it as "the keyboard must survive" —
    /// with nothing on the hide path able to clear it.
    @Test func gapEditingInPopulatedTimelineStillDismissesOnUserHide() {
        let gapID = UUID()

        enum Surface { case timeline, editor }

        func evaluate(
            surface: Surface = .timeline,
            isEditingGapSegment: Bool = true,
            keyboardRetentionInputSegmentID: UUID? = nil,
            focusAcquisitionShieldSegmentID: UUID? = nil,
            hasPendingSubtitleEditorTransfer: Bool = false,
            isFloatingNavigationInteractionActive: Bool = false,
            isBoundaryDragKeyboardPreservationActive: Bool = false,
            isKeyboardPersistenceLocked: Bool = false
        ) -> Bool {
            KeyboardNavigationOverlayPolicy.shouldDismissGapEditingOnKeyboardHide(
                isEditingGapSegment: isEditingGapSegment,
                keyboardRetentionInputSegmentID: keyboardRetentionInputSegmentID ?? gapID,
                editingSubtitleEditorID: surface == .editor ? gapID : nil,
                editingTimelineSubtitleID: surface == .timeline ? gapID : nil,
                focusAcquisitionShieldSegmentID: focusAcquisitionShieldSegmentID,
                hasPendingSubtitleEditorTransfer: hasPendingSubtitleEditorTransfer,
                isFloatingNavigationInteractionActive: isFloatingNavigationInteractionActive,
                isBoundaryDragKeyboardPreservationActive: isBoundaryDragKeyboardPreservationActive,
                isKeyboardPersistenceLocked: isKeyboardPersistenceLocked
            )
        }

        // The bug: a settled gap edit must dismiss on the first hide press.
        #expect(evaluate())
        // ...on either surface — the subtitle editor is where editingSubtitleEditorID
        // is the non-nil one.
        #expect(evaluate(surface: .editor))

        // Not a gap — the ordinary text-view path owns that hide.
        #expect(!evaluate(isEditingGapSegment: false))

        // Retention armed for a DIFFERENT segment is a real transfer in flight:
        // this is the identity check that makes the hatch a hatch, not a hole.
        #expect(!evaluate(keyboardRetentionInputSegmentID: UUID()))

        // Entering a gap arms the focus shield FOR the gap and nothing ever
        // releases it (a gap has no text view to arrive). Gating on that shield
        // is what would make this hatch dead code, so a shield on the gap itself
        // must NOT block...
        #expect(evaluate(focusAcquisitionShieldSegmentID: gapID))
        // ...while a shield on a different segment is a live acquisition and does.
        #expect(!evaluate(focusAcquisitionShieldSegmentID: UUID()))

        // Every genuine in-flight signal still blocks.
        #expect(!evaluate(hasPendingSubtitleEditorTransfer: true))
        #expect(!evaluate(isFloatingNavigationInteractionActive: true))
        #expect(!evaluate(isBoundaryDragKeyboardPreservationActive: true))
        #expect(!evaluate(isKeyboardPersistenceLocked: true))
    }

    @Test func softwareKeyboardHideDismissesOnlyActiveTextEditingSessions() {
        #expect(
            KeyboardNavigationOverlayPolicy.shouldDismissEditingOnSoftwareKeyboardHide(
                keyboardHeight: 320,
                isFloatingNavigationInteractionActive: false,
                isKeyboardRetentionActive: false,
                isKeyboardPersistenceLocked: false,
                hasPendingSubtitleEditorTransfer: false,
                isBlockingFocusAcquisitionForKeyboardHide: false,
                isSubtitleEditorTextFocused: false,
                isTimelineSubtitleTextFocused: false,
                editingSubtitleEditorID: UUID(),
                editingTimelineSubtitleID: nil
            )
        )
        #expect(
            KeyboardNavigationOverlayPolicy.shouldDismissEditingOnSoftwareKeyboardHide(
                keyboardHeight: 320,
                isFloatingNavigationInteractionActive: false,
                isKeyboardRetentionActive: false,
                isKeyboardPersistenceLocked: false,
                hasPendingSubtitleEditorTransfer: false,
                isBlockingFocusAcquisitionForKeyboardHide: false,
                isSubtitleEditorTextFocused: false,
                isTimelineSubtitleTextFocused: false,
                editingSubtitleEditorID: nil,
                editingTimelineSubtitleID: UUID()
            )
        )
        #expect(
            KeyboardNavigationOverlayPolicy.shouldDismissEditingOnSoftwareKeyboardHide(
                keyboardHeight: 0,
                isFloatingNavigationInteractionActive: false,
                isKeyboardRetentionActive: false,
                isKeyboardPersistenceLocked: false,
                hasPendingSubtitleEditorTransfer: false,
                isBlockingFocusAcquisitionForKeyboardHide: false,
                isSubtitleEditorTextFocused: false,
                isTimelineSubtitleTextFocused: false,
                editingSubtitleEditorID: UUID(),
                editingTimelineSubtitleID: nil
            )
        )
        #expect(
            !KeyboardNavigationOverlayPolicy.shouldDismissEditingOnSoftwareKeyboardHide(
                keyboardHeight: 320,
                isFloatingNavigationInteractionActive: true,
                isKeyboardRetentionActive: false,
                isKeyboardPersistenceLocked: false,
                hasPendingSubtitleEditorTransfer: false,
                isBlockingFocusAcquisitionForKeyboardHide: false,
                isSubtitleEditorTextFocused: false,
                isTimelineSubtitleTextFocused: false,
                editingSubtitleEditorID: UUID(),
                editingTimelineSubtitleID: nil
            )
        )
        #expect(
            KeyboardNavigationOverlayPolicy.shouldDismissEditingOnSoftwareKeyboardHide(
                keyboardHeight: 320,
                isFloatingNavigationInteractionActive: false,
                isKeyboardRetentionActive: false,
                isKeyboardPersistenceLocked: false,
                hasPendingSubtitleEditorTransfer: false,
                isBlockingFocusAcquisitionForKeyboardHide: true,
                hasPendingExplicitKeyboardHide: true,
                isSubtitleEditorTextFocused: false,
                isTimelineSubtitleTextFocused: false,
                editingSubtitleEditorID: UUID(),
                editingTimelineSubtitleID: nil
            )
        )
        #expect(
            !KeyboardNavigationOverlayPolicy.shouldDismissEditingOnSoftwareKeyboardHide(
                keyboardHeight: 320,
                isFloatingNavigationInteractionActive: false,
                isKeyboardRetentionActive: false,
                isKeyboardPersistenceLocked: false,
                hasPendingSubtitleEditorTransfer: true,
                isBlockingFocusAcquisitionForKeyboardHide: false,
                isSubtitleEditorTextFocused: false,
                isTimelineSubtitleTextFocused: false,
                editingSubtitleEditorID: UUID(),
                editingTimelineSubtitleID: nil
            )
        )
        #expect(
            !KeyboardNavigationOverlayPolicy.shouldDismissEditingOnSoftwareKeyboardHide(
                keyboardHeight: 320,
                isFloatingNavigationInteractionActive: false,
                isKeyboardRetentionActive: false,
                isKeyboardPersistenceLocked: false,
                hasPendingSubtitleEditorTransfer: false,
                isBlockingFocusAcquisitionForKeyboardHide: false,
                isSubtitleEditorTextFocused: false,
                isTimelineSubtitleTextFocused: false,
                editingSubtitleEditorID: nil,
                editingTimelineSubtitleID: nil
            )
        )
        #expect(
            !KeyboardNavigationOverlayPolicy.shouldDismissEditingOnSoftwareKeyboardHide(
                keyboardHeight: 320,
                isFloatingNavigationInteractionActive: false,
                isKeyboardRetentionActive: false,
                isKeyboardPersistenceLocked: false,
                hasPendingSubtitleEditorTransfer: false,
                isBlockingFocusAcquisitionForKeyboardHide: false,
                isSubtitleEditorTextFocused: true,
                isTimelineSubtitleTextFocused: false,
                editingSubtitleEditorID: UUID(),
                editingTimelineSubtitleID: nil
            )
        )
        #expect(
            !KeyboardNavigationOverlayPolicy.shouldDismissEditingOnSoftwareKeyboardHide(
                keyboardHeight: 320,
                isFloatingNavigationInteractionActive: false,
                isKeyboardRetentionActive: false,
                isKeyboardPersistenceLocked: false,
                hasPendingSubtitleEditorTransfer: false,
                isBlockingFocusAcquisitionForKeyboardHide: false,
                isSubtitleEditorTextFocused: false,
                isTimelineSubtitleTextFocused: true,
                editingSubtitleEditorID: nil,
                editingTimelineSubtitleID: UUID()
            )
        )
        #expect(
            !KeyboardNavigationOverlayPolicy.shouldDismissEditingOnSoftwareKeyboardHide(
                keyboardHeight: 320,
                isFloatingNavigationInteractionActive: false,
                isKeyboardRetentionActive: false,
                isKeyboardPersistenceLocked: false,
                hasPendingSubtitleEditorTransfer: false,
                isBlockingFocusAcquisitionForKeyboardHide: true,
                isSubtitleEditorTextFocused: false,
                isTimelineSubtitleTextFocused: false,
                editingSubtitleEditorID: UUID(),
                editingTimelineSubtitleID: nil
            )
        )
        #expect(
            !KeyboardNavigationOverlayPolicy.shouldDismissEditingOnSoftwareKeyboardHide(
                keyboardHeight: 320,
                isFloatingNavigationInteractionActive: false,
                isKeyboardRetentionActive: false,
                isKeyboardPersistenceLocked: false,
                hasPendingSubtitleEditorTransfer: false,
                isBlockingFocusAcquisitionForKeyboardHide: true,
                hasRecentKeyboardPreservingTouch: true,
                isSubtitleEditorTextFocused: false,
                isTimelineSubtitleTextFocused: false,
                editingSubtitleEditorID: UUID(),
                editingTimelineSubtitleID: nil
            )
        )
        #expect(
            !KeyboardNavigationOverlayPolicy.shouldDismissEditingOnSoftwareKeyboardHide(
                keyboardHeight: 320,
                isFloatingNavigationInteractionActive: false,
                isKeyboardRetentionActive: true,
                isKeyboardPersistenceLocked: false,
                hasPendingSubtitleEditorTransfer: false,
                isBlockingFocusAcquisitionForKeyboardHide: true,
                isSubtitleEditorTextFocused: false,
                isTimelineSubtitleTextFocused: false,
                editingSubtitleEditorID: UUID(),
                editingTimelineSubtitleID: nil
            )
        )
        #expect(
            !KeyboardNavigationOverlayPolicy.shouldDismissEditingOnSoftwareKeyboardHide(
                keyboardHeight: 320,
                isFloatingNavigationInteractionActive: false,
                isKeyboardRetentionActive: false,
                isKeyboardPersistenceLocked: true,
                hasPendingSubtitleEditorTransfer: false,
                isBlockingFocusAcquisitionForKeyboardHide: false,
                isSubtitleEditorTextFocused: true,
                isTimelineSubtitleTextFocused: false,
                editingSubtitleEditorID: UUID(),
                editingTimelineSubtitleID: nil
            )
        )
    }

    @Test func hardwareKeyboardZeroHeightNotificationPreservesInlineEditingSession() {
        #expect(
            !KeyboardNavigationOverlayPolicy.shouldDismissEditingOnSoftwareKeyboardHide(
                keyboardHeight: 0,
                isHardwareKeyboardActive: true,
                isFloatingNavigationInteractionActive: false,
                isKeyboardRetentionActive: false,
                isKeyboardPersistenceLocked: false,
                hasPendingSubtitleEditorTransfer: false,
                isBlockingFocusAcquisitionForKeyboardHide: false,
                isSubtitleEditorTextFocused: false,
                isTimelineSubtitleTextFocused: false,
                editingSubtitleEditorID: nil,
                editingTimelineSubtitleID: UUID()
            )
        )
        #expect(
            !KeyboardNavigationOverlayPolicy.shouldDismissEditingOnSoftwareKeyboardHide(
                keyboardHeight: 80,
                isHardwareKeyboardActive: true,
                isFloatingNavigationInteractionActive: false,
                isKeyboardRetentionActive: false,
                isKeyboardPersistenceLocked: false,
                hasPendingSubtitleEditorTransfer: false,
                isBlockingFocusAcquisitionForKeyboardHide: false,
                isSubtitleEditorTextFocused: false,
                isTimelineSubtitleTextFocused: false,
                editingSubtitleEditorID: UUID(),
                editingTimelineSubtitleID: nil
            )
        )
        #expect(
            KeyboardNavigationOverlayPolicy.shouldDismissEditingOnSoftwareKeyboardHide(
                keyboardHeight: 0,
                isHardwareKeyboardActive: true,
                isFloatingNavigationInteractionActive: false,
                isKeyboardRetentionActive: false,
                isKeyboardPersistenceLocked: false,
                hasPendingSubtitleEditorTransfer: false,
                isBlockingFocusAcquisitionForKeyboardHide: false,
                hasPendingExplicitKeyboardHide: true,
                isSubtitleEditorTextFocused: false,
                isTimelineSubtitleTextFocused: false,
                editingSubtitleEditorID: nil,
                editingTimelineSubtitleID: UUID()
            )
        )
        #expect(
            KeyboardNavigationOverlayPolicy.shouldDismissEditingOnSoftwareKeyboardHide(
                keyboardHeight: 120,
                isHardwareKeyboardActive: true,
                isFloatingNavigationInteractionActive: false,
                isKeyboardRetentionActive: false,
                isKeyboardPersistenceLocked: false,
                hasPendingSubtitleEditorTransfer: false,
                isBlockingFocusAcquisitionForKeyboardHide: false,
                isSubtitleEditorTextFocused: false,
                isTimelineSubtitleTextFocused: false,
                editingSubtitleEditorID: nil,
                editingTimelineSubtitleID: UUID()
            )
        )
    }

    @Test func softwareKeyboardDidHideAlwaysFinalizesAnActiveEditingSession() {
        #expect(
            KeyboardNavigationOverlayPolicy.shouldFinalizeEditingOnSoftwareKeyboardDidHide(
                isKeyboardRetentionActive: false,
                isKeyboardPersistenceLocked: false,
                hasPendingSubtitleEditorTransfer: false,
                isBlockingFocusAcquisitionForKeyboardHide: false,
                hasActiveTextInputRegistration: false,
                keyboardHideBeganWithActiveTextInput: true,
                editingSubtitleEditorID: UUID(),
                editingTimelineSubtitleID: nil
            )
        )
        #expect(
            KeyboardNavigationOverlayPolicy.shouldFinalizeEditingOnSoftwareKeyboardDidHide(
                isKeyboardRetentionActive: false,
                isKeyboardPersistenceLocked: false,
                hasPendingSubtitleEditorTransfer: false,
                isBlockingFocusAcquisitionForKeyboardHide: false,
                hasActiveTextInputRegistration: false,
                keyboardHideBeganWithActiveTextInput: true,
                editingSubtitleEditorID: nil,
                editingTimelineSubtitleID: UUID()
            )
        )
        #expect(
            KeyboardNavigationOverlayPolicy.shouldFinalizeEditingOnSoftwareKeyboardDidHide(
                isKeyboardRetentionActive: false,
                isKeyboardPersistenceLocked: false,
                hasPendingSubtitleEditorTransfer: false,
                isBlockingFocusAcquisitionForKeyboardHide: false,
                hasActiveTextInputRegistration: false,
                keyboardHideBeganWithActiveTextInput: false,
                editingSubtitleEditorID: UUID(),
                editingTimelineSubtitleID: nil
            )
        )
        #expect(
            KeyboardNavigationOverlayPolicy.shouldFinalizeEditingOnSoftwareKeyboardDidHide(
                isKeyboardRetentionActive: true,
                isKeyboardPersistenceLocked: false,
                hasPendingSubtitleEditorTransfer: false,
                isBlockingFocusAcquisitionForKeyboardHide: false,
                hasActiveTextInputRegistration: false,
                keyboardHideBeganWithActiveTextInput: true,
                editingSubtitleEditorID: UUID(),
                editingTimelineSubtitleID: nil
            )
        )
        #expect(
            KeyboardNavigationOverlayPolicy.shouldFinalizeEditingOnSoftwareKeyboardDidHide(
                isKeyboardRetentionActive: false,
                isKeyboardPersistenceLocked: false,
                hasPendingSubtitleEditorTransfer: true,
                isBlockingFocusAcquisitionForKeyboardHide: false,
                hasActiveTextInputRegistration: false,
                keyboardHideBeganWithActiveTextInput: true,
                editingSubtitleEditorID: UUID(),
                editingTimelineSubtitleID: nil
            )
        )
        #expect(
            !KeyboardNavigationOverlayPolicy.shouldFinalizeEditingOnSoftwareKeyboardDidHide(
                isKeyboardRetentionActive: false,
                isKeyboardPersistenceLocked: false,
                hasPendingSubtitleEditorTransfer: false,
                isBlockingFocusAcquisitionForKeyboardHide: false,
                hasActiveTextInputRegistration: false,
                keyboardHideBeganWithActiveTextInput: true,
                editingSubtitleEditorID: nil,
                editingTimelineSubtitleID: nil
            )
        )
        #expect(
            KeyboardNavigationOverlayPolicy.shouldFinalizeEditingOnSoftwareKeyboardDidHide(
                isKeyboardRetentionActive: true,
                isKeyboardPersistenceLocked: true,
                hasPendingSubtitleEditorTransfer: true,
                isBlockingFocusAcquisitionForKeyboardHide: true,
                hasActiveTextInputRegistration: false,
                keyboardHideBeganWithActiveTextInput: false,
                hasEditingSession: true,
                editingSubtitleEditorID: nil,
                editingTimelineSubtitleID: nil
            )
        )
        #expect(
            KeyboardNavigationOverlayPolicy.shouldFinalizeEditingOnSoftwareKeyboardDidHide(
                isKeyboardRetentionActive: false,
                isKeyboardPersistenceLocked: false,
                hasPendingSubtitleEditorTransfer: false,
                isBlockingFocusAcquisitionForKeyboardHide: true,
                hasActiveTextInputRegistration: false,
                keyboardHideBeganWithActiveTextInput: true,
                editingSubtitleEditorID: UUID(),
                editingTimelineSubtitleID: nil
            )
        )
        #expect(
            KeyboardNavigationOverlayPolicy.shouldFinalizeEditingOnSoftwareKeyboardDidHide(
                isKeyboardRetentionActive: false,
                isKeyboardPersistenceLocked: false,
                hasPendingSubtitleEditorTransfer: false,
                isBlockingFocusAcquisitionForKeyboardHide: false,
                hasActiveTextInputRegistration: true,
                keyboardHideBeganWithActiveTextInput: true,
                editingSubtitleEditorID: UUID(),
                editingTimelineSubtitleID: nil
            )
        )
        #expect(
            KeyboardNavigationOverlayPolicy.shouldFinalizeEditingOnSoftwareKeyboardDidHide(
                isKeyboardRetentionActive: false,
                isKeyboardPersistenceLocked: true,
                hasPendingSubtitleEditorTransfer: false,
                isBlockingFocusAcquisitionForKeyboardHide: false,
                hasActiveTextInputRegistration: false,
                keyboardHideBeganWithActiveTextInput: true,
                editingSubtitleEditorID: UUID(),
                editingTimelineSubtitleID: nil
            )
        )
    }

    @Test func hardwareKeyboardDidHideNotificationDoesNotFinalizeInlineEditingWithoutExplicitHide() {
        #expect(
            !KeyboardNavigationOverlayPolicy.shouldFinalizeEditingOnSoftwareKeyboardDidHide(
                isHardwareKeyboardActive: true,
                isKeyboardRetentionActive: false,
                isKeyboardPersistenceLocked: false,
                hasPendingSubtitleEditorTransfer: false,
                isBlockingFocusAcquisitionForKeyboardHide: false,
                hasActiveTextInputRegistration: false,
                keyboardHideBeganWithActiveTextInput: true,
                keyboardWasVisibleDuringTextEditingSession: true,
                editingSubtitleEditorID: nil,
                editingTimelineSubtitleID: UUID()
            )
        )
        #expect(
            KeyboardNavigationOverlayPolicy.shouldFinalizeEditingOnSoftwareKeyboardDidHide(
                isHardwareKeyboardActive: true,
                isKeyboardRetentionActive: false,
                isKeyboardPersistenceLocked: false,
                hasPendingSubtitleEditorTransfer: false,
                isBlockingFocusAcquisitionForKeyboardHide: false,
                hasPendingExplicitKeyboardHide: true,
                hasActiveTextInputRegistration: true,
                keyboardHideBeganWithActiveTextInput: false,
                keyboardWasVisibleDuringTextEditingSession: true,
                editingSubtitleEditorID: nil,
                editingTimelineSubtitleID: UUID()
            )
        )
    }

    @Test func softwareKeyboardDidHideFinalizesPendingExplicitHideAfterFocusStateDrift() {
        #expect(
            KeyboardNavigationOverlayPolicy.shouldFinalizeEditingOnSoftwareKeyboardDidHide(
                isKeyboardRetentionActive: false,
                isKeyboardPersistenceLocked: false,
                hasPendingSubtitleEditorTransfer: false,
                isBlockingFocusAcquisitionForKeyboardHide: true,
                hasPendingExplicitKeyboardHide: true,
                hasActiveTextInputRegistration: true,
                keyboardHideBeganWithActiveTextInput: false,
                editingSubtitleEditorID: nil,
                editingTimelineSubtitleID: UUID()
            )
        )
    }

    @Test func softwareKeyboardDidHideFinalizesDespiteRetainedResponderState() {
        #expect(
            KeyboardNavigationOverlayPolicy.shouldFinalizeEditingOnSoftwareKeyboardDidHide(
                isKeyboardRetentionActive: false,
                isKeyboardPersistenceLocked: false,
                hasPendingSubtitleEditorTransfer: false,
                isBlockingFocusAcquisitionForKeyboardHide: false,
                hasActiveTextInputRegistration: false,
                keyboardHideBeganWithActiveTextInput: false,
                keyboardWasVisibleDuringTextEditingSession: true,
                editingSubtitleEditorID: nil,
                editingTimelineSubtitleID: UUID()
            )
        )

        #expect(
            KeyboardNavigationOverlayPolicy.shouldFinalizeEditingOnSoftwareKeyboardDidHide(
                isKeyboardRetentionActive: true,
                isKeyboardPersistenceLocked: true,
                hasPendingSubtitleEditorTransfer: false,
                isBlockingFocusAcquisitionForKeyboardHide: true,
                hasActiveTextInputRegistration: true,
                keyboardHideBeganWithActiveTextInput: false,
                keyboardWasVisibleDuringTextEditingSession: true,
                editingSubtitleEditorID: nil,
                editingTimelineSubtitleID: UUID()
            )
        )
    }
    #endif

    @Test func landscapeNormalRecoveryAfterKeyboardDismissalPrefersLiveTextStateOverTransientFocus() {
        #expect(
            KeyboardNavigationOverlayPolicy.shouldUseLandscapeNormalAfterKeyboardDismissal(
                baseMode: .padLandscape,
                hasEditingSession: true,
                routesTextNavigation: false,
                hasActiveTextInputRegistration: false,
                hasPendingExplicitKeyboardHide: false,
                isKeyboardRetentionActive: false,
                isSubtitleEditorTextFocused: false,
                isTimelineSubtitleTextFocused: false,
                keyboardHeight: 0
            )
        )
        #expect(
            !KeyboardNavigationOverlayPolicy.shouldUseLandscapeNormalAfterKeyboardDismissal(
                baseMode: .padLandscape,
                hasEditingSession: true,
                routesTextNavigation: true,
                hasActiveTextInputRegistration: true,
                hasPendingExplicitKeyboardHide: false,
                isKeyboardRetentionActive: false,
                isSubtitleEditorTextFocused: false,
                isTimelineSubtitleTextFocused: false,
                keyboardHeight: 0
            )
        )
        #expect(
            !KeyboardNavigationOverlayPolicy.shouldUseLandscapeNormalAfterKeyboardDismissal(
                baseMode: .padLandscape,
                hasEditingSession: true,
                routesTextNavigation: false,
                hasActiveTextInputRegistration: false,
                hasPendingExplicitKeyboardHide: false,
                isKeyboardRetentionActive: false,
                isSubtitleEditorTextFocused: false,
                isTimelineSubtitleTextFocused: false,
                keyboardHeight: 320
            )
        )
        #expect(
            !KeyboardNavigationOverlayPolicy.shouldUseLandscapeNormalAfterKeyboardDismissal(
                baseMode: .padPortraitIntegrated,
                hasEditingSession: true,
                routesTextNavigation: false,
                hasActiveTextInputRegistration: false,
                hasPendingExplicitKeyboardHide: false,
                isKeyboardRetentionActive: false,
                isSubtitleEditorTextFocused: false,
                isTimelineSubtitleTextFocused: false,
                keyboardHeight: 0
            )
        )
    }

    @Test func landscapeNormalRecoveryAfterExplicitKeyboardHideAllowsResidualFocusDriftOnlyWhenRetentionIsGone() {
        #expect(
            KeyboardNavigationOverlayPolicy.shouldUseLandscapeNormalAfterKeyboardDismissal(
                baseMode: .padLandscape,
                hasEditingSession: true,
                routesTextNavigation: true,
                hasActiveTextInputRegistration: true,
                hasPendingExplicitKeyboardHide: true,
                isKeyboardRetentionActive: false,
                isSubtitleEditorTextFocused: true,
                isTimelineSubtitleTextFocused: true,
                keyboardHeight: 0
            )
        )
        #expect(
            !KeyboardNavigationOverlayPolicy.shouldUseLandscapeNormalAfterKeyboardDismissal(
                baseMode: .padLandscape,
                hasEditingSession: true,
                routesTextNavigation: true,
                hasActiveTextInputRegistration: true,
                hasPendingExplicitKeyboardHide: true,
                isKeyboardRetentionActive: true,
                isSubtitleEditorTextFocused: true,
                isTimelineSubtitleTextFocused: true,
                keyboardHeight: 0
            )
        )
    }

    #if false // Removed notification-inference policy characterization fixtures.
    // MARK: - hardware-keyboard-inline-subtitle-edit-mode characterization
    //
    // The two blocks below lock the CURRENT behavior of
    // `shouldDismissEditingOnSoftwareKeyboardHide` (source L604-647) and
    // `shouldFinalizeEditingOnSoftwareKeyboardDidHide` (source L690-715) across
    // the full cross-product of the keyboard-policy dimensions:
    //   isHardwareKeyboardActive x keyboardHeight {0,44,80,300}
    //     x editing x isKeyboardRetentionActive x hasPendingExplicitKeyboardHide
    // with every other parameter pinned to a documented baseline. These are
    // characterization (regression) tests: the expected outputs are derived by
    // reading the source as it stands today, NOT a desired change.
    //
    // Shared mapping:
    //   * editing == true  -> editingSubtitleEditorID = UUID(), editingTimelineSubtitleID = nil
    //   * editing == false -> both editing IDs nil
    //
    // shouldDismiss fixed baseline:
    //   isFloatingNavigationInteractionActive=false, isKeyboardPersistenceLocked=false,
    //   hasPendingSubtitleEditorTransfer=false, isBlockingFocusAcquisitionForKeyboardHide=false,
    //   hasRecentKeyboardPreservingTouch=false, isSubtitleEditorTextFocused=false,
    //   isTimelineSubtitleTextFocused=false.
    //   Derived note: under this baseline isKeyboardRetentionActive is INERT for
    //   shouldDismiss. Retention is consumed only by
    //   shouldPreserveKeyboardHideForNavigationFocus, which ignores it and
    //   early-returns false whenever isBlockingFocusAcquisitionForKeyboardHide is
    //   false. The cross-product still varies retention to lock that inertness.
    //
    // shouldFinalize fixed baseline:
    //   isKeyboardPersistenceLocked=false, hasPendingSubtitleEditorTransfer=false,
    //   isBlockingFocusAcquisitionForKeyboardHide=false, hasActiveTextInputRegistration=false,
    //   keyboardHideBeganWithActiveTextInput=true, keyboardWasVisibleDuringTextEditingSession=false.
    //   shouldFinalize takes no keyboardHeight parameter; the height dimension is
    //   looped for parity, which locks its independence from height.

    private func characterizationDismissBaseline(
        isHardwareKeyboardActive: Bool,
        keyboardHeight: CGFloat,
        editing: Bool,
        isKeyboardRetentionActive: Bool,
        hasPendingExplicitKeyboardHide: Bool
    ) -> Bool {
        KeyboardNavigationOverlayPolicy.shouldDismissEditingOnSoftwareKeyboardHide(
            keyboardHeight: keyboardHeight,
            isHardwareKeyboardActive: isHardwareKeyboardActive,
            isFloatingNavigationInteractionActive: false,
            isKeyboardRetentionActive: isKeyboardRetentionActive,
            isKeyboardPersistenceLocked: false,
            hasPendingSubtitleEditorTransfer: false,
            isBlockingFocusAcquisitionForKeyboardHide: false,
            hasRecentKeyboardPreservingTouch: false,
            hasPendingExplicitKeyboardHide: hasPendingExplicitKeyboardHide,
            isSubtitleEditorTextFocused: false,
            isTimelineSubtitleTextFocused: false,
            editingSubtitleEditorID: editing ? UUID() : nil,
            editingTimelineSubtitleID: nil
        )
    }

    /// Hand-transcribed mirror of `shouldDismissEditingOnSoftwareKeyboardHide`
    /// under the fixed baseline above.
    private func expectedDismiss(
        isHardwareKeyboardActive: Bool,
        keyboardHeight: CGFloat,
        editing: Bool,
        hasPendingExplicitKeyboardHide: Bool
    ) -> Bool {
        if hasPendingExplicitKeyboardHide {
            return editing
        }
        if isHardwareKeyboardActive, keyboardHeight <= 80, editing {
            return false
        }
        return editing
    }

    @Test func shouldDismissEditingCharacterizationAcrossKeyboardPolicyCrossProduct() {
        for isHardwareKeyboardActive in [false, true] {
            for keyboardHeight in [CGFloat(0), 44, 80, 300] {
                for editing in [false, true] {
                    for isKeyboardRetentionActive in [false, true] {
                        for hasPendingExplicitKeyboardHide in [false, true] {
                            let actual = characterizationDismissBaseline(
                                isHardwareKeyboardActive: isHardwareKeyboardActive,
                                keyboardHeight: keyboardHeight,
                                editing: editing,
                                isKeyboardRetentionActive: isKeyboardRetentionActive,
                                hasPendingExplicitKeyboardHide: hasPendingExplicitKeyboardHide
                            )
                            #expect(
                                actual == expectedDismiss(
                                    isHardwareKeyboardActive: isHardwareKeyboardActive,
                                    keyboardHeight: keyboardHeight,
                                    editing: editing,
                                    hasPendingExplicitKeyboardHide: hasPendingExplicitKeyboardHide
                                )
                            )
                        }
                    }
                }
            }
        }
    }

    private func characterizationFinalizeBaseline(
        isHardwareKeyboardActive: Bool,
        editing: Bool,
        isKeyboardRetentionActive: Bool,
        hasPendingExplicitKeyboardHide: Bool
    ) -> Bool {
        KeyboardNavigationOverlayPolicy.shouldFinalizeEditingOnSoftwareKeyboardDidHide(
            isHardwareKeyboardActive: isHardwareKeyboardActive,
            isKeyboardRetentionActive: isKeyboardRetentionActive,
            isKeyboardPersistenceLocked: false,
            hasPendingSubtitleEditorTransfer: false,
            isBlockingFocusAcquisitionForKeyboardHide: false,
            hasPendingExplicitKeyboardHide: hasPendingExplicitKeyboardHide,
            hasActiveTextInputRegistration: false,
            keyboardHideBeganWithActiveTextInput: true,
            keyboardWasVisibleDuringTextEditingSession: false,
            editingSubtitleEditorID: editing ? UUID() : nil,
            editingTimelineSubtitleID: nil
        )
    }

    /// Hand-transcribed mirror of `shouldFinalizeEditingOnSoftwareKeyboardDidHide`
    /// under the fixed baseline above. With `keyboardHideBeganWithActiveTextInput`
    /// pinned true the result reduces to: hardware is tolerated only with an
    /// explicit hide, and an active editing session must be present. Retention
    /// is deliberately ignored after UIKit confirms the keyboard is hidden.
    private func expectedFinalize(
        isHardwareKeyboardActive: Bool,
        editing: Bool,
        isKeyboardRetentionActive: Bool,
        hasPendingExplicitKeyboardHide: Bool
    ) -> Bool {
        _ = isKeyboardRetentionActive
        return (!isHardwareKeyboardActive || hasPendingExplicitKeyboardHide)
            && editing
    }

    @Test func shouldFinalizeEditingCharacterizationAcrossKeyboardPolicyCrossProduct() {
        for isHardwareKeyboardActive in [false, true] {
            for keyboardHeight in [CGFloat(0), 44, 80, 300] {
                _ = keyboardHeight // shouldFinalize takes no height; looped for parity.
                for editing in [false, true] {
                    for isKeyboardRetentionActive in [false, true] {
                        for hasPendingExplicitKeyboardHide in [false, true] {
                            let actual = characterizationFinalizeBaseline(
                                isHardwareKeyboardActive: isHardwareKeyboardActive,
                                editing: editing,
                                isKeyboardRetentionActive: isKeyboardRetentionActive,
                                hasPendingExplicitKeyboardHide: hasPendingExplicitKeyboardHide
                            )
                            #expect(
                                actual == expectedFinalize(
                                    isHardwareKeyboardActive: isHardwareKeyboardActive,
                                    editing: editing,
                                    isKeyboardRetentionActive: isKeyboardRetentionActive,
                                    hasPendingExplicitKeyboardHide: hasPendingExplicitKeyboardHide
                                )
                            )
                        }
                    }
                }
            }
        }
    }
    #endif
}
