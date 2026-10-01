import CoreGraphics
import Foundation

/// Owner (07-29) — edit-mode subtitle editor presentation, plus the trailing
/// lane contract shared by the shipping SwiftUI row and the retained scrub
/// transcript surface.
///
/// Everything here is pure policy so the two surfaces cannot drift: both read
/// the same ordering and the same visibility rules instead of hard-coding a
/// layout decision inside a view body.
nonisolated enum SubtitleEditorRowTrailingLaneElement: String, Equatable, Sendable, CaseIterable {
    case markerFlag
    case warningIcon
    case sourceLabel
    case deleteControl
}

/// Owner (07-29) resolution of B-3 surface mismatch #9b — "source label
/// anchor: scrub surface trailing / shipping row directly after the text".
/// The trailing anchor wins, and the warning triangle moves to sit directly
/// ahead of that label so both surfaces read as one `[▲][Whisper STT]` group
/// pinned to the row's trailing edge.
///
/// Before this change the shipping row laid the label out immediately after
/// the subtitle text (leading anchor) while the scrub surface drew it in the
/// trailing lane, so lifting a finger off a timeline drag visibly jumped the
/// label from right to left.
nonisolated enum SubtitleEditorRowTrailingLanePolicy {
    /// Leading-to-trailing order of the row's trailing lane. Both surfaces
    /// render exactly this order; a surface that omits an element (no marker,
    /// no warning, no source) simply closes the gap without reordering.
    static let order: [SubtitleEditorRowTrailingLaneElement] = [
        .markerFlag,
        .warningIcon,
        .sourceLabel,
        .deleteControl
    ]

    /// Gap between trailing-lane elements. Owner 2026-07-31 reduced the
    /// marker/warning/delete gaps to half of the previous 16pt spacing so more
    /// subtitle text remains visible.
    static let elementSpacing: CGFloat = 8

    /// Assumption recorded for the owner: a subtitle with no source label
    /// keeps the warning triangle in this same trailing anchor (it simply
    /// becomes the last element before the delete control) rather than moving
    /// it somewhere else. Consistency beats a special case.
    static func elements(
        hasMarker: Bool,
        hasWarning: Bool,
        hasSourceLabel: Bool
    ) -> [SubtitleEditorRowTrailingLaneElement] {
        order.filter { element in
            switch element {
            case .markerFlag:
                return hasMarker
            case .warningIcon:
                return hasWarning
            case .sourceLabel:
                return hasSourceLabel
            case .deleteControl:
                return true
            }
        }
    }
}

/// The marker flag and warning icon occupy a fixed two-slot cluster directly
/// before the delete control.  A lone item always takes the right-most slot;
/// when both exist the marker is leading and the warning remains trailing.
///
/// Shipping SwiftUI rows and the retained scrub transcript both consume this
/// pure policy.  That prevents a drag release from moving a lone icon sideways
/// when one surface hands back to the other.
nonisolated enum SubtitleEditorMarkerWarningTrailingClusterPolicy {
    enum Slot: String, Equatable, Sendable {
        case empty
        case markerFlag
        case warningIcon
    }

    static func slots(hasMarker: Bool, hasWarning: Bool) -> [Slot] {
        switch (hasMarker, hasWarning) {
        case (false, false):
            [.empty, .empty]
        case (true, false):
            [.empty, .markerFlag]
        case (false, true):
            [.empty, .warningIcon]
        case (true, true):
            [.markerFlag, .warningIcon]
        }
    }
}

/// Owner (07-29) 1-A: in edit mode the subtitle row shows the START time only,
/// independent of the interface settings. Normal mode keeps honoring the
/// user's start/end switches exactly as before.
nonisolated enum SubtitleEditorTimeTagVisibilityPolicy {
    nonisolated struct Visibility: Equatable, Sendable {
        var showsStart: Bool
        var showsEnd: Bool
    }

    static func visibility(
        usesEditModeRowPresentation: Bool,
        settingsShowsStart: Bool,
        settingsShowsEnd: Bool
    ) -> Visibility {
        guard usesEditModeRowPresentation else {
            return Visibility(
                showsStart: settingsShowsStart,
                showsEnd: settingsShowsEnd
            )
        }
        return Visibility(showsStart: true, showsEnd: false)
    }
}

/// Owner (07-30, build 668 sweep): edit-mode subtitle editor row emphasis —
/// "편집모드에서 자막에디터 셀렉트 된 자막을 타임태그까지 볼드로. 그리고
/// 비활성화 자막은 회색으로 변경."
///
/// The selected (highlighted) row renders its subtitle text AND its time tags
/// bold; every non-selected row's plain base ink turns the palette's muted
/// gray. NORMAL mode is untouched — the policy answers `.standard` whenever
/// `usesEditModeRowPresentation` is false, so normal-mode rows keep today's
/// weights and inks exactly.
nonisolated enum SubtitleEditorEditModeRowEmphasisPolicy {
    enum RowEmphasis: String, Equatable, Sendable {
        /// Normal mode — weight and ink unchanged.
        case standard
        /// Edit mode, selected row — bold subtitle text and bold time tags.
        case highlighted
        /// Edit mode, non-selected row — muted gray base ink.
        case dimmed
    }

    static func emphasis(
        usesEditModeRowPresentation: Bool,
        selectionChromeRole: SubtitleEditorRowSelectionChromeRole
    ) -> RowEmphasis {
        guard usesEditModeRowPresentation else { return .standard }
        switch selectionChromeRole {
        case .selected, .overlapSelected:
            return .highlighted
        case .none, .overlapDimmed:
            return .dimmed
        }
    }

    /// Whether the row's subtitle text renders bold.
    static func rendersBoldText(_ emphasis: RowEmphasis) -> Bool {
        emphasis == .highlighted
    }

    /// Whether the row's time tags render bold ("타임태그까지 볼드").
    static func rendersBoldTimeTags(_ emphasis: RowEmphasis) -> Bool {
        emphasis == .highlighted
    }

    /// Whether a text role's ink is replaced by the palette's muted gray.
    /// Only the plain `.base` ink dims: overlap red, the unsaved-edit accents,
    /// the recognized-voice accent and the silence time tag keep their
    /// semantic colors (they carry more urgent meaning than de-emphasis), and
    /// gap rows already render `mutedText` in every mode, so the yellow
    /// selected-gap chrome never collides with this rule.
    static func usesMutedInk(
        _ emphasis: RowEmphasis,
        role: SubtitleEditorRowTextRole
    ) -> Bool {
        emphasis == .dimmed && role == .base
    }
}

/// Owner (07-29) 1-B: while editing, the row holding the playhead subtitle
/// paints an in-place overlay that shows its text without the per-line tail
/// truncation the row applies. It is presentation only — no hit testing, no
/// layout change, no effect on the fixed-center focus contract.
nonisolated enum SubtitleEditorHighlightFullTextOverlayPolicy {
    /// Extra horizontal breathing room the overlay reclaims relative to the
    /// row's flexible text lane. The overlay spans the row content width, so
    /// the delete/marker lanes come back to the text.
    static let horizontalInset: CGFloat = 0

    static func showsOverlay(
        usesEditModeRowPresentation: Bool,
        isHighlightedSubtitle: Bool,
        isEditingThisRowText: Bool,
        isGap: Bool,
        hasText: Bool
    ) -> Bool {
        guard usesEditModeRowPresentation else { return false }
        guard isHighlightedSubtitle else { return false }
        // Absolute exception: never cover the row that currently owns the
        // caret. The input field must stay visible and untouched.
        guard !isEditingThisRowText else { return false }
        guard !isGap, hasText else { return false }
        return true
    }
}

/// Owner (07-29) 1-E: in NORMAL mode, a playhead resting inside a subtitle
/// segment that carries markers or warnings shows a preview popup pinned just
/// outside the subtitle editor frame, vertically aligned with the highlighted
/// row.
nonisolated enum SubtitleEditorMarkerPreviewPopupPolicy {
    /// Owner: "1픽셀 마진으로 딱 붙여". The popup's inner edge sits exactly one
    /// point outside the editor panel's outer edge.
    static let outerMargin: CGFloat = 1
    /// The preview hugs its marker/warning text. This is a safety ceiling for
    /// unusually long localized diagnostics, not a forced card width.
    static let maximumPopupWidth: CGFloat = 320
    /// Stable chrome around the measured marker/warning text.  The preview
    /// owns this inset rather than borrowing a row height: diagnostics may wrap
    /// to any number of lines while the panel-relative top anchor stays put.
    static let verticalContentInset: CGFloat = 3
    static let minimumContentViewportHeight: CGFloat = 20
    static let popupCornerRadius: CGFloat = 4
    /// The subtitle row owns one compact preview. Additional markers remain
    /// available from the row flag's editor instead of duplicating cards.
    static let maximumStackedPopupCount = 1

    static func showsPopup(
        usesEditModeRowPresentation: Bool,
        hasHighlightedSubtitle: Bool,
        markerCount: Int,
        warningCount: Int = 0,
        isDismissedByScrub: Bool = false
    ) -> Bool {
        guard !usesEditModeRowPresentation else { return false }
        guard hasHighlightedSubtitle else { return false }
        // Owner (07-29) 1: a drag that scrubbed past the anchored subtitle
        // takes the popup down even though the frozen shipping list still
        // reports that subtitle as highlighted.
        guard !isDismissedByScrub else { return false }
        return markerCount > 0 || warningCount > 0
    }

    /// Owner (07-29) 1: "마커 미리보기 팝업도 드래그시 해당 마커 자막이 지나가면
    /// 없어지게 해줘."
    ///
    /// "Passing" is resolved as THE PLAYHEAD LEAVING THE ANCHORED SUBTITLE,
    /// not as the row scrolling out of the viewport. The popup's entire
    /// identity is the playhead's active subtitle — `showsPopup` requires a
    /// highlighted subtitle and the cards it stacks are exactly the markers
    /// that fall inside that segment (`markerPreviewPopupMarkers`). Viewport
    /// visibility never selects it and never anchors it, so a viewport rule
    /// would be a second, unrelated criterion. The playhead rule is also the
    /// everyday meaning of "지나간다" during a drag.
    ///
    /// Cost: one optional-UUID comparison. Safe to call per input frame.
    static func dismissesDuringScrub(
        anchoredSubtitleID: UUID?,
        scrubActiveSubtitleID: UUID?
    ) -> Bool {
        guard let anchoredSubtitleID else { return false }
        return scrubActiveSubtitleID != anchoredSubtitleID
    }

    /// Re-arms the popup when a drag ends. The anchor only comes back if the
    /// release landed inside the very subtitle the popup was pinned to; a
    /// release anywhere else leaves it dismissed and the parameter refresh
    /// that follows clears the record.
    static func rearmsOnScrubEnd(
        anchoredSubtitleID: UUID?,
        finalScrubSubtitleID: UUID?
    ) -> Bool {
        guard let anchoredSubtitleID else { return false }
        return finalScrubSubtitleID == anchoredSubtitleID
    }

    static func stackedMarkerCount(_ markerCount: Int) -> Int {
        min(max(0, markerCount), maximumStackedPopupCount)
    }

    /// Leading X for the popup in the subtitle panel's coordinate space.
    ///
    /// The card's width is content-driven, so offsetting a trailing-aligned
    /// card by a legacy width lets wider wrapped warnings grow back across the
    /// subtitle row.  Anchor the card's leading edge to the measured panel
    /// trailing edge instead; line-count changes then affect only the card's
    /// size and never its owner-relative placement.
    static func panelTrailingAnchorX(panelWidth: CGFloat) -> CGFloat {
        max(0, panelWidth) + outerMargin
    }

    /// A compact-width editor has no free canvas beside its trailing edge.
    /// Keep the same trailing relationship inside the panel instead of
    /// placing the preview beyond the device viewport.
    static func horizontalContainerWidth(
        panelWidth: CGFloat,
        staysInsidePanel: Bool
    ) -> CGFloat? {
        guard staysInsidePanel else { return nil }
        return max(0, panelWidth - (outerMargin * 2))
    }

    static func horizontalOffset(
        panelWidth: CGFloat,
        staysInsidePanel: Bool
    ) -> CGFloat {
        staysInsidePanel ? outerMargin : panelTrailingAnchorX(panelWidth: panelWidth)
    }

    /// Normal playback renders and centers the active row on the retained
    /// transcript while the shipping SwiftUI list deliberately stays frozen.
    /// Anchor its popup to that same fixed center instead of walking down the
    /// stale list one row at a time as playback crosses boundaries.
    static func topOffset(
        rowMinY: CGFloat,
        rowHeight: CGFloat,
        shippingScrollOffsetY: CGFloat,
        viewportHeight: CGFloat,
        railHeight: CGFloat,
        usesRetainedPlaybackAnchor: Bool
    ) -> CGFloat {
        if usesRetainedPlaybackAnchor {
            return max(0, railHeight)
                + max(0, (max(0, viewportHeight) - max(0, rowHeight)) / 2)
        }
        return max(0, railHeight) + rowMinY - shippingScrollOffsetY
    }

    /// Resolve only a currently visible row anchor. Content coordinates can
    /// exceed the viewport while the shipping list is frozen or mounting;
    /// they must never place a warning card in the timeline or touch widget.
    /// Each projection uses current geometry, never the previous popup offset.
    static func visibleTopOffset(
        projectedTopOffset: CGFloat,
        rowHeight: CGFloat,
        viewportHeight: CGFloat,
        railHeight: CGFloat
    ) -> CGFloat? {
        guard projectedTopOffset.isFinite, rowHeight.isFinite,
              viewportHeight.isFinite, railHeight.isFinite,
              rowHeight > 0 else { return nil }
        let minimumCardHeight = minimumContentViewportHeight
            + verticalContentInset * 2 + outerMargin
        guard viewportHeight >= minimumCardHeight else { return nil }
        let viewportTop = max(0, railHeight)
        let viewportBottom = viewportTop + viewportHeight
        guard projectedTopOffset < viewportBottom,
              projectedTopOffset + rowHeight > viewportTop else { return nil }
        return min(max(viewportTop, projectedTopOffset), viewportBottom - minimumCardHeight)
    }

    /// Height available to the preview's scrolling content after its stable
    /// Canvas chrome has been accounted for.  The first layout measures the
    /// wrapped text; later layouts use that exact height until the marker or
    /// warning changes.  Only text that exceeds the safe viewport scrolls.
    static func resolvedContentViewportHeight(
        measuredContentHeight: CGFloat,
        maximumCardHeight: CGFloat
    ) -> CGFloat {
        let desired = max(minimumContentViewportHeight, ceil(measuredContentHeight))
        guard maximumCardHeight.isFinite,
              maximumCardHeight < CGFloat.greatestFiniteMagnitude / 2 else {
            return desired
        }
        let available = max(
            minimumContentViewportHeight,
            floor(maximumCardHeight - (verticalContentInset * 2))
        )
        return min(desired, available)
    }

    static func requiresInternalScroll(
        measuredContentHeight: CGFloat,
        maximumCardHeight: CGFloat
    ) -> Bool {
        let desired = max(minimumContentViewportHeight, ceil(measuredContentHeight))
        return desired > resolvedContentViewportHeight(
            measuredContentHeight: measuredContentHeight,
            maximumCardHeight: maximumCardHeight
        )
    }

}

/// The speaker-assignment badge is metadata editing, not timeline retiming.
/// Keep its availability separate from the triangle-zoom gate so users can
/// classify a speaker from the subtitle list without enabling text, timing,
/// marker, or delete controls at overview zoom.
nonisolated enum SubtitleEditorSpeakerBadgeInteractionPolicy {
    static func isAvailable(
        showsSpeakerIcon: Bool,
        isGap: Bool
    ) -> Bool {
        showsSpeakerIcon && !isGap
    }
}

/// The row time tag opens the numeric start/end adjust popup: the TYPED form of
/// the retiming a timeline boundary drag performs, not a timeline gesture. Its
/// commit (`ContentViewModel.updateSubtitleTiming`) is a document edit that
/// never consults zoom.
///
/// Owner (build 38, device) — "태그 눌러서 시간 조정하는 메뉴 사라짐". Measured in
/// the owner's own session (`TaptionLogs-20260805-185038`, project 1692.583 s /
/// 101555 frames, 8 s zoom window, so the triangle threshold is 211.573): two
/// subtitle boundary drags COMMITTED at zoom scale 175.568, and nine time-tag
/// taps at that same scale produced nothing but `subtitle_select_from_editor`.
/// The tag was riding the triangle-zoom gate together with text editing, Del
/// and reorder, so one zoom-out step silently removed a control that stayed
/// fully drawn — while the drag it substitutes for kept working.
///
/// So the tag joins the speaker badge on the metadata side of that gate.
/// Everything else the gate protects (text editing, Del, reorder, every
/// timeline gesture) is unchanged.
nonisolated enum SubtitleEditorTimeTagInteractionPolicy {
    static func isAvailable(
        showsTimeTags: Bool,
        isGap: Bool
    ) -> Bool {
        showsTimeTags && !isGap
    }
}

/// Owner (07-29) 1-F(2): the subtitle-count readout beside the search glass
/// grows by two points.
///
/// 1-F(1): the subtitle editor's filename label reuses the exact typography of
/// the video player's `label.video.filename` instead of re-declaring the
/// numbers. The video-side view lives in a file owned by another track this
/// session, so the token records the shared values here and a focused test
/// pins the video overlay to the same numbers.
nonisolated enum EditorSourceTitleTypography {
    /// `label.video.filename` and `label.subtitle_editor.filename`.
    static let filenameFontSize: CGFloat = 10
    static let filenameMinimumScaleFactor: CGFloat = 0.68
    static let filenamePrimaryTextOpacity: CGFloat = 0.94
    /// Rendered line box of the filename label, used to bottom-attach it to
    /// the subtitle editor's top rail so it sits directly above row one.
    static let filenameLineHeight: CGFloat = 13
    /// `label.subtitle_editor.count` — owner 1-F(2): base 9 + 2.
    static let subtitleCountFontSize: CGFloat = 11

    // MARK: - Owner (07-29, build 667): normal-mode subtitle filename label

    /// "포인트 2포인트 키워줘" — derived from the shared source-title size rather
    /// than a second literal, so the video-side label and this one can only ever
    /// differ by this stated amount.
    static let subtitleEditorFilenameFontSizeIncrease: CGFloat = 2

    static var subtitleEditorFilenameFontSize: CGFloat {
        filenameFontSize + subtitleEditorFilenameFontSizeIncrease
    }

    static var subtitleEditorFilenameLineHeight: CGFloat {
        filenameLineHeight + subtitleEditorFilenameFontSizeIncrease
    }

    /// "잘리지 않고 전체가 나오게" — the label keeps ONE line inside the fixed
    /// 32pt rail band (growing the band would move the editor viewport and its
    /// fixed-center clamp), so a long project name is fitted by shrinking rather
    /// than by an ellipsis. The owner's longest known name,
    /// `How-to-Filter-Your-Ideal-Type-A-Married-Person-s-Guide-mp4.srt` (62
    /// characters), still renders whole inside the free rail width at this
    /// floor — see `subtitleEditorFilenameFitsWholeName(...)`.
    static let subtitleEditorFilenameMinimumScaleFactor: CGFloat = 0.35

    /// Conservative bold-glyph advance as a fraction of the point size. Used
    /// only to prove the no-truncation claim above in a unit test; the rendered
    /// label is laid out by SwiftUI, not by this number.
    static let subtitleEditorFilenameAverageGlyphWidthRatio: CGFloat = 0.58

    /// Whether `characterCount` characters still fit whole on one line in
    /// `availableWidth`, once the minimum scale factor has been applied.
    static func subtitleEditorFilenameFitsWholeName(
        characterCount: Int,
        availableWidth: CGFloat
    ) -> Bool {
        guard characterCount > 0 else { return true }
        let smallestFontSize = subtitleEditorFilenameFontSize
            * subtitleEditorFilenameMinimumScaleFactor
        let requiredWidth = CGFloat(characterCount)
            * smallestFontSize
            * subtitleEditorFilenameAverageGlyphWidthRatio
        return requiredWidth <= availableWidth
    }
}
