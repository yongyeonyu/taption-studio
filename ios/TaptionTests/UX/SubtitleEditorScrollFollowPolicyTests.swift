import Foundation
import CoreGraphics
import Testing
@testable import Taption

struct SubtitleEditorScrollFollowPolicyTests {
    @Test func softwareKeyboardEditingPlaybackKeepsCurrentRowHighlighted() {
        #expect(
            SubtitleEditorPlaybackHighlightPolicy.showsSelectionChrome(
                isPlaying: true,
                hasActiveEditingSession: true
            )
        )
    }

    @Test func hardwareKeyboardF2EditingPlaybackKeepsCurrentRowHighlighted() {
        #expect(
            SubtitleEditorPlaybackHighlightPolicy.showsSelectionChrome(
                isPlaying: true,
                hasActiveEditingSession: true
            )
        )
    }

    @Test func ordinaryPlaybackAndPauseBothKeepCurrentRowHighlighted() {
        #expect(
            SubtitleEditorPlaybackHighlightPolicy.showsSelectionChrome(
                isPlaying: true,
                hasActiveEditingSession: false
            )
        )
        #expect(
            SubtitleEditorPlaybackHighlightPolicy.showsSelectionChrome(
                isPlaying: false,
                hasActiveEditingSession: false
            )
        )
    }

    @Test func hardwareF2RecentersTimelineAndSubtitleEditorTogether() {
        #expect(
            EditorEditingEntryPresentationPolicy.recentersSynchronizedSurfaces(
                source: "keyboard_f2"
            )
        )
        #expect(
            !EditorEditingEntryPresentationPolicy.recentersSynchronizedSurfaces(
                source: "transport_pencil"
            )
        )
        #expect(
            EditorEditingEntryPresentationPolicy.prefersSelectedSubtitle(
                source: "keyboard_f2"
            )
        )
        #expect(
            !EditorEditingEntryPresentationPolicy.prefersSelectedSubtitle(
                source: "transport_pencil"
            )
        )
        #expect(
            EditorEditingEntryPresentationPolicy.prefersImmediateSubtitleEditorFocus(
                source: "keyboard_f2"
            )
        )
        #expect(
            !EditorEditingEntryPresentationPolicy.prefersImmediateSubtitleEditorFocus(
                source: "transport_pencil"
            )
        )
        #expect(
            !SubtitleEditorFocusCenteringPolicy.preservesCurrentScrollPosition(
                reason: .editingSubtitleEditor,
                source: .keyboardNavigation
            )
        )
        #expect(
            !SubtitleEditorFocusCenteringPolicy.preservesCurrentScrollPosition(
                reason: .editingSubtitleEditor,
                source: .editorSelection
            )
        )
        #expect(
            !SubtitleEditorFocusCenteringPolicy.preservesCurrentScrollPosition(
                reason: .editingSubtitleEditor,
                source: .editingEntry
            )
        )
        #expect(
            SubtitleEditorScrollFollowPolicy.selectionFollowBehavior(
                source: .editingEntry,
                targetReason: .editingSubtitleEditor
            ) == .center
        )
    }

    @Test func playbackBusOverrideReplacesStaleRootSelectionAndVisibleTarget() {
        let staleRootID = UUID()
        let busActiveID = UUID()

        #expect(
            SubtitleEditorPlaybackBusFollowPolicy.renderedSelectedSubtitleID(
                parameterSelectedSubtitleID: staleRootID,
                effectiveActiveSubtitleID: busActiveID,
                hasBusOverride: true
            ) == busActiveID
        )
        #expect(
            !SubtitleEditorPlaybackBusFollowPolicy.blocksActiveAutoScroll(
                parameterSelectedSubtitleID: staleRootID,
                hasBusOverride: true
            )
        )
        #expect(
            SubtitleEditorPlaybackBusFollowPolicy.visibleTargetID(
                requestedVisibleTargetID: staleRootID,
                parameterSelectedSubtitleID: staleRootID,
                effectiveActiveSubtitleID: busActiveID,
                hasBusOverride: true
            ) == busActiveID
        )
    }

    @Test func playbackBusNilActiveDoesNotFallBackToStaleRootRow() {
        let staleRootID = UUID()

        #expect(
            SubtitleEditorPlaybackBusFollowPolicy.renderedSelectedSubtitleID(
                parameterSelectedSubtitleID: staleRootID,
                effectiveActiveSubtitleID: nil,
                hasBusOverride: true
            ) == nil
        )
        #expect(
            SubtitleEditorPlaybackBusFollowPolicy.visibleTargetID(
                requestedVisibleTargetID: staleRootID,
                parameterSelectedSubtitleID: staleRootID,
                effectiveActiveSubtitleID: nil,
                hasBusOverride: true
            ) == nil
        )
    }

    @Test func rootParametersRetainOwnershipBeforeAnyPlaybackBusOverride() {
        let selectedID = UUID()
        let activeID = UUID()

        #expect(
            SubtitleEditorPlaybackBusFollowPolicy.renderedSelectedSubtitleID(
                parameterSelectedSubtitleID: selectedID,
                effectiveActiveSubtitleID: activeID,
                hasBusOverride: false
            ) == selectedID
        )
        #expect(
            SubtitleEditorPlaybackBusFollowPolicy.blocksActiveAutoScroll(
                parameterSelectedSubtitleID: selectedID,
                hasBusOverride: false
            )
        )
        #expect(
            SubtitleEditorPlaybackBusFollowPolicy.visibleTargetID(
                requestedVisibleTargetID: nil,
                parameterSelectedSubtitleID: selectedID,
                effectiveActiveSubtitleID: activeID,
                hasBusOverride: false
            ) == selectedID
        )
    }

    @Test func visibleTargetPrefersCurrentEditingModeBeforeSelectionFallback() {
        let timelineID = UUID()
        let editorID = UUID()
        let selectedID = UUID()

        let timelineTarget = SubtitleEditorScrollFollowPolicy.visibleTarget(
                editingTimelineSubtitleID: timelineID,
                editingSubtitleEditorID: editorID,
                selectedSubtitleID: selectedID
            )
        #expect(timelineTarget?.id == timelineID)
        #expect(timelineTarget?.reason == .editingTimeline)

        let editorTarget = SubtitleEditorScrollFollowPolicy.visibleTarget(
            editingTimelineSubtitleID: nil,
            editingSubtitleEditorID: editorID,
            selectedSubtitleID: selectedID
        )
        #expect(editorTarget?.id == editorID)
        #expect(editorTarget?.reason == .editingSubtitleEditor)
    }

    @Test func visibleTargetModeChangeStillProducesNewRequestForSameSubtitleID() {
        let sharedID = UUID()

        let selectionTarget = SubtitleEditorScrollFollowPolicy.visibleTarget(
            editingTimelineSubtitleID: nil,
            editingSubtitleEditorID: nil,
            selectedSubtitleID: sharedID
        )

        let timelineEditingTarget = SubtitleEditorScrollFollowPolicy.visibleTarget(
            editingTimelineSubtitleID: sharedID,
            editingSubtitleEditorID: nil,
            selectedSubtitleID: sharedID
        )

        #expect(selectionTarget?.id == sharedID)
        #expect(selectionTarget?.reason == .selected)
        #expect(timelineEditingTarget?.id == sharedID)
        #expect(timelineEditingTarget?.reason == .editingTimeline)
        #expect(selectionTarget != timelineEditingTarget)
    }

    @Test func playbackTargetProducesNewRequestForSameSelectedSubtitleID() {
        let sharedID = UUID()

        let selectionTarget = SubtitleEditorScrollFollowPolicy.visibleTarget(
            editingTimelineSubtitleID: nil,
            editingSubtitleEditorID: nil,
            selectedSubtitleID: sharedID
        )

        let playbackTarget = SubtitleEditorScrollFollowPolicy.visibleTarget(
            editingTimelineSubtitleID: nil,
            editingSubtitleEditorID: nil,
            selectedSubtitleID: sharedID,
            playbackSubtitleID: sharedID
        )

        #expect(selectionTarget?.id == sharedID)
        #expect(selectionTarget?.reason == .selected)
        #expect(playbackTarget?.id == sharedID)
        #expect(playbackTarget?.reason == .playback)
        #expect(selectionTarget != playbackTarget)
    }

    @Test func playbackTargetOverridesStaleEditingSurfaceTarget() {
        let editingID = UUID()
        let playbackID = UUID()
        let target = SubtitleEditorScrollFollowPolicy.visibleTarget(
            editingTimelineSubtitleID: editingID,
            editingSubtitleEditorID: nil,
            selectedSubtitleID: editingID,
            playbackSubtitleID: playbackID
        )
        #expect(target?.id == playbackID)
        #expect(target?.reason == .playback)
    }

    @Test func visibleTargetFallsBackToSelectionOnlyWhenNotEditing() {
        let selectedID = UUID()

        #expect(
            SubtitleEditorScrollFollowPolicy.visibleTarget(
                editingTimelineSubtitleID: nil,
                editingSubtitleEditorID: nil,
                selectedSubtitleID: selectedID
            )?.id == selectedID
        )

        #expect(
            SubtitleEditorScrollFollowPolicy.visibleTarget(
                editingTimelineSubtitleID: nil,
                editingSubtitleEditorID: nil,
                selectedSubtitleID: nil
            ) == nil
        )
    }

    @Test func globalCanvasNavigationOverridesManualScrollGuard() {
        #expect(
            SubtitleEditorScrollFollowPolicy.shouldFollowNavigationFrame(
                selectedSubtitleID: UUID(),
                activeSubtitleID: nil,
                isManualScrollActive: true,
                source: .globalCanvas
            )
        )
    }

    @Test func retainedScrubTranscriptFreezesShippingListDuringNavigation() {
        for source in [
            SubtitleEditorScrollFollowSource.globalCanvas,
            .timelineTrackpad
        ] {
            #expect(
                !SubtitleEditorScrollFollowPolicy.shouldFollowNavigationFrame(
                    selectedSubtitleID: UUID(),
                    activeSubtitleID: nil,
                    isManualScrollActive: false,
                    source: source,
                    usesRetainedScrubTranscript: true
                )
            )
        }
    }

    @Test func retainedScrubTranscriptInvalidatesStaleWarningAndDirtyPresentation() {
        let segmentID = UUID()
        let clean = SubtitleEditorScrubTranscriptVisualStateKey(
            overlappingSubtitleIDs: [],
            subtitleLintFindings: [:],
            lowConfidenceSubtitleIDs: [],
            unsavedSubtitleChanges: .empty,
            timelineMarkerFrames: [],
            timelineMarkersFPS: 60,
            interfaceSettings: EditorInterfaceSettings(),
            showsSpeakerIcon: true
        )
        let warning = SubtitleEditorScrubTranscriptVisualStateKey(
            overlappingSubtitleIDs: [],
            subtitleLintFindings: [
                segmentID: [
                    SubtitleLintFinding(
                        kind: .tooLong,
                        observed: 42,
                        limit: 36
                    )
                ]
            ],
            lowConfidenceSubtitleIDs: [],
            unsavedSubtitleChanges: .empty,
            timelineMarkerFrames: [],
            timelineMarkersFPS: 60,
            interfaceSettings: EditorInterfaceSettings(),
            showsSpeakerIcon: true
        )
        let dirty = SubtitleEditorScrubTranscriptVisualStateKey(
            overlappingSubtitleIDs: [],
            subtitleLintFindings: [:],
            lowConfidenceSubtitleIDs: [],
            unsavedSubtitleChanges: SubtitleUnsavedChangeSet(
                timingChangedIDs: [segmentID],
                timingHighlightedIDs: [segmentID],
                textChangedIDs: [segmentID],
                metadataChangedIDs: []
            ),
            timelineMarkerFrames: [],
            timelineMarkersFPS: 60,
            interfaceSettings: EditorInterfaceSettings(),
            showsSpeakerIcon: true
        )

        #expect(clean != warning)
        #expect(clean != dirty)
        #expect(warning != dirty)
    }

    @Test func retainedScrubTranscriptInvalidatesMarkerAndPalettePresentation() {
        let baseSettings = EditorInterfaceSettings()
        let base = SubtitleEditorScrubTranscriptVisualStateKey(
            overlappingSubtitleIDs: [],
            subtitleLintFindings: [:],
            lowConfidenceSubtitleIDs: [],
            unsavedSubtitleChanges: .empty,
            timelineMarkerFrames: [],
            timelineMarkersFPS: 60,
            interfaceSettings: baseSettings,
            showsSpeakerIcon: false
        )
        let changed = SubtitleEditorScrubTranscriptVisualStateKey(
            overlappingSubtitleIDs: [UUID()],
            subtitleLintFindings: [:],
            lowConfidenceSubtitleIDs: [],
            unsavedSubtitleChanges: .empty,
            timelineMarkerFrames: [1_200],
            timelineMarkersFPS: 59.94,
            interfaceSettings: baseSettings.updatingAccentTheme(.yellow),
            showsSpeakerIcon: true
        )

        #expect(base != changed)
    }

    @Test func scrubTranscriptCentersMiddleRowAndClampsDocumentEdges() {
        #expect(
            SubtitleEditorScrubTranscriptFollowPolicy.centeredContentOffset(
                rowCenterY: 680,
                contentHeight: 2_000,
                viewportHeight: 360
            ) == 500
        )
        #expect(
            SubtitleEditorScrubTranscriptFollowPolicy.centeredContentOffset(
                rowCenterY: 40,
                contentHeight: 2_000,
                viewportHeight: 360
            ) == 0
        )
        #expect(
            SubtitleEditorScrubTranscriptFollowPolicy.centeredContentOffset(
                rowCenterY: 1_960,
                contentHeight: 2_000,
                viewportHeight: 360
            ) == 1_640
        )
    }

    @Test func scrubTranscriptFinalHandoffRecentersUnchangedShippingSelection() {
        let activeID = UUID()

        #expect(
            SubtitleEditorScrubTranscriptFollowPolicy
                .finalShippingListHandoffTargetID(
                    isTimelineScrub: true,
                    isFinal: true,
                    activeSubtitleID: activeID,
                    activeSubtitleSegmentID: nil
                ) == activeID
        )
        #expect(
            SubtitleEditorScrubTranscriptFollowPolicy
                .finalShippingListHandoffTargetID(
                    isTimelineScrub: true,
                    isFinal: false,
                    activeSubtitleID: activeID,
                    activeSubtitleSegmentID: nil
                ) == nil
        )
        #expect(
            SubtitleEditorScrubTranscriptFollowPolicy
                .finalShippingListHandoffTargetID(
                    isTimelineScrub: false,
                    isFinal: true,
                    activeSubtitleID: activeID,
                    activeSubtitleSegmentID: nil
                ) == nil
        )
    }

    @Test func scrubTranscriptFinalHandoffUsesLocalizedSegmentFallback() {
        let segmentID = UUID()

        #expect(
            SubtitleEditorScrubTranscriptFollowPolicy
                .finalShippingListHandoffTargetID(
                    isTimelineScrub: true,
                    isFinal: true,
                    activeSubtitleID: nil,
                    activeSubtitleSegmentID: segmentID
                ) == segmentID
        )
    }

    @MainActor
    @Test func scrubTranscriptSelectionChromeMatchesShippingRowInsets() {
        let frame = SubtitleEditorScrubTranscriptFollowPolicy
            .selectionChromeFrame(
                in: CGRect(x: 0, y: 0, width: 670, height: 31)
            )
        #expect(frame == CGRect(x: 2, y: 3, width: 665, height: 25))
        #expect(frame.maxX == 667)
        #expect(frame.maxY == 28)
    }

    @Test func scrubTranscriptFinalHandoffIsBounded() {
        #expect(
            SubtitleEditorScrubTranscriptFollowPolicy.finalHandoffDelay < 0.1
        )
    }

    @Test func scrubTranscriptNeverPaintsSelectionChromeForSilenceRows() {
        #expect(
            !SubtitleEditorScrubTranscriptFollowPolicy.drawsSelectionChrome(
                isGap: true
            )
        )
        #expect(
            SubtitleEditorScrubTranscriptFollowPolicy.drawsSelectionChrome(
                isGap: false
            )
        )
    }

    @Test func subtitleDeleteControlShrinksVisualWithoutShrinkingHitTarget() {
        #expect(
            SubtitleEditorDeleteControlVisualContract.hitTargetSize
                == EditorCloseIndicatorVisualContract.hitTargetSize
        )
        #expect(SubtitleEditorDeleteControlVisualContract.visualScale == 0.8)
        #expect(
            SubtitleEditorDeleteControlVisualContract.visualDiameter
                == EditorCloseIndicatorVisualContract.hitTargetSize * 0.8
        )
        #expect(
            SubtitleEditorDeleteControlVisualContract.symbolSize
                == EditorCloseIndicatorVisualContract.symbolSize * 0.8
        )
        #expect(
            SubtitleEditorDeleteControlVisualContract.drawsBorder(
                isSelected: true
            )
        )
        #expect(
            !SubtitleEditorDeleteControlVisualContract.drawsBorder(
                isSelected: false
            )
        )

        let hitFrame = CGRect(x: 10, y: 20, width: 28, height: 28)
        let visualFrame =
            SubtitleEditorDeleteControlVisualContract.visualFrame(
                in: hitFrame
            )
        #expect(visualFrame.midX == hitFrame.midX)
        #expect(visualFrame.midY == hitFrame.midY)
        #expect(
            visualFrame.width
                == SubtitleEditorDeleteControlVisualContract.visualDiameter
        )
        #expect(
            visualFrame.height
                == SubtitleEditorDeleteControlVisualContract.visualDiameter
        )
    }

    @Test func nonGlobalNavigationStillRespectsManualScrollGuard() {
        #expect(
            !SubtitleEditorScrollFollowPolicy.shouldFollowNavigationFrame(
                selectedSubtitleID: UUID(),
                activeSubtitleID: nil,
                isManualScrollActive: true,
                source: .timelineTrackpad
            )
        )
        #expect(
            SubtitleEditorScrollFollowPolicy.shouldFollowNavigationFrame(
                selectedSubtitleID: UUID(),
                activeSubtitleID: nil,
                isManualScrollActive: false,
                source: .historyEdit
            )
        )
    }

    @Test func navigationFollowRequiresSelectionOrActiveSubtitle() {
        #expect(
            !SubtitleEditorScrollFollowPolicy.shouldFollowNavigationFrame(
                selectedSubtitleID: nil,
                activeSubtitleID: nil,
                isManualScrollActive: false,
                source: .globalCanvas
            )
        )
    }

    @Test func globalCanvasSelectionFollowDisablesAnimation() {
        #expect(
            !SubtitleEditorScrollFollowPolicy.shouldAnimateSelectionFollow(
                source: .globalCanvas
            )
        )
        #expect(
            !SubtitleEditorScrollFollowPolicy.shouldAnimateSelectionFollow(
                source: .timelineTrackpad
            )
        )
        #expect(
            !SubtitleEditorScrollFollowPolicy.shouldAnimateSelectionFollow(
                source: .keyboardNavigation
            )
        )
        #expect(
            !SubtitleEditorScrollFollowPolicy.shouldAnimateSelectionFollow(
                source: .boundaryJump
            )
        )
        #expect(
            !SubtitleEditorScrollFollowPolicy.shouldAnimateSelectionFollow(
                source: .playback
            )
        )
        #expect(
            SubtitleEditorScrollFollowPolicy.shouldAnimateSelectionFollow(
                source: .editorSelection
            )
        )
    }

    @Test func playheadNavigationSelectionDoesNotSuppressTextTransfer() {
        #expect(
            !SubtitleEditorScrollFollowPolicy.shouldSuppressTextTransferForTimelineSelection(
                source: .globalCanvas,
                hasNavigationFocusFrame: true,
                isInlineFocusSuppressedDuringNavigation: false,
                isWithinNavigationSuppressionWindow: true
            )
        )
        #expect(
            !SubtitleEditorScrollFollowPolicy.shouldSuppressTextTransferForTimelineSelection(
                source: .timelineTrackpad,
                hasNavigationFocusFrame: true,
                isInlineFocusSuppressedDuringNavigation: false,
                isWithinNavigationSuppressionWindow: true
            )
        )
    }

    @Test func activePlayheadDragCanDelayTextTransferUntilGestureEnds() {
        #expect(
            SubtitleEditorScrollFollowPolicy.shouldSuppressTextTransferForTimelineSelection(
                source: .globalCanvas,
                hasNavigationFocusFrame: true,
                isInlineFocusSuppressedDuringNavigation: true,
                isWithinNavigationSuppressionWindow: true
            )
        )
    }

    @Test func timelineNavigationWithoutPlayheadFrameStillSuppressesTextTransfer() {
        #expect(
            SubtitleEditorScrollFollowPolicy.shouldSuppressTextTransferForTimelineSelection(
                source: .globalCanvas,
                hasNavigationFocusFrame: false,
                isInlineFocusSuppressedDuringNavigation: false,
                isWithinNavigationSuppressionWindow: true
            )
        )
        #expect(
            SubtitleEditorScrollFollowPolicy.shouldSuppressTextTransferForTimelineSelection(
                source: .timelineTrackpad,
                hasNavigationFocusFrame: false,
                isInlineFocusSuppressedDuringNavigation: false,
                isWithinNavigationSuppressionWindow: true
            )
        )
        #expect(
            !SubtitleEditorScrollFollowPolicy.shouldSuppressTextTransferForTimelineSelection(
                source: .keyboardNavigation,
                hasNavigationFocusFrame: false,
                isInlineFocusSuppressedDuringNavigation: false,
                isWithinNavigationSuppressionWindow: true
            )
        )
    }

    @Test func dragAndPlaybackKeepEditingTargetAtFixedCenter() {
        #expect(
            SubtitleEditorScrollFollowPolicy.selectionFollowBehavior(
                source: .timelineTrackpad
            ) == .center
        )
        #expect(
            SubtitleEditorScrollFollowPolicy.selectionFollowBehavior(
                source: .timelineTrackpad,
                targetReason: .editingSubtitleEditor
            ) == .center
        )
        #expect(
            SubtitleEditorScrollFollowPolicy.selectionFollowBehavior(
                source: .globalCanvas,
                targetReason: .editingTimeline
            ) == .center
        )
        #expect(
            SubtitleEditorScrollFollowPolicy.selectionFollowBehavior(
                source: .playback,
                targetReason: .editingSubtitleEditor
            ) == .center
        )
        #expect(
            SubtitleEditorScrollFollowPolicy.selectionFollowBehavior(
                source: .editingEntry,
                targetReason: .editingSubtitleEditor
            ) == .center
        )
    }

    @Test func editingTopOffsetPlacesRowMinYAtViewportTop() {
        #expect(
            SubtitleEditorScrollFollowPolicy.topTargetOffset(
                rowMinY: 640,
                padding: 0
            ) == 640
        )
        #expect(
            SubtitleEditorScrollFollowPolicy.topTargetOffset(
                rowMinY: 12,
                padding: 18
            ) == 0
        )
    }

    @Test func keyboardNavigationSelectionFollowUsesKeepVisibleViewportRule() {
        guard case let .keepVisible(padding) = SubtitleEditorScrollFollowPolicy.selectionFollowBehavior(
            source: .keyboardNavigation
        ) else {
            Issue.record("Keyboard navigation should keep the row visible instead of recentering it.")
            return
        }

        #expect(padding > 0)
    }

    @Test func keepVisibleOffsetOnlyMovesWhenRowLeavesViewportPadding() {
        let padding: CGFloat = 18

        #expect(
            SubtitleEditorScrollFollowPolicy.keepVisibleTargetOffset(
                rowMinY: 120,
                rowMaxY: 160,
                currentOffsetY: 100,
                viewportHeight: 200,
                padding: padding
            ) == nil
        )

        let topEscapeOffset = SubtitleEditorScrollFollowPolicy.keepVisibleTargetOffset(
            rowMinY: 90,
            rowMaxY: 120,
            currentOffsetY: 100,
            viewportHeight: 200,
            padding: padding
        )
        #expect(abs((topEscapeOffset ?? .zero) - 72) < 0.001)

        let bottomEscapeOffset = SubtitleEditorScrollFollowPolicy.keepVisibleTargetOffset(
            rowMinY: 260,
            rowMaxY: 300,
            currentOffsetY: 100,
            viewportHeight: 200,
            padding: padding
        )
        #expect(abs((bottomEscapeOffset ?? .zero) - 118) < 0.001)
    }
}
