import Foundation

/// Who paints the subtitle lane's base artwork (block fills and static text).
///
/// ## The ownership failures this prevents
///
/// Two surfaces can draw subtitle blocks:
///
/// 1. the SwiftUI subtitle page (`SubtitleFrameTrackView`), whose static fill
///    and text layers are the fallback when the vector scene is disabled, and
/// 2. the retained vector scene (`TimelineSegmentSurfaceHostUIView`), which is
///    the shipping base owner at rest, during playback/drag and during pinch.
///
/// Build 664 proved that merely enabling a vector scene is not enough: if that
/// scene presents only during pinch while the SwiftUI base stands down, the lane
/// is blank outside pinch. The opposite overlap paints doubled arrows and a
/// translated ghost copy.
///
/// Build 673 physical evidence exposed the remaining text-owner swap. The
/// pinch-time `CATextLayer` glyphs are crisp, while the settled
/// c116 -> c119 -> Canvas bitmap chain stays visibly blurred after a fresh
/// render-quality rebuild and with `drawingGroup` disabled.
///
/// ## The contract
///
/// - When the retained vector scene is enabled, it owns base fills, text,
///   current-frame highlight and every boundary-arrow pixel at all times. The
///   SwiftUI page keeps transparent arrow hit targets plus selection and
///   editing chrome above it.
/// - When the vector scene is disabled by its A/B flag, the SwiftUI page builds
///   the complete fallback base so the lane cannot go blank.
/// - The pinch coordinator hides the complete SwiftUI page only during the
///   pinch/commit handoff. Persistent vector base ownership does not hide the
///   interactive page at rest.
///
/// Therefore exactly one surface owns base pixels at every moment: never two
/// and never zero.
nonisolated enum SubtitleLaneBasePresentationOwner: String, Equatable, Sendable, CaseIterable {
    case swiftUIPage = "swiftui_page"
    case retainedVectorScene = "retained_vector_scene"
}

nonisolated enum SubtitleLaneBasePresentationOwnerPolicy {
    /// Whether the retained vector scene presents subtitle nodes right now.
    ///
    /// A mounted scene is the persistent base owner. The page's fallback base
    /// is mutually exclusive, so presenting outside pinch cannot double it.
    static func vectorScenePresents(
        vectorSceneEnabled: Bool = true,
        isPinchActive: Bool,
        isCommitMaterializationPending: Bool
    ) -> Bool {
        _ = isPinchActive
        _ = isCommitMaterializationPending
        return vectorSceneEnabled
    }

    /// Whether the complete interactive SwiftUI page is hidden for the
    /// pinch-time vector replacement.
    ///
    /// Outside pinch the transparent interaction/selection/editing overlays
    /// remain mounted above the persistent vector base.
    static func swiftUIPageIsHiddenForVectorScene(
        vectorSceneEnabled: Bool = true,
        isPinchActive: Bool,
        isCommitMaterializationPending: Bool
    ) -> Bool {
        vectorSceneEnabled
            && (isPinchActive || isCommitMaterializationPending)
    }

    /// The SwiftUI base is a fail-closed fallback for the vector A/B-off lane.
    static func swiftUIPageBuildsBaseArtwork(
        vectorSceneEnabled: Bool
    ) -> Bool {
        !vectorSceneEnabled
    }

    /// Whether the SwiftUI page draws a segment's plain body outline.
    ///
    /// The retained vector node already strokes its own body outline with the
    /// same selected/inactive colour and 2/1 pt width, and drops that stroke
    /// synchronously (`hidesCanonicalBodyOutline`) inside the input callback
    /// that publishes a whole-move replacement. The SwiftUI page's copy of the
    /// same outline is a duplicate that can only follow a live move on a later
    /// body evaluation.
    ///
    /// Builds 27, 28 and 29 proved that evaluation never arrives: 30
    /// `subtitle_whole_move_packet_fanout` records with 0
    /// `subtitle_whole_move_swiftui_suppression_reconciled` records, so the
    /// page kept a stale blue selection box at the source frame range for the
    /// whole drag. The same duplicate on a silence row also retained its blue
    /// highlight colour during playhead scrubbing after the retained node had
    /// already returned to the thin idle outline. Under vector ownership the
    /// page therefore keeps only the state outlines the vector node never
    /// draws — overlap, boundary-drag adjustment and merge preview.
    ///
    /// `isEditingSessionCoveredSegment` is the one state where "the vector node
    /// strokes it" stops being true on screen. The editing-session target's
    /// interactive tile paints an OPAQUE cover
    /// (`SegmentTimelineBlockView.coversRetainedTextForEditingSession`:
    /// `panelBackground` + `selectedSubtitleSegmentFill`) over the retained node
    /// so the node's pre-edit glyphs cannot show through the live text input.
    /// That cover also hides the node's body outline, and the tile itself is
    /// built with `drawsCanvasChrome == false`, so from the moment this
    /// suppression shipped the edit-mode selection border had NO owner at all —
    /// the owner's "편집모드 자막세그먼트 하이라이트 테두리 안보임". The surface
    /// that covers the node therefore re-owns the outline, at the same rect and
    /// above the cover.
    static func swiftUIPageDrawsSegmentOutline(
        vectorSceneEnabled: Bool,
        isGap: Bool,
        isOverlappingSegment: Bool,
        isBoundaryDragAdjustedSegment: Bool,
        isMergePreviewSegment: Bool,
        isEditingSessionCoveredSegment: Bool = false
    ) -> Bool {
        if swiftUIPageBuildsBaseArtwork(vectorSceneEnabled: vectorSceneEnabled) {
            return true
        }
        return isOverlappingSegment
            || isBoundaryDragAdjustedSegment
            || isMergePreviewSegment
            || isEditingSessionCoveredSegment
    }

    /// The surface whose pixels the user sees.
    static func visibleOwner(
        vectorSceneEnabled: Bool = true,
        isPinchActive: Bool,
        isCommitMaterializationPending: Bool
    ) -> SubtitleLaneBasePresentationOwner {
        vectorScenePresents(
            vectorSceneEnabled: vectorSceneEnabled,
            isPinchActive: isPinchActive,
            isCommitMaterializationPending: isCommitMaterializationPending
        ) ? .retainedVectorScene : .swiftUIPage
    }

    /// Number of surfaces contributing visible base pixels. The invariant is
    /// that this is always exactly 1.
    static func visibleBaseOwnerCount(
        vectorSceneEnabled: Bool = true,
        isPinchActive: Bool,
        isCommitMaterializationPending: Bool
    ) -> Int {
        let vectorPresents = vectorScenePresents(
            vectorSceneEnabled: vectorSceneEnabled,
            isPinchActive: isPinchActive,
            isCommitMaterializationPending: isCommitMaterializationPending
        )
        let swiftUIVisible = swiftUIPageBuildsBaseArtwork(
            vectorSceneEnabled: vectorSceneEnabled
        )
        return (vectorPresents ? 1 : 0) + (swiftUIVisible ? 1 : 0)
    }

    /// Whether a lane state can present at least one block for a non-empty
    /// visible subtitle set.
    ///
    /// The 664 blank lane is the case this rejects: outside pinch, with visible
    /// subtitles, a lane that draws no base artwork is a functional failure even
    /// though selection chrome still paints one block.
    static func drawsVisibleSubtitleBlocks(
        visibleSubtitleCount: Int,
        vectorSceneEnabled: Bool = true,
        isPinchActive: Bool,
        isCommitMaterializationPending: Bool
    ) -> Bool {
        guard visibleSubtitleCount > 0 else { return false }
        return visibleBaseOwnerCount(
            vectorSceneEnabled: vectorSceneEnabled,
            isPinchActive: isPinchActive,
            isCommitMaterializationPending: isCommitMaterializationPending
        ) == 1
    }
}
