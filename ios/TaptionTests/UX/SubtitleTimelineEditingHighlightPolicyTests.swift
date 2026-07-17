import Foundation
import Testing
@testable import Taption

/// Edit-mode editing-row highlight source. Owner directive (재생할 때 웨이브폼
/// 선택되서 색상 바뀌는 부분도 삭제 / 재생 멈추면 하이라이트 되도록): playback
/// paints NO selection chrome at all, and the highlight returns on pause. The
/// earlier "hand off to the active/selected subtitle mid-playback" contract is
/// deliberately reversed.
///
/// This enum resolves the paused editing row and is only one input to
/// `SubtitleFrameTrackView`, whose call site drops every id while `isPlaying`.
/// So `selectedSubtitleLoopPlaybackKeepsEditingHighlight` below still pins this
/// enum's own return value, but that value no longer reaches paint during loop
/// playback — `playbackPaintsNoSelectionChromeEvenWithEditingSessionOpen`
/// pins the composed call-site rule the owner actually asked for. The policy
/// only feeds paint sites — the typing target/keyboard retention never read it.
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

    /// Owner: 재생할 때 ... 색상 바뀌는 부분도 삭제 / 재생 멈추면 하이라이트.
    /// Playing paints nothing even though an editing session is open (the flow
    /// that reaches paint: tap a subtitle, then press play) and even during
    /// selected-subtitle loop playback, which `renderedEditingHighlightID`
    /// alone would still hand the editing row to.
    @Test func playbackPaintsNoSelectionChromeEvenWithEditingSessionOpen() {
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
}
