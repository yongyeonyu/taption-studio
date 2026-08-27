import Foundation
import CoreGraphics
import Testing
import UIKit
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

    @Test func matchingRootRefreshKeepsPlaybackBusOverrideStable() {
        let activeID = UUID()

        #expect(
            !SubtitleEditorPlaybackBusFollowPolicy.shouldClearOverrideForRootChange(
                isPlaying: true,
                rootActiveSubtitleID: activeID,
                busActiveSubtitleID: activeID
            )
        )
        #expect(
            SubtitleEditorPlaybackBusFollowPolicy.shouldClearOverrideForRootChange(
                isPlaying: true,
                rootActiveSubtitleID: UUID(),
                busActiveSubtitleID: activeID
            )
        )
        #expect(
            SubtitleEditorPlaybackBusFollowPolicy.shouldClearOverrideForRootChange(
                isPlaying: false,
                rootActiveSubtitleID: activeID,
                busActiveSubtitleID: activeID
            )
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
            .timelineTrackpad,
            .playback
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

    @Test func retainedScrubTranscriptInvalidatesImageAvatarAndPremiumPresentation() {
        let base = SubtitleEditorScrubTranscriptVisualStateKey(
            overlappingSubtitleIDs: [],
            subtitleLintFindings: [:],
            lowConfidenceSubtitleIDs: [],
            unsavedSubtitleChanges: .empty,
            timelineMarkerFrames: [],
            timelineMarkersFPS: 60,
            interfaceSettings: EditorInterfaceSettings(),
            showsSpeakerIcon: true
        )
        var avatarStyle = SubtitleStyleSettings()
        avatarStyle.setSpeakerAvatarCharacter(
            SpeakerAvatarBuiltInPacks.defaultCharacter,
            for: 0
        )
        let avatar = SubtitleEditorScrubTranscriptVisualStateKey(
            overlappingSubtitleIDs: [],
            subtitleLintFindings: [:],
            lowConfidenceSubtitleIDs: [],
            unsavedSubtitleChanges: .empty,
            timelineMarkerFrames: [],
            timelineMarkersFPS: 60,
            interfaceSettings: EditorInterfaceSettings(),
            showsSpeakerIcon: true,
            subtitleStyleSettings: avatarStyle,
            isPremiumActive: true
        )

        #expect(base != avatar)
    }

    @Test @MainActor
    func retainedScrubSpeakerBadgeCarriesPredecodedImageAndCropMetadata() throws {
        let image = try #require(UIImage(systemName: "person.fill"))
        let badge = SubtitleEditorScrubTranscriptSpeakerBadge(
            label: "S1",
            color: .systemBlue,
            isAssigned: true,
            avatarImage: image,
            avatarCropMode: .original,
            avatarBorderStyle: SpeakerAvatarBorderStyle(
                lineStyle: .dotted,
                colorHex: "#123456",
                width: 8
            ),
            avatarBorderColor: .systemRed,
            avatarSquareCornerRadius: 9,
            avatarUsesTemplateTint: true
        )

        #expect(badge.avatarImage != nil)
        #expect(badge.avatarCropMode == .original)
        #expect(badge.avatarBorderStyle.lineStyle == .dotted)
        #expect(badge.avatarBorderStyle.width == 8)
        #expect(badge.avatarBorderColor?.isEqual(UIColor.systemRed) == true)
        #expect(badge.avatarSquareCornerRadius == 9)
        #expect(badge.avatarUsesTemplateTint)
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

    @Test func scrubTranscriptOffsetsStayOnPhysicalPixelsAcrossBoundaryChanges() {
        let scale: CGFloat = 2
        let before = SubtitleEditorScrubTranscriptFollowPolicy.centeredContentOffset(
            rowCenterY: 680.24,
            contentHeight: 2_000,
            viewportHeight: 359.5,
            displayScale: scale
        )
        let after = SubtitleEditorScrubTranscriptFollowPolicy.centeredContentOffset(
            rowCenterY: 680.26,
            contentHeight: 2_000,
            viewportHeight: 359.5,
            displayScale: scale
        )

        #expect(before == after)
        #expect(before * scale == (before * scale).rounded())
        #expect(after * scale == (after * scale).rounded())
    }

    // MARK: - Contract 16: centre-locked editor with boundary behaviour

    @Test func editorHeadZoneStartsAtTopAndTailZoneLandsAtBottom() {
        let viewportHeight: CGFloat = 360
        let contentHeight: CGFloat = 2_000
        let rowHeight: CGFloat = 40

        // 자막 시작: the first row's top edge sits at the viewport top.
        let firstRowCenterY = rowHeight / 2
        let firstOffset = SubtitleEditorBoundaryFocusPolicy.contentOffset(
            rowCenterY: firstRowCenterY,
            contentHeight: contentHeight,
            viewportHeight: viewportHeight
        )
        #expect(firstOffset == 0)
        #expect(firstRowCenterY - rowHeight / 2 - firstOffset == 0)
        #expect(
            SubtitleEditorBoundaryFocusPolicy.anchorZone(
                rowCenterY: firstRowCenterY,
                contentHeight: contentHeight,
                viewportHeight: viewportHeight
            ) == .head
        )

        // 자막 끝: the last row's bottom edge sits at the viewport bottom.
        let lastRowCenterY = contentHeight - rowHeight / 2
        let lastOffset = SubtitleEditorBoundaryFocusPolicy.contentOffset(
            rowCenterY: lastRowCenterY,
            contentHeight: contentHeight,
            viewportHeight: viewportHeight
        )
        #expect(lastOffset == contentHeight - viewportHeight)
        #expect(lastRowCenterY + rowHeight / 2 - lastOffset == viewportHeight)
        #expect(
            SubtitleEditorBoundaryFocusPolicy.anchorZone(
                rowCenterY: lastRowCenterY,
                contentHeight: contentHeight,
                viewportHeight: viewportHeight
            ) == .tail
        )
    }

    @Test func editorMiddleRangeStaysCentreLockedWhileListTranslates() {
        let viewportHeight: CGFloat = 360
        let contentHeight: CGFloat = 2_000

        for rowCenterY in stride(from: CGFloat(200), through: 1_800, by: 100) {
            let offset = SubtitleEditorBoundaryFocusPolicy.contentOffset(
                rowCenterY: rowCenterY,
                contentHeight: contentHeight,
                viewportHeight: viewportHeight
            )
            let zone = SubtitleEditorBoundaryFocusPolicy.anchorZone(
                rowCenterY: rowCenterY,
                contentHeight: contentHeight,
                viewportHeight: viewportHeight
            )
            let ratio = SubtitleEditorBoundaryFocusPolicy.focusYRatio(
                rowCenterY: rowCenterY,
                contentOffsetY: offset,
                viewportHeight: viewportHeight
            )
            guard zone == .centerLocked else { continue }
            #expect(abs(ratio - 0.5) < 0.000_1)
            #expect(
                !SubtitleEditorBoundaryFocusPolicy.isCenterViolation(
                    zone: zone,
                    focusYRatio: ratio
                )
            )
        }
    }

    @Test func editorViewportHeightTransitionRecomputesTheCentreInTheSameFrame() {
        let rowCenterY: CGFloat = 900
        let contentHeight: CGFloat = 2_000
        let oldViewportHeight: CGFloat = 360
        let newViewportHeight: CGFloat = 180
        let oldOffset = SubtitleEditorBoundaryFocusPolicy.contentOffset(
            rowCenterY: rowCenterY,
            contentHeight: contentHeight,
            viewportHeight: oldViewportHeight
        )

        // This is the exact device failure shape: applying the new viewport
        // height to the old offset moves the ratio from 0.5 to 1.0.
        #expect(
            SubtitleEditorBoundaryFocusPolicy.focusYRatio(
                rowCenterY: rowCenterY,
                contentOffsetY: oldOffset,
                viewportHeight: newViewportHeight
            ) == 1
        )

        let newOffset = SubtitleEditorBoundaryFocusPolicy.contentOffset(
            rowCenterY: rowCenterY,
            contentHeight: contentHeight,
            viewportHeight: newViewportHeight
        )
        let newRatio = SubtitleEditorBoundaryFocusPolicy.focusYRatio(
            rowCenterY: rowCenterY,
            contentOffsetY: newOffset,
            viewportHeight: newViewportHeight
        )
        #expect(newRatio == 0.5)
        #expect(
            !SubtitleEditorBoundaryFocusPolicy.isCenterViolation(
                zone: .centerLocked,
                focusYRatio: newRatio
            )
        )
    }

    @Test func editorCentreViolationOnlyFiresInsideTheCentreLockedZone() {
        #expect(
            SubtitleEditorBoundaryFocusPolicy.isCenterViolation(
                zone: .centerLocked,
                focusYRatio: 0.7
            )
        )
        #expect(
            !SubtitleEditorBoundaryFocusPolicy.isCenterViolation(
                zone: .head,
                focusYRatio: 0.1
            )
        )
        #expect(
            !SubtitleEditorBoundaryFocusPolicy.isCenterViolation(
                zone: .tail,
                focusYRatio: 0.9
            )
        )
    }

    /// Contract 16 forbids the half-viewport head/tail section inset that would
    /// centre the first and last rows above empty space.
    @Test func editorBoundaryPolicyForbidsHeadAndTailContentInset() {
        #expect(SubtitleEditorBoundaryFocusPolicy.headContentInset == 0)
        #expect(SubtitleEditorBoundaryFocusPolicy.tailContentInset == 0)
    }

    /// Contract 5: edit mode and normal mode share one anchor implementation, so
    /// their boundary behaviour cannot diverge.
    @Test func editAndNormalModeShareOneBoundaryAwareCentreImplementation() {
        for rowCenterY in stride(from: CGFloat(0), through: 2_000, by: 137) {
            #expect(
                SubtitleEditorBoundaryFocusPolicy.contentOffset(
                    rowCenterY: rowCenterY,
                    contentHeight: 2_000,
                    viewportHeight: 360
                )
                    == SubtitleEditorScrubTranscriptFollowPolicy
                    .centeredContentOffset(
                        rowCenterY: rowCenterY,
                        contentHeight: 2_000,
                        viewportHeight: 360
                    )
            )
        }
        #expect(
            SubtitleEditorScrollFollowPolicy.selectionFollowBehavior(
                source: .globalCanvas,
                targetReason: .editingSubtitleEditor
            )
                == SubtitleEditorScrollFollowPolicy.selectionFollowBehavior(
                    source: .globalCanvas,
                    targetReason: .playback
                )
        )
    }

    @Test func editorFocusDiagnosticSamplesHealthyPathAndSurfacesViolationsSooner() {
        #expect(
            SubtitleEditorFocusAnchorDiagnosticPolicy.shouldLog(
                isViolation: false,
                now: 100,
                lastLoggedAt: nil
            )
        )
        #expect(
            !SubtitleEditorFocusAnchorDiagnosticPolicy.shouldLog(
                isViolation: false,
                now: 100.5,
                lastLoggedAt: 100
            )
        )
        #expect(
            SubtitleEditorFocusAnchorDiagnosticPolicy.shouldLog(
                isViolation: false,
                now: 101,
                lastLoggedAt: 100
            )
        )
        #expect(
            SubtitleEditorFocusAnchorDiagnosticPolicy.shouldLog(
                isViolation: true,
                now: 100.25,
                lastLoggedAt: 100
            )
        )
        #expect(
            !SubtitleEditorFocusAnchorDiagnosticPolicy.shouldLog(
                isViolation: true,
                now: 100.1,
                lastLoggedAt: 100
            )
        )
    }

    @Test func editorShorterThanViewportNeverScrollsAwayFromTheTop() {
        let zone = SubtitleEditorBoundaryFocusPolicy.anchorZone(
            rowCenterY: 20,
            contentHeight: 120,
            viewportHeight: 360
        )
        #expect(zone == .head)
        #expect(
            SubtitleEditorBoundaryFocusPolicy.contentOffset(
                rowCenterY: 20,
                contentHeight: 120,
                viewportHeight: 360
            ) == 0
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

    /// Owner (2026-07-29): "무음세그먼트도 편집/일반 모드에서 자막에디터 하이라이트
    /// 되게 해줘". The retained transcript is the always-on editor surface in
    /// BOTH modes, so this gate was the single thing suppressing the silence
    /// highlight everywhere.
    @Test func scrubTranscriptPaintsSelectionChromeForSilenceRowsToo() {
        #expect(
            SubtitleEditorScrubTranscriptFollowPolicy.drawsSelectionChrome(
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
