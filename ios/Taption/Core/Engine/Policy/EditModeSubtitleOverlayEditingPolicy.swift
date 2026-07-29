import CoreGraphics
import Foundation

/// Owner 2026-07-29 (second pass, device build 667). The edit-mode subtitle
/// overlay stops being a viewer and becomes a **code editor**:
///
/// > "자막 프롬프트는 로그처럼 텍스트만 나오게 해줘. 1줄로. 배경이나 이런거
/// >  필요없어. 마치 vscode같은 코드편집기처럼 텍스트가 보이고 이 텍스트도
/// >  선택되서 편집되게 하는거야."
///
/// The consequence that drives this whole policy: **line structure IS subtitle
/// structure.** In a code editor `Return` breaks one line into two and a
/// `Backspace` at column 0 joins the line into the one above. Mapped onto
/// subtitles that means Return *splits* a subtitle and a leading Backspace
/// *merges* it into its predecessor — subtitle split/merge from the keyboard,
/// with no scissors button.
///
/// ### Why this file holds only decisions
/// The mutations themselves are **not** reimplemented here. Split routes into
/// the shipped `ContentViewModel.splitSubtitleSegment(segmentID:splitFrame:
/// leftText:rightText:)` (the same engine the blue scissors uses) and merge
/// routes into the shipped `ContentViewModel.mergeSubtitleSelection(_:mergeStyle:)`
/// (the same engine the lasso popup uses). A second implementation would fork
/// the undo granularity and the frame grid, which is exactly what contract 8
/// and the single-entry undo convention forbid.
nonisolated enum EditModeSubtitleOverlayEditingPolicy {
    /// What a key press means for *document structure* — never for the text
    /// content, which UIKit already owns.
    enum StructuralEdit: Equatable, Sendable {
        /// Return pressed strictly inside the subtitle text.
        case splitAtCursor(cursor: Int)
        /// Backspace pressed at offset 0 with a collapsed caret.
        case mergeWithPrevious
        /// Let UIKit / the existing commit path handle the key normally.
        case none
    }

    // MARK: - Return

    /// Owner: "Enter (자막 중간) → 그 지점에서 자막을 둘로 나눔."
    ///
    /// Strictly *inside*: a caret parked at offset 0 or at the very end has no
    /// interior split point, so it keeps the pre-existing Return contract
    /// (commit + exit) instead of manufacturing an empty subtitle. A non-empty
    /// selection is a replace, not a break, so it is also left alone.
    static func returnKeyEdit(
        cursor: Int,
        selectionLength: Int,
        textLength: Int
    ) -> StructuralEdit {
        guard selectionLength == 0,
              textLength > 0,
              cursor > 0,
              cursor < textLength else {
            return .none
        }
        return .splitAtCursor(cursor: cursor)
    }

    // MARK: - Backspace

    /// Owner: "Backspace (자막 맨 앞) → 앞 자막과 합침."
    ///
    /// Only a collapsed caret at offset 0 with a predecessor merges. Everything
    /// else is an ordinary character delete that UIKit performs itself.
    static func backspaceEdit(
        cursor: Int,
        selectionLength: Int,
        hasPreviousSubtitle: Bool
    ) -> StructuralEdit {
        guard selectionLength == 0,
              cursor == 0,
              hasPreviousSubtitle else {
            return .none
        }
        return .mergeWithPrevious
    }

    // MARK: - Split time

    /// Owner-confirmed: "그 비율대로" — the caret's character ratio picks the
    /// timeline boundary.
    ///
    /// This is not a new convention. `SubtitleSplitDraftState.init` already maps
    /// the split *frame* onto a character cursor with the same ratio, and
    /// `SubtitleTextSlice.separatorRatio(cursor:textLength:)` is the shipped
    /// cursor→ratio function the split popup draws its separator with. Return
    /// simply runs that existing relation in the other direction, so the caret
    /// the user sees and the boundary the engine gets cannot disagree.
    ///
    /// Word boundaries / speech energy were considered and rejected for the
    /// default: both would move the boundary away from the caret the user just
    /// placed, which is precisely the affordance the owner asked for. The
    /// engine's own `minimumFrames` clamp already prevents a degenerate half.
    ///
    /// The result is an `Int` frame, so contract 8 (frame grid) holds by
    /// construction — the engine converts it back with `FrameClockSync.time(for:fps:)`
    /// and never sees a fractional second.
    static func splitFrame(
        startFrame: Int,
        endFrame: Int,
        minimumFrames: Int,
        cursor: Int,
        textLength: Int
    ) -> Int? {
        let resolvedMinimum = max(1, minimumFrames)
        let span = endFrame - startFrame
        guard span >= resolvedMinimum * 2 else { return nil }
        let ratio = Double(
            SubtitleTextSlice.separatorRatio(cursor: cursor, textLength: textLength)
        )
        let raw = startFrame + Int((Double(span) * ratio).rounded())
        return max(startFrame + resolvedMinimum, min(endFrame - resolvedMinimum, raw))
    }

    /// The same `minimumFrames` the split engine derives, so the overlay never
    /// offers a split the engine will then refuse.
    /// (`ContentViewModel.splitSubtitleSegment` uses `max(1, ceil(0.1s))`.)
    static func minimumSplitFrames(fps: Double) -> Int {
        max(1, FrameClockSync.frame(for: 0.1, fps: fps, mode: .ceil))
    }

    // MARK: - Merge geometry

    /// Owner: "시간은 앞 자막 시작 ~ 뒤 자막 끝."
    ///
    /// Expressed as the *existing* lasso selection value so the merge runs
    /// through `mergeSubtitleSelection`, which already takes its merged start /
    /// end straight from `selection.startFrame` / `selection.endFrame` and
    /// registers exactly one `registerSubtitleEdit(before:)` — one undo entry
    /// covering both rows, which is requirement 1.
    ///
    /// The anchor is the *previous* subtitle: a code editor's Backspace joins
    /// the current line into the one above, so the surviving row must be the
    /// predecessor.
    /// `@MainActor` only because `SubtitleSegmentSelectionActionState`'s
    /// initializer is — the computation itself is pure. The frame arithmetic
    /// below is separately exposed as `mergeFrameBounds` so it stays provable
    /// without hopping onto the main actor.
    @MainActor
    static func mergeSelection(
        previous: SubtitleSegment,
        current: SubtitleSegment,
        fps: Double
    ) -> SubtitleSegmentSelectionActionState {
        let bounds = mergeFrameBounds(previous: previous, current: current, fps: fps)
        return SubtitleSegmentSelectionActionState(
            anchorSegmentID: previous.id,
            selectedSegmentIDs: [previous.id, current.id],
            targetSegmentID: current.id,
            direction: .next,
            startFrame: bounds.startFrame,
            endFrame: bounds.endFrame
        )
    }

    struct MergeFrameBounds: Equatable, Sendable {
        let startFrame: Int
        let endFrame: Int
    }

    /// Owner: "시간은 앞 자막 시작 ~ 뒤 자막 끝", expressed in integer frames so
    /// the merged subtitle lands exactly on the grid (contract 8).
    static func mergeFrameBounds(
        previous: SubtitleSegment,
        current: SubtitleSegment,
        fps: Double
    ) -> MergeFrameBounds {
        let previousRange = FrameClockSync.segmentFrameRange(for: previous, fps: fps)
        let currentRange = FrameClockSync.segmentFrameRange(for: current, fps: fps)
        return MergeFrameBounds(
            startFrame: min(previousRange.lowerBound, currentRange.lowerBound),
            endFrame: max(previousRange.upperBound, currentRange.upperBound)
        )
    }

    /// The predecessor a leading Backspace merges into.
    ///
    /// Gap/silence rows are not mergeable subtitles, so they are skipped rather
    /// than merged — otherwise Backspace would silently swallow a silence row.
    static func mergeTargetIndex(
        in subtitles: [SubtitleSegment],
        currentSegmentID: UUID
    ) -> Int? {
        guard let currentIndex = subtitles.firstIndex(where: { $0.id == currentSegmentID }),
              !subtitles[currentIndex].isGap else {
            return nil
        }
        var candidate = currentIndex - 1
        while candidate >= 0 {
            if !subtitles[candidate].isGap {
                return candidate
            }
            candidate -= 1
        }
        return nil
    }

    // MARK: - Playhead follow

    /// Owner: "재생 중 아닌 줄 편집 시 → 그 자막으로 플레이헤드 이동."
    ///
    /// Only a row that is not already current moves the playhead; re-tapping the
    /// current row must not re-seek (that would fight an in-progress edit and
    /// re-publish on the live position bus for nothing).
    static func movesPlayheadForTappedRow(
        tappedSegmentID: UUID,
        currentSegmentID: UUID?
    ) -> Bool {
        tappedSegmentID != currentSegmentID
    }

    /// The seek must go through `selectTimelineSubtitleSegment` →
    /// `onSelectSubtitleWithPlayhead` → `ContentViewModel
    /// .selectSubtitleAndSyncPlayback` → `seek(toFrame:exact:clearsSelection:)`.
    ///
    /// That last hop is the one fixed on 2026-07-29 (`16acb50c5`) so a discrete
    /// seek publishes its committed frame on the live position bus
    /// (`playTimePublisher`) — without it the retained timeline lanes lagged the
    /// jump by 260–418 ms. Pinned as a named constant so a refactor that reaches
    /// for `playbackController.seek` directly fails a test instead of silently
    /// reintroducing the drift.
    static let playheadMoveRoutesThroughLivePositionBus = true
}
