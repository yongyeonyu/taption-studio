import Testing
import Foundation
@testable import Taption

/// Owner 2026-07-29 second pass: the edit-mode subtitle overlay is a code
/// editor. Return splits the subtitle at the caret, Backspace at column 0 merges
/// it into the row above, and both go through the shipped engines so one key
/// press is one undo entry on a frame-aligned document.
@Suite("EditModeSubtitleOverlayEditingPolicy")
struct EditModeSubtitleOverlayEditingPolicyTests {
    private let fps: Double = 30

    private func segment(
        index: Int,
        startFrame: Int,
        endFrame: Int,
        text: String,
        isGap: Bool = false
    ) -> SubtitleSegment {
        SubtitleSegment(
            index: index,
            start: FrameClockSync.time(for: startFrame, fps: fps),
            end: FrameClockSync.time(for: endFrame, fps: fps),
            text: text,
            isGap: isGap
        )
    }

    // MARK: - Return = split at the caret

    @Test func returnInsideTheTextSplitsAtTheCaret() {
        #expect(
            EditModeSubtitleOverlayEditingPolicy.returnKeyEdit(
                cursor: 4,
                selectionLength: 0,
                textLength: 11
            ) == .splitAtCursor(cursor: 4)
        )
    }

    @Test func returnAtEitherEdgeIsNotAStructuralSplit() {
        // Nothing to break off: keep the pre-existing commit-and-exit contract
        // instead of manufacturing an empty subtitle.
        #expect(
            EditModeSubtitleOverlayEditingPolicy.returnKeyEdit(
                cursor: 0,
                selectionLength: 0,
                textLength: 11
            ) == EditModeSubtitleOverlayEditingPolicy.StructuralEdit.none
        )
        #expect(
            EditModeSubtitleOverlayEditingPolicy.returnKeyEdit(
                cursor: 11,
                selectionLength: 0,
                textLength: 11
            ) == EditModeSubtitleOverlayEditingPolicy.StructuralEdit.none
        )
        #expect(
            EditModeSubtitleOverlayEditingPolicy.returnKeyEdit(
                cursor: 0,
                selectionLength: 0,
                textLength: 0
            ) == EditModeSubtitleOverlayEditingPolicy.StructuralEdit.none
        )
    }

    @Test func returnOverASelectionIsAReplaceNotABreak() {
        #expect(
            EditModeSubtitleOverlayEditingPolicy.returnKeyEdit(
                cursor: 3,
                selectionLength: 4,
                textLength: 11
            ) == EditModeSubtitleOverlayEditingPolicy.StructuralEdit.none
        )
    }

    // MARK: - Backspace = merge with the previous row

    @Test func backspaceAtColumnZeroMergesWithThePreviousSubtitle() {
        #expect(
            EditModeSubtitleOverlayEditingPolicy.backspaceEdit(
                cursor: 0,
                selectionLength: 0,
                hasPreviousSubtitle: true
            ) == .mergeWithPrevious
        )
    }

    @Test func backspaceIsAnOrdinaryDeleteAnywhereElse() {
        // Deleting the first character is (0, 1) at the *text view* level, which
        // never reaches this policy — but a caret past column 0, a selection, or
        // a missing predecessor all must stay ordinary.
        #expect(
            EditModeSubtitleOverlayEditingPolicy.backspaceEdit(
                cursor: 1,
                selectionLength: 0,
                hasPreviousSubtitle: true
            ) == EditModeSubtitleOverlayEditingPolicy.StructuralEdit.none
        )
        #expect(
            EditModeSubtitleOverlayEditingPolicy.backspaceEdit(
                cursor: 0,
                selectionLength: 3,
                hasPreviousSubtitle: true
            ) == EditModeSubtitleOverlayEditingPolicy.StructuralEdit.none
        )
        #expect(
            EditModeSubtitleOverlayEditingPolicy.backspaceEdit(
                cursor: 0,
                selectionLength: 0,
                hasPreviousSubtitle: false
            ) == EditModeSubtitleOverlayEditingPolicy.StructuralEdit.none
        )
    }

    @Test func onlyACollapsedCaretAtOffsetZeroReachesTheMergeHandler() {
        #expect(
            SubtitleTextDocumentStartDeletePolicy.consumesDeleteBackward(
                selectedRange: NSRange(location: 0, length: 0),
                hasHandler: true
            )
        )
        // Deleting the first character must stay an ordinary delete.
        #expect(
            SubtitleTextDocumentStartDeletePolicy.consumesDeleteBackward(
                selectedRange: NSRange(location: 0, length: 1),
                hasHandler: true
            ) == false
        )
        #expect(
            SubtitleTextDocumentStartDeletePolicy.consumesDeleteBackward(
                selectedRange: NSRange(location: 3, length: 0),
                hasHandler: true
            ) == false
        )
        // Surfaces that did not opt in keep UIKit's behaviour untouched.
        #expect(
            SubtitleTextDocumentStartDeletePolicy.consumesDeleteBackward(
                selectedRange: NSRange(location: 0, length: 0),
                hasHandler: false
            ) == false
        )
    }

    @Test func mergeTargetSkipsSilenceRowsAndStopsAtTheDocumentStart() {
        let first = segment(index: 0, startFrame: 0, endFrame: 30, text: "one")
        let gap = segment(index: 1, startFrame: 30, endFrame: 45, text: "", isGap: true)
        let second = segment(index: 2, startFrame: 45, endFrame: 90, text: "two")
        let rows = [first, gap, second]

        #expect(
            EditModeSubtitleOverlayEditingPolicy.mergeTargetIndex(
                in: rows,
                currentSegmentID: second.id
            ) == 0
        )
        #expect(
            EditModeSubtitleOverlayEditingPolicy.mergeTargetIndex(
                in: rows,
                currentSegmentID: first.id
            ) == nil
        )
        // A silence row is not an editable subtitle, so it never merges.
        #expect(
            EditModeSubtitleOverlayEditingPolicy.mergeTargetIndex(
                in: rows,
                currentSegmentID: gap.id
            ) == nil
        )
    }

    // MARK: - Split time = caret ratio, on the frame grid

    @Test func splitFrameFollowsTheCaretRatio() {
        // 100 frames, caret exactly halfway through the text.
        #expect(
            EditModeSubtitleOverlayEditingPolicy.splitFrame(
                startFrame: 100,
                endFrame: 200,
                minimumFrames: 3,
                cursor: 5,
                textLength: 10
            ) == 150
        )
        #expect(
            EditModeSubtitleOverlayEditingPolicy.splitFrame(
                startFrame: 0,
                endFrame: 100,
                minimumFrames: 3,
                cursor: 2,
                textLength: 10
            ) == 20
        )
    }

    @Test func splitFrameIsAlwaysAnIntegerFrameInsideTheLegalWindow() {
        let start = 41
        let end = 137
        let minimum = 3
        for cursor in 0...20 {
            guard let frame = EditModeSubtitleOverlayEditingPolicy.splitFrame(
                startFrame: start,
                endFrame: end,
                minimumFrames: minimum,
                cursor: cursor,
                textLength: 20
            ) else {
                Issue.record("expected a split frame for cursor \(cursor)")
                continue
            }
            #expect(frame >= start + minimum)
            #expect(frame <= end - minimum)
            // Contract 8: the boundary is an integer frame, so the times the
            // engine derives with `FrameClockSync.time(for:fps:)` land exactly
            // on the grid — no residual fractional seconds.
            let seconds = FrameClockSync.time(for: frame, fps: fps)
            #expect(FrameClockSync.frame(for: seconds, fps: fps, mode: .nearest) == frame)
        }
    }

    @Test func aSubtitleTooShortToHoldTwoHalvesRefusesTheSplit() {
        #expect(
            EditModeSubtitleOverlayEditingPolicy.splitFrame(
                startFrame: 10,
                endFrame: 14,
                minimumFrames: 3,
                cursor: 2,
                textLength: 4
            ) == nil
        )
        // Exactly two minimum halves is the smallest legal split.
        #expect(
            EditModeSubtitleOverlayEditingPolicy.splitFrame(
                startFrame: 10,
                endFrame: 16,
                minimumFrames: 3,
                cursor: 2,
                textLength: 4
            ) == 13
        )
    }

    @Test func minimumSplitFramesMatchesTheEngineTolerance() {
        // `ContentViewModel.splitSubtitleSegment` derives `max(1, ceil(0.1s))`.
        for fps in [24.0, 25.0, 29.97, 30.0, 60.0] {
            #expect(
                EditModeSubtitleOverlayEditingPolicy.minimumSplitFrames(fps: fps)
                    == max(1, FrameClockSync.frame(for: 0.1, fps: fps, mode: .ceil))
            )
        }
    }

    // MARK: - Merge geometry

    @MainActor
    @Test func mergeSpansPreviousStartToCurrentEndAndKeepsThePreviousRow() {
        let previous = segment(index: 0, startFrame: 30, endFrame: 90, text: "hello")
        let current = segment(index: 1, startFrame: 90, endFrame: 150, text: "world")
        let selection = EditModeSubtitleOverlayEditingPolicy.mergeSelection(
            previous: previous,
            current: current,
            fps: fps
        )
        // Owner: "시간은 앞 자막 시작 ~ 뒤 자막 끝."
        #expect(selection.startFrame == 30)
        #expect(selection.endFrame == 150)
        // A code editor's Backspace joins into the line above, so the surviving
        // row is the predecessor.
        #expect(selection.anchorSegmentID == previous.id)
        #expect(selection.selectedSegmentIDs == [previous.id, current.id])
        // `mergeSubtitleSelection` needs >= 2 rows to run at all.
        #expect(selection.allowsMerge)
    }

    @Test func mergedBoundsStayOnTheFrameGrid() {
        let previous = segment(index: 0, startFrame: 37, endFrame: 91, text: "a")
        let current = segment(index: 1, startFrame: 91, endFrame: 142, text: "b")
        let selection = EditModeSubtitleOverlayEditingPolicy.mergeFrameBounds(
            previous: previous,
            current: current,
            fps: fps
        )
        for frame in [selection.startFrame, selection.endFrame] {
            let seconds = FrameClockSync.time(for: frame, fps: fps)
            #expect(FrameClockSync.frame(for: seconds, fps: fps, mode: .nearest) == frame)
        }
    }

    // MARK: - Return → Backspace round trip

    @Test func splittingAtAWordBoundaryAndMergingBackRestoresTheOriginal() {
        let original = "hello world"
        let cursor = 5 // just before the space
        let startFrame = 30
        let endFrame = 150

        guard let splitFrame = EditModeSubtitleOverlayEditingPolicy.splitFrame(
            startFrame: startFrame,
            endFrame: endFrame,
            minimumFrames: 3,
            cursor: cursor,
            textLength: original.count
        ) else {
            Issue.record("expected a split frame")
            return
        }
        let parts = SubtitleTextSlice.parts(in: original, at: cursor)
        #expect(parts.left == "hello")
        #expect(parts.right == "world")

        // The two subtitles the split engine would produce.
        let left = segment(index: 0, startFrame: startFrame, endFrame: splitFrame, text: parts.left)
        let right = segment(index: 1, startFrame: splitFrame, endFrame: endFrame, text: parts.right)

        // Backspace at column 0 of the right half.
        let bounds = EditModeSubtitleOverlayEditingPolicy.mergeFrameBounds(
            previous: left,
            current: right,
            fps: fps
        )
        #expect(bounds.startFrame == startFrame)
        #expect(bounds.endFrame == endFrame)

        // `mergeSubtitleSelection` joins single-line merges on whitespace, which
        // reproduces the original exactly at a word boundary.
        let mergedText = [parts.left, parts.right]
            .flatMap { $0.split(whereSeparator: { $0.isWhitespace }) }
            .map(String.init)
            .joined(separator: " ")
        #expect(mergedText == original)
    }

    @Test func aMidWordSplitRoundTripsToTheWhitespaceNormalisedForm() {
        // Documented, deliberate: `SubtitleTextSlice.parts` trims each half and
        // the shipped merge engine re-joins on whitespace, so a mid-word break
        // comes back with a space. Reimplementing either side to make this byte
        // exact would fork the split/merge engines — which is what the frame and
        // undo contracts forbid — so the normalisation is pinned instead.
        let parts = SubtitleTextSlice.parts(in: "abcdef", at: 3)
        #expect(parts.left == "abc")
        #expect(parts.right == "def")
        let merged = [parts.left, parts.right]
            .flatMap { $0.split(whereSeparator: { $0.isWhitespace }) }
            .map(String.init)
            .joined(separator: " ")
        #expect(merged == "abc def")
    }

    @MainActor
    @Test func theCaretRatioIsTheInverseOfTheSplitPopupsFrameToCursorMapping() {
        // `SubtitleSplitDraftState.init` maps a split frame onto a character
        // cursor with the same ratio; Return runs it the other way. Pinning the
        // round trip is what stops the caret the user sees and the boundary the
        // engine gets from drifting apart.
        let startFrame = 0
        let endFrame = 100
        let text = "0123456789"
        let source = segment(index: 0, startFrame: startFrame, endFrame: endFrame, text: text)
        for cursor in 1..<text.count {
            guard let frame = EditModeSubtitleOverlayEditingPolicy.splitFrame(
                startFrame: startFrame,
                endFrame: endFrame,
                minimumFrames: 1,
                cursor: cursor,
                textLength: text.count
            ) else {
                Issue.record("expected a split frame for cursor \(cursor)")
                continue
            }
            let draft = SubtitleSplitDraftState(segment: source, splitFrame: frame, fps: fps)
            #expect(draft.textCursor == cursor)
        }
    }

    // MARK: - Playhead follow

    @Test func tappingANeighbourRowMovesThePlayheadButRetappingTheCurrentOneDoesNot() {
        let current = UUID()
        let neighbour = UUID()
        #expect(
            EditModeSubtitleOverlayEditingPolicy.movesPlayheadForTappedRow(
                tappedSegmentID: neighbour,
                currentSegmentID: current
            )
        )
        #expect(
            EditModeSubtitleOverlayEditingPolicy.movesPlayheadForTappedRow(
                tappedSegmentID: current,
                currentSegmentID: current
            ) == false
        )
    }

    @Test func thePlayheadMoveMustGoThroughTheLivePositionBus() {
        #expect(EditModeSubtitleOverlayEditingPolicy.playheadMoveRoutesThroughLivePositionBus)
    }

    /// The overlay's tap handler calls `callbacks.onSelectSubtitleSegment`, which
    /// is `selectTimelineSubtitleSegment` → `onSelectSubtitleWithPlayhead` →
    /// `ContentViewModel.selectSubtitleAndSyncPlayback` → `seek(toFrame:…)`.
    /// That last hop is where the 2026-07-29 fix publishes the committed frame
    /// on `playTimePublisher`; a refactor that reaches for the playback
    /// controller directly would reintroduce the 260–418 ms lag.
    @Test func overlayRowTapIsWiredToTheSelectWithPlayheadCallback() throws {
        let mount = try sourceText(
            "Taption/UI/Release/Landscape/EditMode/EditorCanvasView+LandscapeEditingFrames.swift"
        )
        #expect(mount.contains("onSelectRow: { callbacks.onSelectSubtitleSegment($0, nil) }"))

        let route = try sourceText(
            "Taption/UI/Release/EditMode/EditorCanvasView+SubtitleSegmentEditMode.swift"
        )
        #expect(route.contains("onSelectSubtitleWithPlayhead(segmentID, preferredFrame)"))
    }

    /// Both structural edits must call the shipped engines, never a private
    /// reimplementation — that is what keeps one key press at one undo entry and
    /// the resulting times on the frame grid.
    @Test func structuralEditsCallTheShippedSplitAndMergeEngines() throws {
        let actions = try sourceText(
            "Taption/UI/Release/EditMode/EditorCanvasView+SubtitleOverlayEditing.swift"
        )
        // The blue-scissors engine terminal.
        #expect(actions.contains("onSplitSubtitleSegment(segmentID, splitFrame, parts.left, parts.right)"))
        // The lasso-popup merge engine terminal.
        #expect(actions.contains("onMergeSubtitleSelection(selection, .singleLine)"))
        // No second implementation crept in.
        for forbiddenCall in [
            #"(?m)^\s*registerSubtitleEdit\s*\("#,
            #"(?m)^\s*subtitles\.insert\s*\("#,
            #"(?m)^\s*subtitles\.remove\s*\("#
        ] {
            #expect(
                actions.range(of: forbiddenCall, options: .regularExpression) == nil,
                "Overlay actions must delegate structural edits to the shipped engines."
            )
        }
    }

    private func sourceText(_ path: String) throws -> String {
        let iosRoot = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        return try String(
            contentsOf: iosRoot.appendingPathComponent(path),
            encoding: .utf8
        )
    }
}
