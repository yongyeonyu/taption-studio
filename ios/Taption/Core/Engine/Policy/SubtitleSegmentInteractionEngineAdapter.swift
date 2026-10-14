import CoreGraphics
import Foundation
import TaptionCoreEngine

/// App-model boundary for the packaged subtitle interaction contract.
/// Presentation and UX owners consume only these app-local values; package
/// DTO conversion stays inside `Core/Engine`.
nonisolated enum SubtitleSegmentInteractionEngineAdapter {
    enum MoveDirection: Equatable, Sendable {
        case previous
        case next
    }

    struct VisualState: Equatable, Sendable {
        let isHighlighted: Bool
        let retainsSilenceFill: Bool
        let usesRealSubtitleHighlightOutline: Bool
    }

    static let isLongPressEnabled =
        PackagedSubtitleSegmentLongPressPolicy.isEnabled
    static let longPressActivationDuration =
        PackagedSubtitleSegmentLongPressPolicy.activationDuration
    static let maximumLongPressTouchTravel =
        PackagedSubtitleSegmentLongPressPolicy.maximumTouchTravel
    static let minimumHorizontalMoveTranslation =
        PackagedSubtitleSegmentLongPressPolicy.minimumHorizontalTranslation

    static func moveDirection(for translationX: CGFloat) -> MoveDirection? {
        switch PackagedSubtitleSegmentLongPressPolicy.direction(
            for: translationX
        ) {
        case .previous: .previous
        case .next: .next
        case nil: nil
        }
    }

    static func insertionIndex(
        rows: [SubtitleSegment],
        movingIndex: Int,
        cursorFrame: Int,
        direction: MoveDirection?,
        includesSilenceRows: Bool,
        countsRightMoveByEndFrame: Bool,
        rangeForSegment: (SubtitleSegment) -> (
            startFrame: Int,
            endFrame: Int
        )?
    ) -> Int {
        let packagedDirection: PackagedSubtitleSegmentMoveDirection? =
            switch direction {
            case .previous: .previous
            case .next: .next
            case nil: nil
            }
        return PackagedSubtitleSegmentReorderPolicy.insertionIndex(
            rows: rows,
            movingIndex: movingIndex,
            cursorFrame: cursorFrame,
            direction: packagedDirection,
            includesSilenceRows: includesSilenceRows,
            countsRightMoveByEndFrame: countsRightMoveByEndFrame,
            isSilence: \.isGap,
            frameRange: { row in
                rangeForSegment(row).map {
                    PackagedSubtitleSegmentFrameRange(
                        startFrame: $0.startFrame,
                        endFrame: $0.endFrame,
                        allowsZeroDuration: row.isGap
                    )
                }
            }
        )
    }

    static func shouldPublishReorderUpdate(
        direction: MoveDirection?,
        targetStartFrame: Int?,
        sourceStartFrame: Int,
        priorUpdateCount: Int
    ) -> Bool {
        let packagedDirection: PackagedSubtitleSegmentMoveDirection? =
            switch direction {
            case .previous: .previous
            case .next: .next
            case nil: nil
            }
        return PackagedSubtitleSegmentReorderPolicy.shouldPublishUpdate(
            direction: packagedDirection,
            targetStartFrame: targetStartFrame,
            sourceStartFrame: sourceStartFrame,
            priorUpdateCount: priorUpdateCount
        )
    }

    static func visualState(
        isSilence: Bool,
        isPlayheadContained: Bool,
        isSelected: Bool,
        isEditing: Bool
    ) -> VisualState {
        let packaged = PackagedSubtitleSegmentVisualPolicy.resolve(
            isSilence: isSilence,
            isPlayheadContained: isPlayheadContained,
            isSelected: isSelected,
            isEditing: isEditing
        )
        return VisualState(
            isHighlighted: packaged.isHighlighted,
            retainsSilenceFill: packaged.retainsSilenceFill,
            usesRealSubtitleHighlightOutline:
                packaged.usesRealSubtitleHighlightOutline
        )
    }

    static func splitRange(
        _ range: SubtitleBoundaryFrameRange,
        at proposedFrame: Int,
        minimumSideFrames: Int,
        leadingIsSilence: Bool = false,
        trailingIsSilence: Bool = false
    ) -> (
        leading: SubtitleBoundaryFrameRange,
        trailing: SubtitleBoundaryFrameRange
    )? {
        // The app's reading-duration minimum applies to text, not silence.
        // Admit each empty half at one frame before using the engine split.
        var boundedFrame = proposedFrame
        var engineMinimum = minimumSideFrames
        if leadingIsSilence || trailingIsSilence {
            let textMinimum = max(1, minimumSideFrames)
            let leadingMinimum = leadingIsSilence ? 1 : textMinimum
            let trailingMinimum = trailingIsSilence ? 1 : textMinimum
            let (requiredFrames, overflowed) = leadingMinimum.addingReportingOverflow(trailingMinimum)
            guard !overflowed, range.endFrame - range.startFrame >= requiredFrames else { return nil }
            boundedFrame = min(max(range.startFrame + leadingMinimum, proposedFrame),
                               range.endFrame - trailingMinimum)
            engineMinimum = 1
        }
        guard let result = PackagedSubtitleSegmentEditPolicy.split(
            range: PackagedSubtitleSegmentFrameRange(
                startFrame: range.startFrame,
                endFrame: range.endFrame
            ),
            at: boundedFrame,
            minimumSideFrames: engineMinimum
        ) else {
            return nil
        }
        return (
            SubtitleBoundaryFrameRange(
                startFrame: result.leading.startFrame,
                endFrame: result.leading.endFrame
            ),
            SubtitleBoundaryFrameRange(
                startFrame: result.trailing.startFrame,
                endFrame: result.trailing.endFrame
            )
        )
    }

    static func trimRange(
        _ range: SubtitleBoundaryFrameRange,
        edge: SubtitleBoundaryEdge,
        targetFrame: Int,
        totalFrames: Int,
        minimumDurationFrames: Int
    ) -> SubtitleBoundaryFrameRange? {
        guard let result = PackagedSubtitleSegmentEditPolicy.trim(
            range: PackagedSubtitleSegmentFrameRange(
                startFrame: range.startFrame,
                endFrame: range.endFrame,
                allowsZeroDuration: range.startFrame == range.endFrame
            ),
            edge: edge == .start ? .start : .end,
            targetFrame: targetFrame,
            totalFrames: totalFrames,
            minimumDurationFrames: minimumDurationFrames
        ) else {
            return nil
        }
        return SubtitleBoundaryFrameRange(
            startFrame: result.startFrame,
            endFrame: result.endFrame,
            allowsZeroDuration: result.startFrame == result.endFrame
        )
    }

    static func mergedRange(
        _ ranges: [SubtitleBoundaryFrameRange]
    ) -> SubtitleBoundaryFrameRange? {
        guard let result = PackagedSubtitleSegmentEditPolicy.mergedRange(
            ranges.map {
                PackagedSubtitleSegmentFrameRange(
                    startFrame: $0.startFrame,
                    endFrame: $0.endFrame,
                    allowsZeroDuration: $0.startFrame == $0.endFrame
                )
            }
        ) else {
            return nil
        }
        return SubtitleBoundaryFrameRange(
            startFrame: result.startFrame,
            endFrame: result.endFrame,
            allowsZeroDuration: result.startFrame == result.endFrame
        )
    }

    static func sharedSeamHandleOwners(
        orderedRealSegmentIDs: [UUID],
        attachedBoundaryHandleKeys: Set<SubtitleBoundaryHandleKey>,
        selectedSegmentID: UUID?
    ) -> Set<SubtitleBoundaryHandleKey> {
        let packagedKeys = Set(attachedBoundaryHandleKeys.map {
            PackagedSubtitleBoundaryHandleKey(
                segmentID: $0.segmentID,
                edge: $0.edge == .start ? .start : .end
            )
        })
        return Set(
            PackagedSubtitleSharedSeamOwnershipPolicy.resolveHandleOwners(
                orderedRealSegmentIDs: orderedRealSegmentIDs,
                attachedHandleKeys: packagedKeys,
                selectedSegmentID: selectedSegmentID
            ).map {
                SubtitleBoundaryHandleKey(
                    segmentID: $0.segmentID,
                    edge: $0.edge == .start ? .start : .end
                )
            }
        )
    }

    static func ownsStartSeam(
        segmentID: UUID,
        previousSegmentID: UUID?,
        selectedSegmentID: UUID?
    ) -> Bool {
        PackagedSubtitleSharedSeamOwnershipPolicy.ownsStartSeam(
            segmentID: segmentID,
            previousSegmentID: previousSegmentID,
            selectedSegmentID: selectedSegmentID
        )
    }

    static func ownsEndSeam(
        segmentID: UUID,
        nextSegmentID: UUID?,
        selectedSegmentID: UUID?
    ) -> Bool {
        PackagedSubtitleSharedSeamOwnershipPolicy.ownsEndSeam(
            segmentID: segmentID,
            nextSegmentID: nextSegmentID,
            selectedSegmentID: selectedSegmentID
        )
    }
}

nonisolated struct SubtitleBoundaryArrowLongPressRoutingState {
    nonisolated enum Route: Equatable {
        case idle
        case boundaryTrim
        case reorder
    }

    private var packaged = PackagedSubtitleBoundaryArrowLongPressState()

    var route: Route { Self.route(from: packaged.route) }
    var isPromotionArmed: Bool { packaged.isPromotionArmed }

    mutating func begin(allowsReorder: Bool) {
        packaged.begin(allowsReorder: allowsReorder)
    }

    mutating func observePreactivationTravel(_ translation: CGSize) {
        packaged.observePreactivationTravel(translation)
    }

    @discardableResult
    mutating func promoteIfArmed() -> Bool {
        packaged.promoteIfArmed()
    }

    @discardableResult
    mutating func end() -> Route {
        Self.route(from: packaged.end())
    }

    mutating func reset() {
        packaged.reset()
    }

    static func inputRoute(for edge: SubtitleBoundaryEdge) -> String {
        PackagedSubtitleBoundaryArrowLongPressState.inputRoute(
            for: edge == .start ? .start : .end
        )
    }

    private static func route(
        from packagedRoute: PackagedSubtitleBoundaryArrowLongPressState.Route
    ) -> Route {
        switch packagedRoute {
        case .idle: .idle
        case .boundaryTrim: .boundaryTrim
        case .reorder: .reorder
        }
    }
}

nonisolated struct SubtitleOutsideDismissTouchState {
    private var packaged = PackagedSubtitleOutsideDismissTouchState()

    @discardableResult
    mutating func begin() -> Bool {
        packaged.begin()
    }

    mutating func end() {
        packaged.end()
    }
}

nonisolated struct SubtitleOverwriteSweepEngineIndex: Equatable, Sendable {
    let packaged: PackagedSubtitleOverwriteSweepIndex

    var sourceRevision: UInt64 { packaged.sourceRevision }

    init(
        source: [SubtitleSegment],
        segmentID: UUID,
        sourceFrameRanges: [UUID: SubtitleBoundaryFrameRange]
    ) {
        let fallback = sourceFrameRanges[segmentID]
            ?? SubtitleBoundaryFrameRange(startFrame: 0, endFrame: 1)
        packaged = PackagedSubtitleOverwriteSweepIndex(
            rows: Self.rows(
                source: source,
                sourceFrameRanges: sourceFrameRanges
            ),
            anchorID: segmentID,
            fallbackAnchorRange: Self.packagedRange(fallback)
        )
    }

    static func rows(
        source: [SubtitleSegment],
        sourceFrameRanges: [UUID: SubtitleBoundaryFrameRange]
    ) -> [PackagedSubtitleOverwriteSweepRow] {
        source.compactMap { segment in
            guard let range = sourceFrameRanges[segment.id] else { return nil }
            return PackagedSubtitleOverwriteSweepRow(
                id: segment.id,
                sourceIndex: segment.index,
                frameRange: packagedRange(range),
                isSilence: segment.isGap
            )
        }
    }

    static func packagedRange(
        _ range: SubtitleBoundaryFrameRange
    ) -> PackagedSubtitleSegmentFrameRange {
        PackagedSubtitleSegmentFrameRange(
            startFrame: range.startFrame,
            endFrame: range.endFrame,
            allowsZeroDuration: range.startFrame == range.endFrame
        )
    }
}

nonisolated enum SubtitleOverwriteSweepEngineDirection: Equatable, Sendable {
    case none
    case previous
    case next
}

nonisolated struct SubtitleOverwriteSweepEngineProposal: Equatable, Sendable {
    let anchorID: UUID
    let coveredSegmentIDs: [UUID]
    let selectedSegmentIDs: [UUID]
    let direction: SubtitleOverwriteSweepEngineDirection
    let proposedRange: SubtitleBoundaryFrameRange
    let sourceRevision: UInt64
}

nonisolated struct SubtitleOverwriteSweepEngineResolution: Equatable, Sendable {
    let proposal: SubtitleOverwriteSweepEngineProposal?
    let crossedSegmentIDs: [UUID]
    let crossedBoundaryFrames: [Int]

    static let empty = SubtitleOverwriteSweepEngineResolution(
        proposal: nil,
        crossedSegmentIDs: [],
        crossedBoundaryFrames: []
    )
}

nonisolated struct SubtitleOverwriteSweepEngineState: Equatable, Sendable {
    fileprivate var packaged = PackagedSubtitleOverwriteSweepState()

    var crossedSegmentIDSet: Set<UUID> { packaged.crossedSegmentIDSet }
    var addedSegmentIDs: [UUID] { packaged.addedSegmentIDs }
    var removedSegmentIDs: [UUID] { packaged.removedSegmentIDs }
    var addedBoundaryFrames: [Int] { packaged.addedBoundaryFrames }
    var removedBoundaryFrames: [Int] { packaged.removedBoundaryFrames }
    var proposalBuildCount: Int { packaged.proposalBuildCount }

    mutating func clear() {
        packaged.clear()
    }
}

nonisolated enum SubtitleOverwriteSweepEngineAdapter {
    static func update(
        index: SubtitleOverwriteSweepEngineIndex,
        state: inout SubtitleOverwriteSweepEngineState,
        targetRange: SubtitleBoundaryFrameRange
    ) -> SubtitleOverwriteSweepEngineResolution {
        map(
            PackagedSubtitleOverwriteSweepPolicy.update(
                index: index.packaged,
                state: &state.packaged,
                targetRange: SubtitleOverwriteSweepEngineIndex.packagedRange(
                    targetRange
                )
            )
        )
    }

    static func finish(
        index: SubtitleOverwriteSweepEngineIndex,
        state: inout SubtitleOverwriteSweepEngineState,
        targetRange: SubtitleBoundaryFrameRange
    ) -> SubtitleOverwriteSweepEngineResolution {
        map(
            PackagedSubtitleOverwriteSweepPolicy.finish(
                index: index.packaged,
                state: &state.packaged,
                targetRange: SubtitleOverwriteSweepEngineIndex.packagedRange(
                    targetRange
                )
            )
        )
    }

    static func sourceRevision(
        source: [SubtitleSegment],
        sourceFrameRanges: [UUID: SubtitleBoundaryFrameRange]
    ) -> UInt64 {
        PackagedSubtitleSegmentSourceRevision.resolve(
            rows: SubtitleOverwriteSweepEngineIndex.rows(
                source: source,
                sourceFrameRanges: sourceFrameRanges
            )
        )
    }

    private static func map(
        _ resolution: PackagedSubtitleOverwriteSweepResolution
    ) -> SubtitleOverwriteSweepEngineResolution {
        SubtitleOverwriteSweepEngineResolution(
            proposal: resolution.proposal.map { proposal in
                SubtitleOverwriteSweepEngineProposal(
                    anchorID: proposal.anchorID,
                    coveredSegmentIDs: proposal.coveredSegmentIDs,
                    selectedSegmentIDs: proposal.selectedSegmentIDs,
                    direction: direction(from: proposal.direction),
                    proposedRange: SubtitleBoundaryFrameRange(
                        startFrame: proposal.proposedRange.startFrame,
                        endFrame: proposal.proposedRange.endFrame
                    ),
                    sourceRevision: proposal.sourceRevision
                )
            },
            crossedSegmentIDs: resolution.crossedSegmentIDs,
            crossedBoundaryFrames: resolution.crossedBoundaryFrames
        )
    }

    private static func direction(
        from direction: PackagedSubtitleOverwriteSweepDirection
    ) -> SubtitleOverwriteSweepEngineDirection {
        switch direction {
        case .none: .none
        case .previous: .previous
        case .next: .next
        }
    }
}
