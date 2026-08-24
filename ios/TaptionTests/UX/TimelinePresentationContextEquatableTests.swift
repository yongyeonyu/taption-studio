import Combine
import CoreGraphics
import Foundation
import SwiftUI
import TaptionCoreEngine
import Testing
@testable import Taption

/// S1/A4 render lever: `TimelinePresentationContext == ` must skip
/// playback-tick churn while still invalidating consumers for every
/// state a track body can render from.
@MainActor
struct TimelinePresentationContextEquatableTests {
    private static let sharedPlayTimePublisher = PassthroughSubject<(currentTime: TimeInterval, currentFrame: Int), Never>()
    private static let sharedKeyboardNavigationController = EditorTextInputNavigationController()
    private static let sharedCommittedSubtitlePresentationCoordinator =
        SubtitleTimelineCommittedPresentationCoordinator()

    private func makeContext(
        subtitleStyleSettings: SubtitleStyleSettings = .desktopDefault,
        subtitlesRevision: Int = 7,
        canonicalSubtitlesRevision: Int = 7,
        hasTransientSubtitlePresentation: Bool = false,
        currentFrame: Int = 120,
        currentTime: TimeInterval = 4,
        isPlaying: Bool = false,
        activeSubtitleID: UUID? = nil,
        selectedSubtitleID: UUID? = nil,
        editingSubtitleID: UUID? = nil,
        hostsEditModeSubtitleOverlayEditor: Bool = false,
        subtitleUndoCount: Int = 0,
        subtitleRedoCount: Int = 0,
        trackpadSliceVisualOffsetY: CGFloat = 0,
        zoomScale: Double = 1,
        contentOffsetX: CGFloat = 0,
        playTimePublisher: PassthroughSubject<(currentTime: TimeInterval, currentFrame: Int), Never>? = nil
    ) -> TimelinePresentationContext {
        let resolvedPlayTimePublisher = playTimePublisher ?? Self.sharedPlayTimePublisher
        var videoState = VideoPresentationState.empty
        videoState.duration = 60
        videoState.totalFrames = 1800
        videoState.fps = 30
        videoState.currentFrame = currentFrame
        videoState.currentTime = currentTime
        return TimelinePresentationContext(
            subtitles: [],
            subtitleStyleSettings: subtitleStyleSettings,
            subtitlesRevision: subtitlesRevision,
            canonicalSubtitlesRevision: canonicalSubtitlesRevision,
            hasTransientSubtitlePresentation:
                hasTransientSubtitlePresentation,
            videoState: videoState,
            playTimePublisher: resolvedPlayTimePublisher,
            committedSubtitlePresentationCoordinator:
                Self.sharedCommittedSubtitlePresentationCoordinator,
            timelineTotalFrames: 1800,
            isVideoLoaded: true,
            isPremiumActive: false,
            isBetaMode: false,
            activeSubtitleID: activeSubtitleID,
            selectedSubtitleID: selectedSubtitleID,
            overlappingSubtitleIDs: [],
            unsavedSubtitleChanges: .empty,
            selectionFocusToken: nil,
            selectionFollowBehavior: .center,
            navigationFocusFrame: nil,
            isPlaying: isPlaying,
            playbackClockIsPlaying: isPlaying,
            isSelectedSubtitleLoopPlaybackActive: false,
            canUndoSubtitleEdit: subtitleUndoCount > 0,
            subtitleUndoCount: subtitleUndoCount,
            canRedoSubtitleEdit: subtitleRedoCount > 0,
            subtitleRedoCount: subtitleRedoCount,
            editingSubtitleID: editingSubtitleID,
            focusedEditingSubtitleID: nil,
            editorUIMode: nil,
            editorModeTransitionGeneration: 0,
            hostsEditModeSubtitleOverlayEditor: hostsEditModeSubtitleOverlayEditor,
            keepsTouchWidgetVisibleDuringEditing: false,
            isSoftwareKeyboardVisibleDuringEditing: false,
            keyboardNavigationMode: nil,
            showsEmbeddedTouchControls: false,
            splitPreview: nil,
            subtitleSplitDraft: nil,
            silencePlayheadAddDraft: nil,
            subtitleMergeProposal: nil,
            subtitleSelectionActionState: nil,
            nleClipMergeProposal: nil,
            subtitleSelectionMoveState: nil,
            playheadVisualState: .normal,
            showsPlayheadLine: true,
            trackpadSliceVisualOffsetY: trackpadSliceVisualOffsetY,
            sliceEditTarget: .subtitle,
            voiceScriptState: VoiceScriptAuthoringState(),
            speechRanges: [],
            cutBoundaryCandidates: .empty,
            nleTimelineClips: [],
            selectedNLEClipTransitionPair: nil,
            trackpadSegmentBoundaryIndex: .init(
                subtitleFrames: [],
                clipFrames: []
            ),
            selectedNLEClipID: nil,
            isPlayheadSnapped: false,
            forceTrackpadPlayheadMovementMode: false,
            homeRecentTrackpadState: nil,
            isVoiceInputPanelVisible: false,
            isVoiceInputBoundaryPanelVisible: false,
            voiceInputBoundaryDraft: VoiceInputBoundaryDraftState(
                currentFrame: 0,
                totalFrames: 1800,
                fps: 30
            ),
            voiceInputMenuState: VoiceInputMenuState(
                isVideoReady: true,
                isPlayheadInGap: false,
                hasSelectedPlaceholder: false,
                hasMarkedStart: false,
                hasCandidateRange: false,
                overlapsExistingSubtitle: false
            ),
            voiceInputLiveVADSessionState: nil,
            voiceInputSpeechSessionState: nil,
            keyboardNavigationController: Self.sharedKeyboardNavigationController,
            suppressesInlineTextFocusAcquisition: false,
            zoomState: .constant(TimelineZoomState(scale: zoomScale)),
            viewportState: .constant(TimelineViewportState(contentOffsetX: contentOffsetX))
        )
    }

    @Test func identicalContextsAreEqual() {
        #expect(makeContext() == makeContext())
    }

    @Test func playbackTickChangeStaysEqualWhileBothPlaying() {
        let before = makeContext(currentFrame: 120, currentTime: 4, isPlaying: true)
        let after = makeContext(currentFrame: 121, currentTime: 4.033, isPlaying: true)
        #expect(before == after)
    }

    @Test func idlePlayheadMoveIsUnequalSoScrubsInvalidateConsumers() {
        let before = makeContext(currentFrame: 120, currentTime: 4, isPlaying: false)
        let after = makeContext(currentFrame: 240, currentTime: 8, isPlaying: false)
        #expect(before != after)
    }

    @Test func playbackStateTransitionIsUnequal() {
        #expect(makeContext(isPlaying: false) != makeContext(isPlaying: true))
    }

    @Test func historyCountChangeInvalidatesSpecialButtons() {
        #expect(makeContext(subtitleUndoCount: 1) != makeContext(subtitleUndoCount: 2))
        #expect(makeContext(subtitleRedoCount: 0) != makeContext(subtitleRedoCount: 1))
    }

    @Test func subtitleRevisionAdvanceIsUnequal() {
        #expect(makeContext(subtitlesRevision: 7) != makeContext(subtitlesRevision: 8))
    }

    @Test func canonicalRevisionAndTransientStateChangesAreUnequal() {
        #expect(
            makeContext(canonicalSubtitlesRevision: 7)
                != makeContext(canonicalSubtitlesRevision: 8)
        )
        #expect(
            makeContext(hasTransientSubtitlePresentation: false)
                != makeContext(hasTransientSubtitlePresentation: true)
        )
    }

    @Test func avatarConfigurationChangeIsUnequal() {
        var changed = SubtitleStyleSettings.desktopDefault
        changed.setSpeakerAvatarCharacter(
            SpeakerAvatarBuiltInPacks.defaultCharacter,
            for: 0
        )
        #expect(makeContext() != makeContext(subtitleStyleSettings: changed))
    }

    @Test func selectionChangeIsUnequal() {
        let id = UUID()
        #expect(makeContext(selectedSubtitleID: nil) != makeContext(selectedSubtitleID: id))
        #expect(makeContext(activeSubtitleID: nil) != makeContext(activeSubtitleID: id))
        #expect(makeContext(editingSubtitleID: nil) != makeContext(editingSubtitleID: id))
    }

    @Test func caretHostRouteChangeIsUnequal() {
        #expect(
            makeContext(hostsEditModeSubtitleOverlayEditor: false)
                != makeContext(hostsEditModeSubtitleOverlayEditor: true)
        )
    }

    @Test func zoomAndViewportChangesAreUnequal() {
        #expect(makeContext(zoomScale: 1) != makeContext(zoomScale: 3))
        #expect(makeContext(contentOffsetX: 0) != makeContext(contentOffsetX: 480))
    }

    @Test func sliceGripOffsetChangeIsUnequal() {
        #expect(
            makeContext(trackpadSliceVisualOffsetY: 0) !=
                makeContext(trackpadSliceVisualOffsetY: -8)
        )
    }

    @Test func publisherIdentityChangeIsUnequal() {
        let otherPublisher = PassthroughSubject<(currentTime: TimeInterval, currentFrame: Int), Never>()
        #expect(makeContext() != makeContext(playTimePublisher: otherPublisher))
    }
}
