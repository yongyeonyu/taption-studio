import Foundation

/// Owner 2026-07-29 edit-mode redesign, spec 1-3: in edit mode the left subtitle
/// editor panel is gone. A **view-only** three-line overlay rides on top of the
/// touch widget instead, showing `previous / current / next`.
///
/// This policy owns the *selection* half of that contract so the window can be
/// proven without a live SwiftUI pass:
///
/// - The window is always exactly three slots. Document boundaries do **not**
///   slide the window — a missing neighbour renders as an empty reserved slot so
///   the current line keeps the same vertical position at the first and last
///   subtitle as it does in the middle of the document. (Owner picked
///   "앞 1 · 현재 · 뒤 1"; a sliding window would move the current line off
///   center at the edges.)
/// - Gap/silence rows participate exactly like normal rows: the owner asked for
///   "일반 모드에서 보이는 항목 전부", and normal mode lists gap rows.
nonisolated enum EditModeSubtitleOverlayWindowPolicy {
    enum Slot: String, Equatable, Sendable {
        case previous
        case current
        case next

        /// Stable accessibility suffix. XCUI pins
        /// `overlay.edit_mode.subtitle_row.<suffix>`.
        var accessibilitySuffix: String { rawValue }
    }

    struct Entry: Equatable, Sendable {
        let slot: Slot
        /// `nil` at a document boundary — the slot is still reserved.
        let segmentIndex: Int?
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
            Entry(slot: .previous, segmentIndex: nil),
            Entry(slot: .current, segmentIndex: nil),
            Entry(slot: .next, segmentIndex: nil)
        ])
    }

    /// Number of rows the overlay renders. Fixed by the owner spec.
    static let lineCount = 3

    /// Resolves which subtitle the overlay treats as "current".
    ///
    /// Editing target wins over selection, selection wins over the playhead's
    /// active subtitle. This mirrors the order every other edit-mode surface
    /// already uses (`editingTimelineSubtitleID ?? selectedSubtitleID ??
    /// activeSubtitleID`), so the overlay can never disagree with the caret.
    static func currentSegmentID(
        editingSubtitleID: UUID?,
        selectedSubtitleID: UUID?,
        activeSubtitleID: UUID?
    ) -> UUID? {
        editingSubtitleID ?? selectedSubtitleID ?? activeSubtitleID
    }

    /// Builds the three-slot window around `currentSegmentID`.
    ///
    /// `subtitleIDs` must be the rendered row order (the same array the timeline
    /// subtitle track draws), so the overlay's neighbours are the visual
    /// neighbours and not a re-sorted view.
    static func window(
        subtitleIDs: [UUID],
        currentSegmentID: UUID?
    ) -> Window {
        guard let currentSegmentID,
              let currentIndex = subtitleIDs.firstIndex(of: currentSegmentID) else {
            return .empty
        }
        let previousIndex = currentIndex > 0 ? currentIndex - 1 : nil
        let nextIndex = currentIndex + 1 < subtitleIDs.count ? currentIndex + 1 : nil
        return Window(entries: [
            Entry(slot: .previous, segmentIndex: previousIndex),
            Entry(slot: .current, segmentIndex: currentIndex),
            Entry(slot: .next, segmentIndex: nextIndex)
        ])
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

    /// Which surface materializes the one and only
    /// `SubtitleMultilineTextInputView` for the segment being edited.
    ///
    /// In landscape edit mode that is the overlay, not the timeline block —
    /// `KeyboardNavigationOverlayPolicy.shouldRenderTimelineTextInput` documents
    /// why a second suppressed text view is not merely redundant but actively
    /// steals the software keyboard. Deriving it from the already-plumbed
    /// `editorUIMode` keeps the two surfaces provably exclusive without adding
    /// another field to `TimelinePresentationContext`.
    static func hostsSubtitleTextEditor(editorUIMode: EditorUIMode?) -> Bool {
        editorUIMode == .landscapeEditing
    }

    /// Spec 2: the delete "X" that normal-mode rows carry is dropped, because
    /// the overlay is view-only.
    static let showsDeleteControl = false
}

/// Owner 2026-07-29 spec 4: "자막 세그먼트에 편집 커서 등장".
///
/// Before this change only the literal source `"keyboard_f2"` opened the caret
/// inside the timeline subtitle segment; the transport pencil opened it in the
/// left subtitle editor panel instead. That panel no longer exists in landscape
/// edit mode, so every entry point there has to land on the timeline segment.
nonisolated enum EditModeTextEditingSurfaceRoutePolicy {
    static let keyboardF2Source = "keyboard_f2"
    /// Emitted only by `landscapeEditingMainPlaybackFrameView`, i.e. the
    /// landscape edit surface whose subtitle editor panel was removed.
    static let landscapeEditingPencilSource = "landscape_transport_pencil"

    static func routesToTimelineSegment(source: String) -> Bool {
        source == keyboardF2Source || source == landscapeEditingPencilSource
    }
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

    /// While a text-edit session owns a segment, playback must not drag the
    /// overlay off that segment — the caret and the emphasised line have to stay
    /// on the same row.
    static func acceptsPlaybackDrivenSegment(editingSubtitleID: UUID?) -> Bool {
        editingSubtitleID == nil
    }
}

/// Owner 2026-07-29 second pass: **one subtitle = one screen line.**
///
/// > "자막 프롬프트는 로그처럼 텍스트만 나오게 해줘. 1줄로."
///
/// The morning build let a single subtitle wrap onto three rendered lines and
/// stacked the start / end time tags vertically, so one subtitle could eat two
/// or more rows of a three-row overlay. The overlay now reads like a log: three
/// rows, three subtitles, each on exactly one line with its time tag beside it.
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
