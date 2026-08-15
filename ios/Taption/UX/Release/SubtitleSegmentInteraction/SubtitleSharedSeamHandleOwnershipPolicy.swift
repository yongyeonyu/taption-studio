import Foundation

/// Resolves one and only one interactive handle for every attached subtitle
/// seam. The selected subtitle owns the seam when it participates; otherwise
/// the left subtitle's end handle is the deterministic owner.
nonisolated enum SubtitleSharedSeamHandleOwnershipPolicy {
    static func resolve(
        orderedRealSegments: [SubtitleSegment],
        attachedBoundaryHandleKeys: Set<SubtitleBoundaryHandleKey>,
        selectedSegmentID: UUID?
    ) -> Set<SubtitleBoundaryHandleKey> {
        SubtitleSegmentInteractionEngineAdapter.sharedSeamHandleOwners(
            orderedRealSegmentIDs: orderedRealSegments.map(\.id),
            attachedBoundaryHandleKeys: attachedBoundaryHandleKeys,
            selectedSegmentID: selectedSegmentID
        )
    }
}
