import Foundation
import Testing
@testable import Taption

/// Edit-mode playback highlight handoff (owner: 재생 중 하이라이트 즉시 전환):
/// while playback runs, the strip must stop painting the pinned editing-row
/// chrome so the highlight can follow the active/selected subtitle across
/// boundaries; paused (and selected-subtitle loop playback) keep the editing
/// chrome exactly as before. The policy only feeds paint sites — the typing
/// target/keyboard retention never read it.
struct SubtitleTimelineEditingHighlightPolicyTests {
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
}
