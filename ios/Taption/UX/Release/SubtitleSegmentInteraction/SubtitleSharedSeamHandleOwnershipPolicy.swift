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
        var owners: Set<SubtitleBoundaryHandleKey> = []
        owners.reserveCapacity(max(2, orderedRealSegments.count - 1))

        // The selected cue always keeps both exterior edit targets. Attached
        // seams below collapse the facing pair back to one deterministic owner.
        if let selected = orderedRealSegments.first(where: {
            $0.id == selectedSegmentID
        }) {
            owners.insert(
                SubtitleBoundaryHandleKey(segmentID: selected.id, edge: .start)
            )
            owners.insert(
                SubtitleBoundaryHandleKey(segmentID: selected.id, edge: .end)
            )
        }

        for (left, right) in zip(
            orderedRealSegments.dropLast(),
            orderedRealSegments.dropFirst()
        ) {
            let leftEnd = SubtitleBoundaryHandleKey(
                segmentID: left.id,
                edge: .end
            )
            let rightStart = SubtitleBoundaryHandleKey(
                segmentID: right.id,
                edge: .start
            )
            guard attachedBoundaryHandleKeys.contains(leftEnd),
                  attachedBoundaryHandleKeys.contains(rightStart) else {
                continue
            }

            owners.remove(leftEnd)
            owners.remove(rightStart)
            if selectedSegmentID == right.id {
                owners.insert(rightStart)
            } else {
                owners.insert(leftEnd)
            }
        }

        return owners
    }
}
