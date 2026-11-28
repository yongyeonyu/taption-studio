import Foundation
import CoreGraphics

nonisolated enum SubtitleEditorSelectionFollowBehavior: Equatable, Sendable {
    case center
    case top(padding: CGFloat)
    case keepVisible(padding: CGFloat)
}

nonisolated enum SubtitleEditorScrollFollowSource: Equatable, Sendable {
    case none
    case globalCanvas
    case timelineTrackpad
    case playback
    case historyEdit
    case editorSelection
    case editingEntry
    case keyboardNavigation
    case boundaryJump
}

nonisolated struct SubtitleEditorVisibleTargetRequest: Equatable, Sendable {
    nonisolated enum Reason: Equatable, Sendable {
        case editingTimeline
        case editingSubtitleEditor
        case playback
        case selected
    }

    let id: UUID
    let reason: Reason
}

/// Resolves editor-panel selection/scroll ownership after playback-boundary
/// updates move to the leaf visual bus. The root parameters intentionally stay
/// frozen between boundaries, so once a bus override exists they must not keep
/// an older row selected or win visible-target precedence.
nonisolated enum SubtitleEditorPlaybackBusFollowPolicy {
    /// A root render can publish the same boundary ID after the leaf playback
    /// bus has already centred it. Clearing the override for that no-op swap
    /// briefly exposes the older list position and makes the editor shake.
    static func shouldClearOverrideForRootChange(
        isPlaying: Bool,
        rootActiveSubtitleID: UUID?,
        busActiveSubtitleID: UUID?
    ) -> Bool {
        !isPlaying || rootActiveSubtitleID != busActiveSubtitleID
    }

    static func renderedSelectedSubtitleID(
        parameterSelectedSubtitleID: UUID?,
        effectiveActiveSubtitleID: UUID?,
        hasBusOverride: Bool
    ) -> UUID? {
        hasBusOverride ? effectiveActiveSubtitleID : parameterSelectedSubtitleID
    }

    static func blocksActiveAutoScroll(
        parameterSelectedSubtitleID: UUID?,
        hasBusOverride: Bool
    ) -> Bool {
        !hasBusOverride && parameterSelectedSubtitleID != nil
    }

    static func visibleTargetID(
        requestedVisibleTargetID: UUID?,
        parameterSelectedSubtitleID: UUID?,
        effectiveActiveSubtitleID: UUID?,
        hasBusOverride: Bool
    ) -> UUID? {
        if hasBusOverride {
            return effectiveActiveSubtitleID
        }
        return requestedVisibleTargetID
            ?? parameterSelectedSubtitleID
            ?? effectiveActiveSubtitleID
    }
}

/// Selection-paint ownership for the subtitle editor during playback.
///
/// Ordinary playback keeps the editor free of selection chrome. A live
/// editing session is different: playback temporarily hides only the caret,
/// while the subtitle under the playhead remains the active editing context.
/// This applies equally to software-keyboard and hardware-keyboard (F2)
/// sessions, so the panel paints the playback row and the user can see which
/// subtitle will reacquire the caret on pause.
nonisolated enum SubtitleEditorPlaybackHighlightPolicy {
    static func showsSelectionChrome(
        isPlaying: Bool,
        hasActiveEditingSession: Bool
    ) -> Bool {
        true
    }
}

nonisolated enum SubtitleEditorScrollFollowPolicy {
    nonisolated static let trackpadKeepVisiblePadding: CGFloat = 18
    nonisolated static func visibleTarget(
        editingTimelineSubtitleID: UUID?,
        editingSubtitleEditorID: UUID?,
        selectedSubtitleID: UUID?,
        playbackSubtitleID: UUID? = nil
    ) -> SubtitleEditorVisibleTargetRequest? {
        // Playback owns the editor viewport even while a text surface remains
        // active. This keeps the currently spoken row pinned at center instead
        // of letting stale edit selection pull the list away from the playhead.
        if let playbackSubtitleID {
            return SubtitleEditorVisibleTargetRequest(
                id: playbackSubtitleID,
                reason: .playback
            )
        }

        if let editingTimelineSubtitleID {
            return SubtitleEditorVisibleTargetRequest(
                id: editingTimelineSubtitleID,
                reason: .editingTimeline
            )
        }

        if let editingSubtitleEditorID {
            return SubtitleEditorVisibleTargetRequest(
                id: editingSubtitleEditorID,
                reason: .editingSubtitleEditor
            )
        }

        if let selectedSubtitleID {
            return SubtitleEditorVisibleTargetRequest(
                id: selectedSubtitleID,
                reason: .selected
            )
        }

        return nil
    }

    nonisolated static func shouldFollowNavigationFrame(
        selectedSubtitleID: UUID?,
        activeSubtitleID: UUID?,
        isManualScrollActive: Bool,
        source: SubtitleEditorScrollFollowSource,
        usesRetainedScrubTranscript: Bool = false
    ) -> Bool {
        guard selectedSubtitleID != nil || activeSubtitleID != nil else {
            return false
        }
        if usesRetainedScrubTranscript,
           source == .globalCanvas || source == .timelineTrackpad
               || source == .playback {
            // The normal-mode navigation surface is a retained transcript.
            // Moving the virtualized UIScrollView on every scrub frame or
            // playback boundary would both let the highlight escape the
            // viewport and reintroduce the measured subtitle-editor hitch.
            return false
        }
        if source == .globalCanvas {
            return true
        }
        return !isManualScrollActive
    }

    nonisolated static func selectionFollowBehavior(
        source: SubtitleEditorScrollFollowSource,
        targetReason: SubtitleEditorVisibleTargetRequest.Reason? = nil
    ) -> SubtitleEditorSelectionFollowBehavior {
        // IMPORTANT!! Edit mode owns the same fixed editor-frame center as
        // normal navigation. Entry, direct selection, keyboard navigation,
        // playback and drag must never hand the active row to another Y anchor.
        if targetReason == .editingTimeline
            || targetReason == .editingSubtitleEditor {
            return .center
        }
        if source == .timelineTrackpad {
            return .center
        }
        return switch source {
        case .keyboardNavigation:
            .keepVisible(padding: trackpadKeepVisiblePadding)
        case .none, .globalCanvas, .timelineTrackpad, .playback,
                .historyEdit, .editorSelection,
                .editingEntry, .boundaryJump:
            .center
        }
    }

    nonisolated static func shouldAnimateSelectionFollow(
        source: SubtitleEditorScrollFollowSource
    ) -> Bool {
        switch source {
        case .globalCanvas, .timelineTrackpad, .playback, .editingEntry,
                .keyboardNavigation, .boundaryJump:
            false
        case .none, .historyEdit, .editorSelection:
            true
        }
    }

    nonisolated static func shouldSuppressTextTransferForTimelineSelection(
        source: SubtitleEditorScrollFollowSource,
        hasNavigationFocusFrame: Bool,
        isInlineFocusSuppressedDuringNavigation: Bool,
        isWithinNavigationSuppressionWindow: Bool
    ) -> Bool {
        guard isWithinNavigationSuppressionWindow else {
            return false
        }
        if hasNavigationFocusFrame && !isInlineFocusSuppressedDuringNavigation {
            return false
        }
        switch source {
        case .globalCanvas, .timelineTrackpad:
            return true
        case .none, .playback, .historyEdit, .editorSelection, .editingEntry,
                .keyboardNavigation, .boundaryJump:
            return false
        }
    }

    nonisolated static func topTargetOffset(
        rowMinY: CGFloat,
        padding: CGFloat
    ) -> CGFloat {
        max(0, rowMinY - max(0, padding))
    }

    nonisolated static func keepVisibleTargetOffset(
        rowMinY: CGFloat,
        rowMaxY: CGFloat,
        currentOffsetY: CGFloat,
        viewportHeight: CGFloat,
        padding: CGFloat
    ) -> CGFloat? {
        guard viewportHeight > 0 else {
            return nil
        }

        let currentTop = max(0, currentOffsetY)
        let currentBottom = currentTop + viewportHeight
        let minVisibleY = currentTop + max(0, padding)
        let maxVisibleY = currentBottom - max(0, padding)

        if rowMinY < minVisibleY {
            return max(0, rowMinY - padding)
        }

        if rowMaxY > maxVisibleY {
            return max(0, rowMaxY + padding - viewportHeight)
        }

        return nil
    }
}

/// Every visual input consumed by the retained normal-mode scrub transcript.
///
/// IMPORTANT!! The retained UIKit transcript temporarily covers the shipping
/// SwiftUI rows during timeline drag. Its cached row presentations must be
/// rebuilt whenever warning, dirty-state, marker, speaker or palette truth
/// changes; otherwise drag can reveal an older UI that disappears on release.
struct SubtitleEditorScrubTranscriptVisualStateKey:
    Equatable,
    Sendable {
    let overlappingSubtitleIDs: Set<UUID>
    let subtitleLintFindings: [UUID: [SubtitleLintFinding]]
    let lowConfidenceSubtitleIDs: Set<UUID>
    let unsavedSubtitleChanges: SubtitleUnsavedChangeSet
    let timelineMarkerFrames: [Int]
    let timelineMarkersFPS: Double
    let interfaceSettings: EditorInterfaceSettings
    let showsSpeakerIcon: Bool
    let subtitleStyleSettings: SubtitleStyleSettings
    let isPremiumActive: Bool
    /// Zoom editing gate; the row delete control is disabled while false.
    let allowsContentEditing: Bool
    /// TYPEFX1128: lines with the typing effect draw green text. A per-ID set
    /// like the warning sets: it moves the key so the surface re-installs,
    /// and the per-row reuse token decides which rows rebuild.
    let typingEffectLineIDs: [UUID]
    /// REVIEW1128 #15: the row flag colour follows the marker's content
    /// kind (memo, chapter title), which can change while its frame stays.
    /// Same order as `timelineMarkerFrames`; part of the row reuse scope,
    /// because the per-row token carries no marker member.
    let timelineMarkerContentKinds: [TimelineMarkerContentKind]

    init(
        overlappingSubtitleIDs: Set<UUID>,
        subtitleLintFindings: [UUID: [SubtitleLintFinding]],
        lowConfidenceSubtitleIDs: Set<UUID>,
        unsavedSubtitleChanges: SubtitleUnsavedChangeSet,
        timelineMarkerFrames: [Int],
        timelineMarkersFPS: Double,
        interfaceSettings: EditorInterfaceSettings,
        showsSpeakerIcon: Bool,
        subtitleStyleSettings: SubtitleStyleSettings = SubtitleStyleSettings(),
        isPremiumActive: Bool = false,
        allowsContentEditing: Bool = true,
        typingEffectLineIDs: [UUID] = [],
        timelineMarkerContentKinds: [TimelineMarkerContentKind] = []
    ) {
        self.overlappingSubtitleIDs = overlappingSubtitleIDs
        self.subtitleLintFindings = subtitleLintFindings
        self.lowConfidenceSubtitleIDs = lowConfidenceSubtitleIDs
        self.unsavedSubtitleChanges = unsavedSubtitleChanges
        self.timelineMarkerFrames = timelineMarkerFrames
        self.timelineMarkersFPS = timelineMarkersFPS
        self.interfaceSettings = interfaceSettings
        self.showsSpeakerIcon = showsSpeakerIcon
        self.subtitleStyleSettings = subtitleStyleSettings
        self.isPremiumActive = isPremiumActive
        self.allowsContentEditing = allowsContentEditing
        self.typingEffectLineIDs = typingEffectLineIDs
        self.timelineMarkerContentKinds = timelineMarkerContentKinds
    }
}

/// Contract 16 — the subtitle editor is centre-locked with different behaviour
/// at the two document boundaries.
///
/// | 구간 | 포커싱 |
/// |---|---|
/// | 자막 시작 | 맨 위 |
/// | 진행 | 아래로 내려와 중앙 고정 |
/// | 중간 전 구간 | 중앙 고정 (행이 아니라 목록이 움직인다) |
/// | 자막 끝 | 맨 하단 |
///
/// `SubtitleEditorScrubTranscriptFollowPolicy.centeredContentOffset` already
/// produces exactly this: `max(0, …)` holds the head zone at the very top until
/// the focused row has travelled half a viewport, and `min(…, contentHeight −
/// viewportHeight)` holds the tail zone at the very bottom.
///
/// IMPORTANT!! That is only true when the scrollable content has **no head or
/// tail padding**. A half-viewport section inset (`(viewportHeight −
/// rowHeight) / 2` at top and bottom) is the standard trick for centring the
/// first and last rows, and it inverts this contract: with it, row 0 renders at
/// the viewport centre above empty space instead of at the very top, and the
/// last row renders at the centre above empty space instead of at the bottom.
/// Any surface that adopts this policy must publish
/// `headContentInset`/`tailContentInset` as its own insets.
nonisolated enum SubtitleEditorBoundaryFocusPolicy {
    /// Owner contract 16: the first subtitle starts at the very top, so there is
    /// no head padding to push it down to the centre.
    nonisolated static let headContentInset: CGFloat = 0
    /// Owner contract 16: the last subtitle lands at the very bottom, so there
    /// is no tail padding to hold it at the centre.
    nonisolated static let tailContentInset: CGFloat = 0
    /// A focused row is considered centre-locked while its presented centre is
    /// within half a row of the viewport centre.
    nonisolated static let centerToleranceRatio: Double = 0.02

    nonisolated enum AnchorZone: String, Equatable, Sendable {
        /// Document head: centring would need a negative offset, so the list
        /// stays pinned at 0 and the focused row rides down from the top.
        case head
        /// Centre-locked: the row is fixed at the viewport centre and the list
        /// translates underneath it.
        case centerLocked = "center_locked"
        /// Document tail: centring would need an offset past the end, so the
        /// list stays pinned at its maximum and the row rides down to the
        /// bottom.
        case tail
    }

    /// Resolved scroll offset. Delegates to the single existing implementation
    /// so the retained transcript and the shipping list cannot diverge.
    nonisolated static func contentOffset(
        rowCenterY: CGFloat,
        contentHeight: CGFloat,
        viewportHeight: CGFloat,
        displayScale: CGFloat = 1
    ) -> CGFloat {
        SubtitleEditorScrubTranscriptFollowPolicy.centeredContentOffset(
            rowCenterY: rowCenterY,
            contentHeight: contentHeight,
            viewportHeight: viewportHeight,
            displayScale: displayScale
        )
    }

    nonisolated static func anchorZone(
        rowCenterY: CGFloat,
        contentHeight: CGFloat,
        viewportHeight: CGFloat
    ) -> AnchorZone {
        let resolvedViewportHeight = max(0, viewportHeight)
        let maximumOffset = max(0, contentHeight - resolvedViewportHeight)
        let unclamped = rowCenterY - resolvedViewportHeight / 2
        if unclamped <= 0 {
            return .head
        }
        if unclamped >= maximumOffset {
            return .tail
        }
        return .centerLocked
    }

    /// 0 = viewport top, 0.5 = centre, 1 = viewport bottom.
    nonisolated static func focusYRatio(
        rowCenterY: CGFloat,
        contentOffsetY: CGFloat,
        viewportHeight: CGFloat
    ) -> Double {
        let resolvedViewportHeight = max(0, viewportHeight)
        guard resolvedViewportHeight > 0 else { return 0 }
        let presentedCenterY = rowCenterY - contentOffsetY
        return min(1, max(0, Double(presentedCenterY / resolvedViewportHeight)))
    }

    /// `editor_center_violation` — the focused row left the centre while the
    /// document was long enough to hold it there. Target 0.
    nonisolated static func isCenterViolation(
        zone: AnchorZone,
        focusYRatio: Double,
        tolerance: Double = centerToleranceRatio
    ) -> Bool {
        guard zone == .centerLocked else { return false }
        return abs(focusYRatio - 0.5) > max(0, tolerance)
    }
}

/// Sampling gate for the contract-16 diagnostic. The editor resolves its
/// viewport window on every scroll and playback tick, so only violations are
/// reported promptly; the healthy path is rate limited instead of logging per
/// frame.
nonisolated enum SubtitleEditorFocusAnchorDiagnosticPolicy {
    static let healthySampleInterval: TimeInterval = 1.0
    static let violationSampleInterval: TimeInterval = 0.25

    static func shouldLog(
        isViolation: Bool,
        now: TimeInterval,
        lastLoggedAt: TimeInterval?
    ) -> Bool {
        guard let lastLoggedAt else { return true }
        let interval = isViolation
            ? violationSampleInterval
            : healthySampleInterval
        return now - lastLoggedAt >= interval
    }
}

/// Center-follow geometry for the retained normal-mode scrub transcript.
/// The collection owns every surrounding row, so changing the active subtitle
/// translates one continuous transcript instead of replacing a synthetic
/// center row. Head/tail behaviour is owned by
/// `SubtitleEditorBoundaryFocusPolicy` (contract 16): the clamps below give the
/// first row the top of the viewport and the last row the bottom, provided the
/// hosting surface adds no head/tail content inset.
nonisolated enum SubtitleEditorScrubTranscriptFollowPolicy {
    /// Allows the root SwiftUI list one update turn to install its final
    /// centered offset before the retained scrub transcript stands down.
    static let finalHandoffDelay: TimeInterval = 0.05

    /// Contract 16 in one expression: `max(0, …)` is the head clamp (the first
    /// rows stay at the very top and travel down to the centre) and
    /// `min(…, contentHeight − viewportHeight)` is the tail clamp (the last rows
    /// travel from the centre down to the very bottom). Between them the row is
    /// centre-locked and the list translates underneath it.
    static func centeredContentOffset(
        rowCenterY: CGFloat,
        contentHeight: CGFloat,
        viewportHeight: CGFloat,
        displayScale: CGFloat = 1
    ) -> CGFloat {
        let resolvedViewportHeight = max(0, viewportHeight)
        let maximumOffset = max(0, contentHeight - resolvedViewportHeight)
        let clampedOffset = min(
            max(0, rowCenterY - resolvedViewportHeight / 2),
            maximumOffset
        )
        let resolvedScale = max(1, displayScale.isFinite ? displayScale : 1)
        let pixelAlignedOffset = (clampedOffset * resolvedScale).rounded() / resolvedScale
        return min(max(0, pixelAlignedOffset), maximumOffset)
    }

    /// The final project frame can remain inside the already-selected subtitle,
    /// so selection identity alone cannot trigger the shipping list's
    /// `onChange` follow path. Return an explicit final center target in both
    /// normal and edit mode; normal mode hands off from the retained transcript,
    /// while edit mode settles its live list through the same center anchor.
    static func finalShippingListHandoffTargetID(
        isTimelineScrub: Bool,
        isFinal: Bool,
        activeSubtitleID: UUID?,
        activeSubtitleSegmentID: UUID?
    ) -> UUID? {
        guard isTimelineScrub,
              isFinal else {
            return nil
        }
        return activeSubtitleID ?? activeSubtitleSegmentID
    }

    /// Owner (2026-07-29): "무음세그먼트도 편집/일반 모드에서 자막에디터 하이라이트
    /// 되게 해줘".
    ///
    /// IMPORTANT!! The retained transcript is the ALWAYS-ON editor surface in
    /// both normal and edit mode (`SubtitleEditorScrubSurfacePromotionPolicy`),
    /// so this gate was the one thing suppressing the silence highlight
    /// everywhere. The gap appearance itself already exists and is distinct
    /// from a caption's: silence paints `selectedGapFill`/`selectedGapStroke`
    /// (the same yellow the timeline strip gives an active silence block) while
    /// a caption paints `rowSelectionFill`/`accentPrimary`. Enabling the chrome
    /// also lifts the row's gap actions (분할 / 추가 / Del) out of their dimmed
    /// state, matching the shipping SwiftUI silence row, which keys the very
    /// same controls off `selectionChromeRole == .selected`.
    ///
    /// Highlight only — the gap row's TAP behaviour is unchanged
    /// (`SubtitleEditorTapGesturePolicy` still resolves `.select` and never
    /// begins text editing on a gap).
    static func drawsSelectionChrome(isGap: Bool) -> Bool {
        _ = isGap
        return true
    }

    @MainActor
    static func selectionChromeFrame(in rowBounds: CGRect) -> CGRect {
        let leftInset =
            SubtitleEditorPanelLayoutMetrics.selectionSafeHorizontalInset
        let rightInset =
            SubtitleEditorPanelLayoutMetrics.selectionSafeHorizontalInset
            + SubtitleEditorPanelLayoutMetrics.rowContentTrailingPadding
        let verticalInset =
            SubtitleEditorPanelLayoutMetrics.selectionSafeVerticalInset
        return CGRect(
            x: rowBounds.minX + leftInset,
            y: rowBounds.minY + verticalInset,
            width: max(0, rowBounds.width - leftInset - rightInset),
            height: max(0, rowBounds.height - verticalInset * 2)
        )
    }

}
