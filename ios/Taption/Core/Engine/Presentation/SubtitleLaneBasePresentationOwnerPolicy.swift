import Foundation

/// Who paints the subtitle lane's base artwork (block fills and static text).
///
/// ## The 664 regression this exists to make impossible
///
/// Two surfaces can draw subtitle blocks:
///
/// 1. the SwiftUI subtitle page (`SubtitleFrameTrackView`), whose static fill and
///    static text layers are the settled artwork, and
/// 2. the retained vector scene (`TimelineSegmentSurfaceHostUIView`), which
///    stands in for that page while it is hidden for pinch.
///
/// Historically the vector scene presented on *every* input, so the SwiftUI page
/// was made to stand its base layers down unconditionally
/// (`if !TimelineSegmentSurfaceLayerPolicy.isEnabled`) to avoid double-drawing
/// translucent fills. The retained-scene ownership fix then narrowed the vector
/// scene to `isPinchActive || isCommitMaterializationPending` — correctly, since
/// presenting outside that window painted a second copy of every block and arrow.
///
/// The two changes composed into a hole: **outside pinch, neither surface drew
/// the base artwork.** On the 664 device the lane showed only the selected
/// block — which survives because its border/arrows come from the per-block
/// interactive view — and every neighbouring subtitle was invisible, while the
/// session logged zero `subtitle_segment_vector_geometry` rows.
///
/// ## The contract
///
/// - The SwiftUI page **always builds** its base artwork. Its *visibility* is
///   controlled by the pinch coordinator (`layer.opacity = 0`), which can flip
///   inside a single transaction; artwork that was never built cannot appear
///   when it flips back.
/// - The retained vector scene presents **only** inside its ownership window,
///   which is exactly the window in which the SwiftUI page is hidden.
///
/// Therefore exactly one of them is visible at any moment: never two (the
/// double-render this replaced) and never zero (the 664 blank lane).
nonisolated enum SubtitleLaneBasePresentationOwner: String, Equatable, Sendable, CaseIterable {
    case swiftUIPage = "swiftui_page"
    case retainedVectorScene = "retained_vector_scene"
}

nonisolated enum SubtitleLaneBasePresentationOwnerPolicy {
    /// Whether the retained vector scene presents subtitle nodes right now.
    ///
    /// This is the ownership window introduced by the retained-scene fix and is
    /// deliberately unchanged: presenting outside it is what produced doubled
    /// arrows, the constant-offset ghost copy and the drag shimmer.
    static func vectorScenePresents(
        isPinchActive: Bool,
        isCommitMaterializationPending: Bool
    ) -> Bool {
        isPinchActive || isCommitMaterializationPending
    }

    /// Whether the SwiftUI page is hidden because the vector scene stands in for
    /// it. Identical predicate by construction — one definition, two readers.
    static func swiftUIPageIsHiddenForVectorScene(
        isPinchActive: Bool,
        isCommitMaterializationPending: Bool
    ) -> Bool {
        vectorScenePresents(
            isPinchActive: isPinchActive,
            isCommitMaterializationPending: isCommitMaterializationPending
        )
    }

    /// The SwiftUI page always builds block fills and static text.
    ///
    /// IMPORTANT!! This is a constant on purpose. Making it conditional on the
    /// vector-surface feature flag is exactly the 664 regression: the flag says
    /// "a vector scene exists", not "the vector scene is painting this frame".
    /// The page's contribution is gated by its own opacity, which the pinch
    /// coordinator owns.
    static let swiftUIPageBuildsBaseArtwork = true

    /// The surface whose pixels the user sees.
    static func visibleOwner(
        isPinchActive: Bool,
        isCommitMaterializationPending: Bool
    ) -> SubtitleLaneBasePresentationOwner {
        vectorScenePresents(
            isPinchActive: isPinchActive,
            isCommitMaterializationPending: isCommitMaterializationPending
        ) ? .retainedVectorScene : .swiftUIPage
    }

    /// Number of surfaces contributing visible base pixels. The invariant is
    /// that this is always exactly 1.
    static func visibleBaseOwnerCount(
        isPinchActive: Bool,
        isCommitMaterializationPending: Bool
    ) -> Int {
        let vectorPresents = vectorScenePresents(
            isPinchActive: isPinchActive,
            isCommitMaterializationPending: isCommitMaterializationPending
        )
        let swiftUIVisible = swiftUIPageBuildsBaseArtwork && !vectorPresents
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
        isPinchActive: Bool,
        isCommitMaterializationPending: Bool
    ) -> Bool {
        guard visibleSubtitleCount > 0 else { return false }
        return visibleBaseOwnerCount(
            isPinchActive: isPinchActive,
            isCommitMaterializationPending: isCommitMaterializationPending
        ) == 1
    }
}
