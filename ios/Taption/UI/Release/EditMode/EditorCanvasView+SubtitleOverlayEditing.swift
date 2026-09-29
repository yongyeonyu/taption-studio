import Foundation
import SwiftUI

/// Owner 2026-07-29 second pass: the edit-mode subtitle overlay's keyboard
/// contract, wired to the **already shipped** split and merge engines.
///
/// Both entry points are deliberately thin. They resolve geometry, ask
/// `EditModeSubtitleOverlayEditingPolicy` for the decision, and then call the
/// same engine the touch UI calls:
///
/// | overlay key | engine | touch equivalent |
/// |---|---|---|
/// | Return mid-text | `onSplitSubtitleSegment` → `ContentViewModel.splitSubtitleSegment` | blue scissors (`SpecialButtonCatalog.cutSubtitle`) |
/// | Backspace at col 0 | `onMergeSubtitleSelection` → `ContentViewModel.mergeSubtitleSelection` | lasso popup merge |
///
/// Reusing them is what keeps undo granularity and the frame grid identical
/// between the keyboard and the buttons: each engine takes one `before`
/// snapshot and calls `registerSubtitleEdit` exactly once, so a split or a merge
/// — however many rows it touches — is a single undo entry.
extension EditorCanvasView {
    /// Return inside the subtitle text: split it at the caret.
    ///
    /// - Returns: `true` when the key was consumed (the split ran), so the text
    ///   view neither commits-and-exits nor inserts a soft break.
    @discardableResult
    func splitSubtitleFromOverlayCursor(
        segmentID: UUID,
        cursor: Int,
        text: String
    ) -> Bool {
        guard let segment = timelineSubtitles.first(where: { $0.id == segmentID && !$0.isGap }) else {
            return false
        }
        let fps = videoState.normalizedFPS
        let range = FrameClockSync.segmentFrameRange(for: segment, fps: fps)
        guard let splitFrame = EditModeSubtitleOverlayEditingPolicy.splitFrame(
            startFrame: range.lowerBound,
            endFrame: range.upperBound,
            minimumFrames: EditModeSubtitleOverlayEditingPolicy.minimumSplitFrames(fps: fps),
            cursor: cursor,
            textLength: text.count
        ) else {
            // Too short to split into two legal halves — the engine would refuse
            // it too, so do not consume the key.
            return false
        }
        let parts = SubtitleTextSlice.parts(in: text, at: cursor)
        guard !parts.left.isEmpty, !parts.right.isEmpty else { return false }

        logEditorInteractionTrace(
            action: "subtitle_split",
            phase: "requested",
            source: "edit_mode_overlay_return",
            fields: [
                "target_segment_id": .string(segmentID.uuidString),
                "split_frame": .int(splitFrame),
                "text_cursor": .int(cursor),
                "text_length": .int(text.count)
            ],
            flush: true
        )
        // Any half-open split popup would otherwise commit a stale draft on top
        // of this one.
        pendingSubtitleSplitDraft = nil
        onSplitSubtitleSegment(segmentID, splitFrame, parts.left, parts.right)
        return true
    }

    /// Backspace with a collapsed caret at column 0: merge into the row above.
    ///
    /// - Returns: `true` when the key was consumed (the merge ran).
    @discardableResult
    func mergeSubtitleWithPreviousFromOverlay(segmentID: UUID) -> Bool {
        let rows = timelineSubtitles
        guard let previousIndex = EditModeSubtitleOverlayEditingPolicy.mergeTargetIndex(
            in: rows,
            currentSegmentID: segmentID
        ),
            let current = rows.first(where: { $0.id == segmentID }) else {
            return false
        }
        let previous = rows[previousIndex]
        let selection = EditModeSubtitleOverlayEditingPolicy.mergeSelection(
            previous: previous,
            current: current,
            fps: videoState.normalizedFPS
        )
        logEditorInteractionTrace(
            action: "subtitle_merge",
            phase: "requested",
            source: "edit_mode_overlay_backspace",
            fields: [
                "target_segment_id": .string(segmentID.uuidString),
                "previous_segment_id": .string(previous.id.uuidString),
                "start_frame": .int(selection.startFrame),
                "end_frame": .int(selection.endFrame)
            ],
            flush: true
        )
        pendingSubtitleSelectionAction = nil
        onMergeSubtitleSelection(selection, .singleLine)
        continueEditingAfterOverlayMerge(into: previous)
        return true
    }

    /// The merge removes the row being edited; without a retarget the edit
    /// session keeps pointing at the removed row, its text view unmounts and
    /// the keyboard drops (RVD928V250 #7). Keep editing the merged row with the
    /// caret at the join, like a text editor's Backspace at line start.
    private func continueEditingAfterOverlayMerge(into previous: SubtitleSegment) {
        guard editorMode.isEditing else { return }
        // Same whitespace normalization as the merge engine's single-line text.
        let joinOffset = previous.text
            .replacingOccurrences(of: "\u{2028}", with: "\n")
            .split(whereSeparator: { $0.isWhitespace })
            .joined(separator: " ")
            .utf16.count
        textInputNavigationController.requestDocumentEndCaretOnNextFocus(
            for: previous.id,
            utf16Offset: joinOffset
        )
        textInputNavigationController.prepareFastNavigationFocusAcquisition(to: previous.id)
        beginTimelineSubtitleTextEditing(
            previous.id,
            syncPlayback: false,
            recenterSelection: false
        )
    }
}
