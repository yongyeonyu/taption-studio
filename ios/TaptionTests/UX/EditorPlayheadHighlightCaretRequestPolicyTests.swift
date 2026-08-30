import Foundation
import Testing
@testable import Taption

/// 659 regression suite: "편집모드에서 하이라이트는 움직이는데 캐럿이 없다."
///
/// The live navigation sync (`…DuringPlayheadNavigation`) moved the editing
/// target to `.keyboardRetained` and suppressed the text transfer for EVERY
/// caller, while the caret acquisition lived only on the scrub-release commit
/// (`…AfterPlayheadScrub`) with two callers. Any highlight change that did not
/// pass through that release callback therefore moved the chrome with no caret
/// behind it. Device evidence: `navigation_target_synced_without_focus_transfer`
/// 9 occurrences vs 4 on the commit side, and `caret_restore_requested_after_playback`
/// 0 occurrences in the 654 log.
///
/// The suppression is legitimate only while a gesture is in flight. These tests
/// pin the decision policy and the four owner contracts it encodes.
struct EditorPlayheadHighlightCaretRequestPolicyTests {

    // MARK: - Contract ①: a settled highlight change requests the caret

    @Test func settledHighlightOnSpokenSegmentRequestsDocumentEndCaret() {
        let decision = PlayheadHighlightCaretRequestPolicy.decision(
            ownership: .settledHighlightChange,
            isPlaying: false,
            hasEditableTarget: true
        )
        #expect(decision == .requestDocumentEndCaret)
        #expect(decision.requestsCaret)
        #expect(decision.suppressionReason.isEmpty)
    }

    // MARK: - Contract: a gap under the playhead places NO caret

    @Test func settledHighlightInGapRequestsNoCaret() {
        let decision = PlayheadHighlightCaretRequestPolicy.decision(
            ownership: .settledHighlightChange,
            isPlaying: false,
            hasEditableTarget: false
        )
        #expect(!decision.requestsCaret)
        #expect(decision == .suppressed(reason: PlayheadHighlightCaretRequestPolicy.gapSuppressionReason))
        #expect(decision.suppressionReason == "gap")
    }

    // MARK: - Contract ④: a live drag keeps the existing suppression

    @Test func liveDragKeepsTheExistingSuppression() {
        for hasEditableTarget in [true, false] {
            let decision = PlayheadHighlightCaretRequestPolicy.decision(
                ownership: .scrubGestureCommit,
                isPlaying: false,
                hasEditableTarget: hasEditableTarget
            )
            #expect(!decision.requestsCaret)
            #expect(decision.suppressionReason == "live_drag")
        }
    }

    // MARK: - Contract ②: playback hides the cursor

    @Test func playbackKeepsTheCursorHidden() {
        for ownership in [
            PlayheadHighlightCaretOwnership.settledHighlightChange,
            PlayheadHighlightCaretOwnership.scrubGestureCommit
        ] {
            let decision = PlayheadHighlightCaretRequestPolicy.decision(
                ownership: ownership,
                isPlaying: true,
                hasEditableTarget: true
            )
            #expect(!decision.requestsCaret)
            #expect(decision.suppressionReason == "playing")
        }
    }

    /// The three suppression reasons are the log vocabulary the owner's next
    /// device log is read with. Renaming one silently blinds that read.
    @Test func suppressionReasonsAreTheThreeNamedRoutes() {
        #expect(PlayheadHighlightCaretRequestPolicy.playbackSuppressionReason == "playing")
        #expect(PlayheadHighlightCaretRequestPolicy.liveDragSuppressionReason == "live_drag")
        #expect(PlayheadHighlightCaretRequestPolicy.gapSuppressionReason == "gap")
    }

    // MARK: - Every caller declares which side owns the caret

    @Test func everySyncCallerDeclaresItsCaretOwnership() throws {
        let keyboardSource = try Self.sourceFile(
            "Taption/UI/Release/EditorCanvasView+Keyboard.swift"
        )
        let navigationSource = try Self.sourceFile(
            "Taption/UI/Release/NormalMode/EditorCanvasView+NormalTimelineNavigation.swift"
        )

        // No default value: a new caller cannot inherit the old blanket
        // suppression by staying silent.
        let signature = try Self.sourceSlice(
            keyboardSource,
            from: "func synchronizeTimelineEditingTargetDuringPlayheadNavigation(",
            to: "let _ = logKeyboardLifecycleFunction()"
        )
        #expect(signature.contains("caretOwnership: PlayheadHighlightCaretOwnership"))
        #expect(!signature.contains("caretOwnership: PlayheadHighlightCaretOwnership ="))

        // Caller 1+2: both scrub surfaces are gesture callbacks whose release
        // commit owns the caret.
        let globalScrubBody = try Self.sourceSlice(
            navigationSource,
            from: "func scrubGlobalCanvasTimelineNavigation",
            to: "func scrubTrackpadPlayheadTimelineNavigation"
        )
        let trackpadScrubBody = try Self.sourceSlice(
            navigationSource,
            from: "func scrubTrackpadPlayheadTimelineNavigation",
            to: "private func logTimelineVisibleFollowSample"
        )
        for scrubBody in [globalScrubBody, trackpadScrubBody] {
            #expect(scrubBody.contains("caretOwnership: .scrubGestureCommit"))
            #expect(!scrubBody.contains("caretOwnership: .settledHighlightChange"))
            // Contract ④: the release path is untouched — it still runs the
            // proven commit-side acquisition and nothing else.
            #expect(scrubBody.contains("synchronizeTimelineEditingTargetAfterPlayheadScrub("))
            #expect(!scrubBody.contains("requestDocumentEndCaretForSettledHighlightIfNeeded("))
        }

        // Caller 3: the selection observer is the only non-gesture caller, so it
        // resolves ownership from the live gesture flags.
        let selectionObserverBody = try Self.sourceSlice(
            keyboardSource,
            from: "func handleSelectedSubtitleIDChange(",
            to: "func suppressTextFocusTransferDuringPlaybackSelectionChange("
        )
        #expect(selectionObserverBody.contains("caretOwnership: caretOwnership"))
        #expect(
            selectionObserverBody.contains(
                "let caretOwnership = playheadHighlightCaretOwnership"
            )
        )
    }

    /// The reported failure is precisely the case where the chrome is ALREADY on
    /// the right row: the state publish is elided and only the caret is missing.
    /// A caret request that sits below that elision guard fixes nothing.
    @Test func settledCaretRequestSurvivesTheElidedStatePublish() throws {
        let source = try Self.sourceFile("Taption/UI/Release/EditorCanvasView+Keyboard.swift")
        let body = try Self.sourceSlice(
            source,
            from: "func synchronizeTimelineEditingTargetDuringPlayheadNavigation(",
            to: "func requestDocumentEndCaretForSettledHighlightIfNeeded("
        )

        let elidedBranch = try Self.sourceSlice(
            body,
            from: "guard synchronizedMode != editorMode else {",
            to: "editorModeTransitionStore.updateEditingSession(synchronizedMode)"
        )
        #expect(elidedBranch.contains("requestDocumentEndCaretForSettledHighlightIfNeeded("))

        let publishedBranch = try Self.sourceSlice(
            body,
            from: "editorModeTransitionStore.updateEditingSession(synchronizedMode)",
            to: "return true\n    }"
        )
        #expect(publishedBranch.contains("requestDocumentEndCaretForSettledHighlightIfNeeded("))
        // The editing target must be published BEFORE the acquisition, so the
        // caret lands on the row this navigation just highlighted.
        try Self.expect(
            "editorModeTransitionStore.updateEditingSession(synchronizedMode)",
            before: "requestDocumentEndCaretForSettledHighlightIfNeeded(",
            in: publishedBranch
        )

        // Both exits are covered, and only those two.
        #expect(
            body.components(
                separatedBy: "requestDocumentEndCaretForSettledHighlightIfNeeded("
            ).count - 1 == 2
        )
    }

    /// The settled path is the twin of the proven scrub commit. Dropping any
    /// step of that sequence fails silently — the highlight still moves.
    @Test func settledCaretHelperMirrorsTheProvenScrubCommitSequence() throws {
        let source = try Self.sourceFile("Taption/UI/Release/EditorCanvasView+Keyboard.swift")
        let helper = try Self.sourceSlice(
            source,
            from: "func requestDocumentEndCaretForSettledHighlightIfNeeded(",
            to: "func handlePlaybackStateChangedForTimelineTextFocus"
        )

        #expect(helper.contains("PlayheadHighlightCaretRequestPolicy.decision("))
        #expect(helper.contains("ProgrammaticCaretRestoreSelection("))
        #expect(helper.contains("requestDocumentEndCaretOnNextFocus("))
        #expect(helper.contains("prepareFastNavigationFocusAcquisition("))
        #expect(helper.contains("beginSubtitleEditorTextEditing("))
        #expect(helper.contains("beginTimelineSubtitleTextEditing("))
        // No editing session -> nothing to place a caret in.
        #expect(helper.contains("guard let editingSession = editorMode.activeEditingSession"))
        // A row that already holds the focused registration owns a live caret
        // only when the canonical editing session agrees that it is focused.
        #expect(helper.contains("targetHasFocusedRegistration"))
        #expect(helper.contains("editingSession.focusState == .focused"))
        #expect(helper.contains("let targetOwnsLiveCaret ="))

        // The per-route diagnostics the next device log is read with.
        #expect(helper.contains(#""caret_requested_on_highlight""#))
        #expect(helper.contains(#""caret_request_suppressed_reason""#))
        #expect(helper.contains(#"phase: "caret_requested_on_settled_highlight""#))
        #expect(helper.contains(#"phase: "caret_request_suppressed""#))
    }

    /// Playback intentionally leaves the UITextView registered while the
    /// canonical session is `.keyboardRetained`. A same-row stop therefore
    /// must not take the already-focused shortcut until the session is focused
    /// again.
    @Test func playbackRetainedRegistrationDoesNotSuppressCaretReacquisition() throws {
        let source = try Self.sourceFile("Taption/UI/Release/EditorCanvasView+Keyboard.swift")
        let helper = try Self.sourceSlice(
            source,
            from: "func requestDocumentEndCaretForSettledHighlightIfNeeded(",
            to: "func handlePlaybackStateChangedForTimelineTextFocus"
        )

        let liveCaretDecision = try Self.sourceSlice(
            helper,
            from: "let targetOwnsLiveCaret =",
            to: "guard !targetOwnsLiveCaret else {"
        )
        #expect(liveCaretDecision.contains("currentEditingID == editableTargetID"))
        #expect(liveCaretDecision.contains("targetHasFocusedRegistration"))
        #expect(liveCaretDecision.contains("editingSession.focusState == .focused"))
    }

    /// A playback restore can reuse the same UIKit first responder, so no new
    /// did-begin callback is guaranteed. The canonical focus state must be
    /// reconciled synchronously after the caret target is restored.
    @Test func liveResponderRestorePublishesCanonicalFocusedState() throws {
        let source = try Self.sourceFile(
            "Taption/UI/Release/EditorCanvasView+KeyboardNavigation.swift"
        )
        let body = try Self.sourceSlice(
            source,
            from: "func beginSubtitleTextEditingCommon(",
            to: "func moveKeyboardNavigationUp()"
        )

        #expect(body.contains("hasActiveTextInputRegistration("))
        #expect(body.contains("hasFocusedTextInputRegistration"))
        #expect(body.contains("activeEditingSession?.focusState != .focused"))
        #expect(body.contains("editorMode.updatingFocusState(.focused)"))
        #expect(body.contains(#"phase: "focus_state_reconciled_from_live_responder""#))
        #expect(body.contains(#"reconciliation_reason": .string("live_responder_after_caret_restore")"#))
    }

    /// A playback touch can dismantle the active overlay text view while the
    /// keyboard-retention field stays mounted. Re-publishing the same editing
    /// target must therefore drive the overlay's local focus binding instead
    /// of relying on `editingSubtitleID` to change.
    @Test func playbackRestoreRearmsMountedEditModeOverlayFocusBinding() throws {
        let source = try Self.sourceFile(
            "Taption/UI/Release/EditMode/EditModeSubtitleOverlayView.swift"
        )
        let body = try Self.sourceSlice(
            source,
            from: ".onChange(of: editingSubtitleID)",
            to: ".onChange(of: subtitlesRevision)"
        )

        #expect(body.contains(".onChange(of: focusedEditingSubtitleID)"))
        #expect(body.contains("isTextFocused = newValue == editingSubtitleID"))
        #expect(body.contains("&& !suppressesTextFocusAcquisition"))
    }

    /// 654: the play-button suspension is the only thing that arms the stop
    /// restore, so a stop reached from any other route left the session with no
    /// caret at all (`caret_restore_requested_after_playback` 0 occurrences).
    @Test func playbackStopWithoutSuspensionStillRequestsTheCaret() throws {
        let source = try Self.sourceFile("Taption/UI/Release/EditorCanvasView+Keyboard.swift")
        let body = try Self.sourceSlice(
            source,
            from: "func handlePlaybackStateChangedForTimelineTextFocus",
            to: "func resumePlaybackSuspendedCaretIfPossible("
        )
        let fallback = try Self.sourceSlice(
            body,
            from: "guard playbackEditingSuspensionID != nil,",
            to: "let committedFrame = videoState.currentFrame"
        )

        #expect(fallback.contains("requestDocumentEndCaretForSettledHighlightIfNeeded("))
        #expect(fallback.contains("editableSubtitleID(at: videoState.currentFrame)"))
        #expect(fallback.contains("caretOwnership: playheadHighlightCaretOwnership"))
        // The armed-suspension route is untouched.
        #expect(body.contains("resumePlaybackSuspendedCaretIfPossible("))
    }

    /// Natural media completion must publish the same stopped edge as a manual
    /// pause so the single EditorCanvas observer runs the identical caret
    /// restore path.
    @Test func naturalPlaybackEndPublishesTheCanonicalCaretRestoreEdge() throws {
        let playbackSource = try Self.sourceFile(
            "Taption/UX/Release/VideoPlaybackUXController.swift"
        )
        let observer = try Self.sourceSlice(
            playbackSource,
            from: "playbackEndObserver = NotificationCenter.default.addObserver(",
            to: "playbackStalledObserver = NotificationCenter.default.addObserver("
        )
        #expect(observer.contains(".AVPlayerItemDidPlayToEndTime"))
        #expect(observer.contains("self?.syncPlaybackActive(false)"))
        #expect(observer.contains("onPlaybackEnded()"))

        let canvasSource = try Self.sourceFile(
            "Taption/UI/Release/EditorCanvasView.swift"
        )
        let stoppedEdge = try Self.sourceSlice(
            canvasSource,
            from: ".onChange(of: isPlaying)",
            to: ".onChange(of: videoState.totalFrames)"
        )
        #expect(stoppedEdge.contains("handlePlaybackStateChangedForTimelineTextFocus("))
        #expect(stoppedEdge.contains("wasPlaying: oldValue"))
        #expect(stoppedEdge.contains("isPlaying: newValue"))
    }

    /// Ownership is derived from the gesture flags that already exist. A new
    /// global "is dragging" state would be a second source of truth that the
    /// existing gesture teardown paths do not clear.
    @Test func caretOwnershipReusesExistingGestureFlagsOnly() throws {
        let keyboardSource = try Self.sourceFile(
            "Taption/UI/Release/EditorCanvasView+Keyboard.swift"
        )
        let body = try Self.sourceSlice(
            keyboardSource,
            from: "var playheadHighlightCaretOwnership: PlayheadHighlightCaretOwnership {",
            to: "var effectiveKeyboardNavigationMode"
        )

        #expect(body.contains("isPlayheadMovementVisualActive"))
        #expect(body.contains("isPlayheadSliceDragActive"))
        #expect(body.contains("suppressTimelineInlineTextFocusDuringUserNavigation"))
        #expect(body.contains("isBoundaryDragKeyboardPreservationActive"))

        // Each flag is declared elsewhere already; no new state was introduced.
        let canvasSource = try Self.sourceFile("Taption/UI/Release/EditorCanvasView.swift")
        #expect(canvasSource.contains("@State var isPlayheadMovementVisualActive"))
        #expect(canvasSource.contains("@State var isPlayheadSliceDragActive"))
        #expect(canvasSource.contains("@State var suppressTimelineInlineTextFocusDuringUserNavigation"))
        #expect(!canvasSource.contains("playheadHighlightCaretOwnership ="))
    }

    /// `<<` / `>>` in edit mode is a STOPPED highlight change too: its settle
    /// armed a focus acquisition but never asked for the document end, so the
    /// caret landed wherever the outgoing row left it.
    @Test func boundaryJumpPublicationRequestsTheDocumentEndCaret() throws {
        let source = try Self.sourceFile(
            "Taption/UI/Release/Landscape/EditMode/EditorCanvasView+LandscapeEditingFrames.swift"
        )
        let body = try Self.sourceSlice(
            source,
            from: "private func publishBoundaryJumpEditingTarget(",
            to: "private struct LandscapeEditingVideoCornerHandleView"
        )

        #expect(body.contains("PlayheadHighlightCaretRequestPolicy.decision("))
        #expect(body.contains("requestDocumentEndCaretOnNextFocus("))
        #expect(body.contains(#""caret_request_suppressed_reason""#))
        // The decision still gates on the shared policy, so playback and a live
        // drag keep suppressing it.
        try Self.expect(
            "caretDecision.requestsCaret",
            before: "requestDocumentEndCaretOnNextFocus(",
            in: body
        )
    }

    // MARK: - Helpers

    private static func sourceFile(_ relativePath: String) throws -> String {
        let testFileURL = URL(fileURLWithPath: #filePath)
        let iosRoot = testFileURL
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        return try String(
            contentsOf: iosRoot.appendingPathComponent(relativePath),
            encoding: .utf8
        )
    }

    private static func sourceSlice(
        _ source: String,
        from startToken: String,
        to endToken: String
    ) throws -> String {
        let start = try #require(source.range(of: startToken)?.lowerBound)
        let end = try #require(source[start...].range(of: endToken)?.lowerBound)
        return String(source[start..<end])
    }

    private static func expect(
        _ earlier: String,
        before later: String,
        in source: String
    ) throws {
        let earlierRange = try #require(source.range(of: earlier))
        let laterRange = try #require(source.range(of: later))
        #expect(earlierRange.lowerBound < laterRange.lowerBound)
    }
}
