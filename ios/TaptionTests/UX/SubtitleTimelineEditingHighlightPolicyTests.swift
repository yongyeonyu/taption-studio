import Foundation
import Testing
@testable import Taption

/// Playback paints the active playhead subtitle through a localized leaf
/// transaction. The separate editing-id policy remains responsible only for
/// restoring the committed editing row after pause.
struct SubtitleTimelineEditingHighlightPolicyTests {
    @Test func playbackLeafHighlightsOnlyTheCurrentActiveSubtitle() {
        let activeID = UUID()
        let staleSelectedID = UUID()

        #expect(
            SubtitleFrameTrackPlaybackHighlightPolicy.shouldHighlight(
                segmentID: activeID,
                activeSubtitleID: activeID,
                isEnabled: true
            )
        )
        #expect(
            !SubtitleFrameTrackPlaybackHighlightPolicy.shouldHighlight(
                segmentID: staleSelectedID,
                activeSubtitleID: activeID,
                isEnabled: true
            )
        )
        #expect(
            !SubtitleFrameTrackPlaybackHighlightPolicy.shouldHighlight(
                segmentID: activeID,
                activeSubtitleID: activeID,
                isEnabled: false
            )
        )
    }

    @Test func pausedKeepsEditingHighlightOnEditingRow() {
        let editingID = UUID()

        #expect(
            SubtitleTimelineEditingHighlightPolicy.renderedEditingHighlightID(
                editingSubtitleID: editingID,
                isPlaying: false,
                isSelectedSubtitleLoopPlaybackActive: false
            ) == editingID
        )
    }

    @Test func playbackHandsEditingHighlightOffToActiveSelection() {
        let editingID = UUID()

        #expect(
            SubtitleTimelineEditingHighlightPolicy.renderedEditingHighlightID(
                editingSubtitleID: editingID,
                isPlaying: true,
                isSelectedSubtitleLoopPlaybackActive: false
            ) == nil
        )
    }

    @Test func selectedSubtitleLoopPlaybackKeepsEditingHighlight() {
        let editingID = UUID()

        #expect(
            SubtitleTimelineEditingHighlightPolicy.renderedEditingHighlightID(
                editingSubtitleID: editingID,
                isPlaying: true,
                isSelectedSubtitleLoopPlaybackActive: true
            ) == editingID
        )
    }

    /// Playback suppresses only the stale editing-id path; the current active
    /// subtitle is painted by `SubtitleFrameTrackPlaybackHighlightPolicy`.
    @Test func playbackDoesNotPaintTheStaleEditingID() {
        let editingID = UUID()

        #expect(
            SubtitleTimelineEditingHighlightPolicy.paintedEditingHighlightID(
                editingSubtitleID: editingID,
                isPlaying: true,
                isSelectedSubtitleLoopPlaybackActive: false
            ) == nil
        )
        #expect(
            SubtitleTimelineEditingHighlightPolicy.paintedEditingHighlightID(
                editingSubtitleID: editingID,
                isPlaying: true,
                isSelectedSubtitleLoopPlaybackActive: true
            ) == nil
        )
    }

    /// The other half of the directive: pause restores the highlight.
    @Test func pauseRestoresTheEditingHighlightThroughThePaintedID() {
        let editingID = UUID()

        #expect(
            SubtitleTimelineEditingHighlightPolicy.paintedEditingHighlightID(
                editingSubtitleID: editingID,
                isPlaying: false,
                isSelectedSubtitleLoopPlaybackActive: false
            ) == editingID
        )
    }

    @Test func absentEditingSessionStaysUnhighlightedRegardlessOfPlayback() {
        #expect(
            SubtitleTimelineEditingHighlightPolicy.renderedEditingHighlightID(
                editingSubtitleID: nil,
                isPlaying: false,
                isSelectedSubtitleLoopPlaybackActive: false
            ) == nil
        )
        #expect(
            SubtitleTimelineEditingHighlightPolicy.renderedEditingHighlightID(
                editingSubtitleID: nil,
                isPlaying: true,
                isSelectedSubtitleLoopPlaybackActive: false
            ) == nil
        )
    }

    @Test func retainedHighlightLayerPaintsOnlyCurrentPlaybackRow() {
        let activeID = UUID()

        #expect(
            SubtitleFrameTrackLocalizedHighlightLayerPolicy.orderedRelevantIDs(
                initialActiveSubtitleID: UUID(),
                selectedSubtitleID: UUID(),
                activeSubtitleID: activeID,
                isEnabled: true,
                isTimelineScrubOverrideActive: false
            ) == [activeID]
        )
    }

    @Test func retainedHighlightLayerNeutralizesStaleRowsBeforeCurrentScrubRow() {
        let initialID = UUID()
        let selectedID = UUID()
        let activeID = UUID()

        #expect(
            SubtitleFrameTrackLocalizedHighlightLayerPolicy.orderedRelevantIDs(
                initialActiveSubtitleID: initialID,
                selectedSubtitleID: selectedID,
                activeSubtitleID: activeID,
                isEnabled: false,
                isTimelineScrubOverrideActive: true
            ) == [initialID, selectedID, activeID]
        )
    }

    @Test func retainedHighlightLayerDeduplicatesRowsAndHidesAfterScrubHandoff() {
        let sharedID = UUID()

        #expect(
            SubtitleFrameTrackLocalizedHighlightLayerPolicy.orderedRelevantIDs(
                initialActiveSubtitleID: sharedID,
                selectedSubtitleID: sharedID,
                activeSubtitleID: sharedID,
                isEnabled: false,
                isTimelineScrubOverrideActive: true
            ) == [sharedID]
        )
        #expect(
            SubtitleFrameTrackLocalizedHighlightLayerPolicy.orderedRelevantIDs(
                initialActiveSubtitleID: sharedID,
                selectedSubtitleID: sharedID,
                activeSubtitleID: sharedID,
                isEnabled: false,
                isTimelineScrubOverrideActive: false
            ).isEmpty
        )
    }

    @Test func retainedHighlightLayerPrewarmsThreeReusableScrubLayers() {
        #expect(
            SubtitleFrameTrackLocalizedHighlightLayerPolicy.prewarmLayerCount(
                assignedCount: 0,
                availableCount: 0
            ) == 3
        )
        #expect(
            SubtitleFrameTrackLocalizedHighlightLayerPolicy.prewarmLayerCount(
                assignedCount: 1,
                availableCount: 1
            ) == 1
        )
        #expect(
            SubtitleFrameTrackLocalizedHighlightLayerPolicy.prewarmLayerCount(
                assignedCount: 3,
                availableCount: 2
            ) == 0
        )
    }
}
