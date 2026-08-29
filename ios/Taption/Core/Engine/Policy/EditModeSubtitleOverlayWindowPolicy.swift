import CoreGraphics
import Foundation

/// In edit mode the left subtitle editor panel is gone. An expanded row overlay
/// rides on top of the touch widget instead, showing one previous row, the
/// current row in the second slot, and as many following rows as fit.
///
/// This policy owns the *selection* half of that contract so the window can be
/// proven without a live SwiftUI pass:
///
/// - The window always has at least three slots. Document boundaries do **not**
///   slide it — missing rows remain reserved so the current subtitle stays in
///   the second slot at the first and last subtitle too.
/// - Gap/silence rows participate exactly like normal rows: the owner asked for
///   "일반 모드에서 보이는 항목 전부", and normal mode lists gap rows.
nonisolated enum EditModeSubtitleOverlayWindowPolicy {
    enum Slot: String, Equatable, Sendable {
        case previous
        case current
        case next
        case following
    }

    struct Entry: Equatable, Sendable {
        let slot: Slot
        let relativeOffset: Int
        /// `nil` at a document boundary — the slot is still reserved.
        let segmentIndex: Int?

        /// Stable accessibility suffix. The original previous/current/next IDs
        /// remain unchanged; expanded following rows receive unique offsets.
        var accessibilitySuffix: String {
            switch slot {
            case .previous, .current, .next:
                slot.rawValue
            case .following:
                "following_\(relativeOffset)"
            }
        }
    }

    struct Window: Equatable, Sendable {
        let entries: [Entry]

        var isEmpty: Bool {
            entries.allSatisfy { $0.segmentIndex == nil }
        }

        var currentSegmentIndex: Int? {
            entries.first(where: { $0.slot == .current })?.segmentIndex
        }

        static let empty = Window(entries: [
            Entry(slot: .previous, relativeOffset: -1, segmentIndex: nil),
            Entry(slot: .current, relativeOffset: 0, segmentIndex: nil),
            Entry(slot: .next, relativeOffset: 1, segmentIndex: nil)
        ])
    }

    static let minimumVisibleRowCount = 3

    static func visibleRowCount(
        availableHeight: CGFloat,
        rowHeight: CGFloat,
        topPadding: CGFloat,
        rowSpacing: CGFloat
    ) -> Int {
        guard availableHeight > 0, rowHeight > 0 else {
            return minimumVisibleRowCount
        }
        let spacing = max(0, rowSpacing)
        let usableHeight = max(0, availableHeight - max(0, topPadding))
        let fittedCount = Int((usableHeight + spacing) / (rowHeight + spacing))
        return max(minimumVisibleRowCount, fittedCount)
    }

    /// Resolves which subtitle the overlay treats as "current".
    ///
    /// Playback always wins so the second row follows the canonical active
    /// subtitle while the edit session is retained with its caret suspended.
    /// When stopped, editing target wins over selection and playhead state.
    static func currentSegmentID(
        isPlaying: Bool = false,
        editingSubtitleID: UUID?,
        selectedSubtitleID: UUID?,
        activeSubtitleID: UUID?
    ) -> UUID? {
        if isPlaying {
            return activeSubtitleID
        }
        return editingSubtitleID ?? selectedSubtitleID ?? activeSubtitleID
    }

    /// Builds a second-row-anchored window around `currentSegmentID`.
    ///
    /// `subtitleIDs` must be the rendered row order (the same array the timeline
    /// subtitle track draws), so the overlay's neighbours are the visual
    /// neighbours and not a re-sorted view.
    static func window(
        subtitleIDs: [UUID],
        currentSegmentID: UUID?,
        visibleRowCount: Int = minimumVisibleRowCount
    ) -> Window {
        let resolvedRowCount = max(minimumVisibleRowCount, visibleRowCount)
        guard let currentSegmentID,
              let currentIndex = subtitleIDs.firstIndex(of: currentSegmentID) else {
            return emptyWindow(visibleRowCount: resolvedRowCount)
        }
        return Window(entries: (0..<resolvedRowCount).map { rowIndex in
            let relativeOffset = rowIndex - 1
            let candidateIndex = currentIndex + relativeOffset
            return Entry(
                slot: slot(for: relativeOffset),
                relativeOffset: relativeOffset,
                segmentIndex: subtitleIDs.indices.contains(candidateIndex)
                    ? candidateIndex
                    : nil
            )
        })
    }

    private static func emptyWindow(visibleRowCount: Int) -> Window {
        Window(entries: (0..<visibleRowCount).map { rowIndex in
            let relativeOffset = rowIndex - 1
            return Entry(
                slot: slot(for: relativeOffset),
                relativeOffset: relativeOffset,
                segmentIndex: nil
            )
        })
    }

    private static func slot(for relativeOffset: Int) -> Slot {
        switch relativeOffset {
        case -1:
            .previous
        case 0:
            .current
        case 1:
            .next
        default:
            .following
        }
    }

    /// Spec 4: the overlay is a viewer until a *keyboard* edit session exists.
    /// F2 or a subtitle-segment touch opens that session; nothing else does.
    /// When it is open the current line is emphasised ("진해지면서") and the
    /// caret lives in the timeline subtitle segment.
    static func emphasisesCurrentLine(editingSubtitleID: UUID?) -> Bool {
        editingSubtitleID != nil
    }

    /// Owner 2026-07-29 **second pass** (device build 667) reversed the morning
    /// "표시만 하는거야" decision:
    ///
    /// > "마치 vscode같은 코드편집기처럼 텍스트가 보이고 이 텍스트도 선택되서
    /// >  편집되게 하는거야."
    ///
    /// The overlay now takes touches: tapping a glyph places the caret there.
    /// Kept as a named policy so the reversal is a single reviewable value.
    static let allowsHitTesting = true

    /// Spec 2: the delete "X" that normal-mode rows carry is dropped, because
    /// the overlay is view-only.
    static let showsDeleteControl = false
}

/// Owner 2026-07-29 spec 8: the overlay sits at the TOP of the touch widget, on
/// the side OPPOSITE the special-button column, and its text aligns to the side
/// it is on.
///
/// The side is not a new setting — it is the complement of the existing
/// `EditorInterfaceSettings.trackpadToolColumnSide` flip that the special column
/// already reads through `TimelineTrackpadControlColumnPolicy
/// .showsControlColumnOnLeft(toolColumnSide:)`. Deriving both sides from that one
/// input is what makes "never on the same side as the special buttons" an
/// invariant instead of two independent constants that can drift apart.
nonisolated enum EditModeSubtitleOverlayPlacementPolicy {
    enum Side: String, Equatable, Sendable {
        case leading
        case trailing
    }

    /// Where the special-button / zoom column lives for a given setting.
    static func specialColumnSide(
        toolColumnSide: EditorInterfaceSettings.TrackpadToolColumnSide
    ) -> Side {
        TimelineTrackpadControlColumnPolicy.showsControlColumnOnLeft(
            toolColumnSide: toolColumnSide
        ) ? .leading : .trailing
    }

    /// The overlay's side: always the complement of the special column.
    static func overlaySide(
        toolColumnSide: EditorInterfaceSettings.TrackpadToolColumnSide
    ) -> Side {
        specialColumnSide(toolColumnSide: toolColumnSide) == .leading
            ? .trailing
            : .leading
    }

    /// Spec 8: "왼쪽에 있으면 왼쪽 정렬, 오른쪽에 있으면 오른쪽 정렬" — the
    /// horizontal text alignment follows the side, it is not independent.
    static func textAlignment(for side: Side) -> TextAlignmentKind {
        side == .leading ? .leading : .trailing
    }

    enum TextAlignmentKind: String, Equatable, Sendable {
        case leading
        case trailing
    }
}

/// Spec 10: during playback the overlay follows the playhead, so it must refresh
/// on subtitle-boundary crossings only — never once per displayed frame. The
/// shared `PlaybackActiveSubtitleVisualTransactionBus` already fires per tick and
/// flags the boundary ticks, so this policy is the single gate every overlay
/// update passes through.
nonisolated enum EditModeSubtitleOverlayRefreshPolicy {
    /// `true` only when the rendered window would actually change identity.
    ///
    /// The bus emits on every playback tick; comparing the resolved current
    /// segment id (not the frame) collapses a whole subtitle's worth of ticks
    /// into one refresh. A boundary tick whose id is unchanged (a scrub that
    /// lands back inside the same subtitle) is still dropped.
    static func shouldRefresh(
        renderedSegmentID: UUID?,
        incomingSegmentID: UUID?
    ) -> Bool {
        renderedSegmentID != incomingSegmentID
    }

    /// Playback transactions remain authoritative even while an edit session
    /// is retained; the caret is suspended and restored separately on stop.
    static func acceptsPlaybackDrivenSegment(isPlaying: Bool) -> Bool {
        isPlaying
    }
}

/// Owner 2026-07-29 second pass: **one subtitle = one screen line.**
///
/// > "자막 프롬프트는 로그처럼 텍스트만 나오게 해줘. 1줄로."
///
/// The morning build let a single subtitle wrap onto three rendered lines and
/// stacked the start / end time tags vertically. The overlay now reads like a
/// log: each visible row owns exactly one subtitle line and its adjacent tag.
nonisolated enum EditModeSubtitleOverlayTextPolicy {
    /// Authored line breaks still exist in the document — they are just not
    /// *rendered* as extra rows any more. They surface as the same visible
    /// marker the subtitle editor already draws (`SubtitleEditorLineWrappingPolicy
    /// .explicitLineBreakMarker`), so a two-line subtitle is still legible as
    /// one, without silently losing information.
    static let preservesAuthoredLineBreaks = true

    /// Owner "1줄로": exactly one rendered line per subtitle. Text beyond the
    /// row width is tail-truncated with `…`.
    static let maximumRenderedLinesPerSubtitle = 1

    /// Owner: the overlay draws no card, border or fill — glyphs only.
    static let rendersBackgroundChrome = false

    /// Owner: the time tag and the text share the row instead of stacking.
    static let timeTagSharesTextLine = true

    /// Normalises CR / CRLF, trims blank edge lines, then folds every remaining
    /// authored break into the visible marker so the subtitle occupies one line.
    static func displayText(for rawText: String) -> String {
        let normalized = rawText
            .replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")
            .replacingOccurrences(of: "\u{2028}", with: "\n")
        var lines = normalized.components(separatedBy: "\n")
        while let last = lines.last, last.trimmingCharacters(in: .whitespaces).isEmpty, lines.count > 1 {
            lines.removeLast()
        }
        while let first = lines.first, first.trimmingCharacters(in: .whitespaces).isEmpty, lines.count > 1 {
            lines.removeFirst()
        }
        return lines.joined(
            separator: " \(SubtitleEditorLineWrappingPolicy.explicitLineBreakMarker) "
        )
    }

    /// Always 1 now. Kept as a function because the overlay's row height derives
    /// from it, and because a regression back to multi-line rendering should
    /// fail a test rather than quietly re-tile the overlay.
    static func renderedLineCount(for rawText: String) -> Int {
        maximumRenderedLinesPerSubtitle
    }
}
