import CoreGraphics
import Foundation

/// Direction of one whole subtitle-segment reorder.
public enum PackagedSubtitleSegmentMoveDirection: String, Equatable, Sendable {
    case previous
    case next
}

/// Shared long-press thresholds for real and silence subtitle rows.
///
/// UIKit and SwiftUI collect the contact. This policy owns only the timer-free
/// decision, so a body and either boundary arrow cannot drift apart.
public enum PackagedSubtitleSegmentLongPressPolicy {
    public static let isEnabled = true
    public static let activationDuration: TimeInterval = 0.4
    public static let maximumTouchTravel: CGFloat = 18
    public static let minimumHorizontalTranslation: CGFloat = 24

    public static func direction(
        for translationX: CGFloat
    ) -> PackagedSubtitleSegmentMoveDirection? {
        guard translationX.isFinite else { return nil }
        if translationX <= -minimumHorizontalTranslation {
            return .previous
        }
        if translationX >= minimumHorizontalTranslation {
            return .next
        }
        return nil
    }
}

public enum PackagedSubtitleBoundaryEdge: String, Equatable, Sendable {
    case start
    case end
}

/// Timer-free state transition for a boundary-arrow contact. A quick move
/// remains Trim; a stationary hold promotes the same contact to Reorder.
public struct PackagedSubtitleBoundaryArrowLongPressState: Equatable, Sendable {
    public enum Route: Equatable, Sendable {
        case idle
        case boundaryTrim
        case reorder
    }

    public private(set) var route: Route = .idle
    public private(set) var isPromotionArmed = false

    public init() {}

    public mutating func begin(allowsReorder: Bool) {
        route = .boundaryTrim
        isPromotionArmed = allowsReorder
    }

    public mutating func observePreactivationTravel(_ translation: CGSize) {
        guard route == .boundaryTrim,
              isPromotionArmed,
              translation.width.isFinite,
              translation.height.isFinite else {
            return
        }
        // A deliberate horizontal trim owns the arrow, even if the finger then pauses.
        let horizontalTrim = abs(translation.width) >= 8 && abs(translation.width) > abs(translation.height)
        if horizontalTrim || hypot(translation.width, translation.height)
            > PackagedSubtitleSegmentLongPressPolicy.maximumTouchTravel {
            isPromotionArmed = false
        }
    }

    @discardableResult
    public mutating func promoteIfArmed() -> Bool {
        guard route == .boundaryTrim, isPromotionArmed else { return false }
        route = .reorder
        isPromotionArmed = false
        return true
    }

    @discardableResult
    public mutating func end() -> Route {
        let completedRoute = route
        reset()
        return completedRoute
    }

    public mutating func reset() {
        route = .idle
        isPromotionArmed = false
    }

    public static func inputRoute(
        for edge: PackagedSubtitleBoundaryEdge
    ) -> String {
        "boundary_arrow_\(edge.rawValue)"
    }
}

/// Exact frame range used by the subtitle interaction package. The app adapter
/// converts project-model values at the boundary; the package owns no text,
/// media, persistence, Undo or save state.
public struct PackagedSubtitleSegmentFrameRange: Equatable, Hashable, Sendable {
    public let startFrame: Int
    public let endFrame: Int

    public init(
        startFrame: Int,
        endFrame: Int,
        allowsZeroDuration: Bool = false
    ) {
        self.startFrame = max(0, startFrame)
        let (nextFrame, overflowed) = self.startFrame
            .addingReportingOverflow(1)
        let minimumEnd = allowsZeroDuration || overflowed
            ? self.startFrame
            : nextFrame
        self.endFrame = max(minimumEnd, endFrame)
    }

    public var durationFrames: Int {
        max(0, endFrame - startFrame)
    }
}

public struct PackagedSubtitleSegmentSplitResult: Equatable, Sendable {
    public let leading: PackagedSubtitleSegmentFrameRange
    public let trailing: PackagedSubtitleSegmentFrameRange

    public init(
        leading: PackagedSubtitleSegmentFrameRange,
        trailing: PackagedSubtitleSegmentFrameRange
    ) {
        self.leading = leading
        self.trailing = trailing
    }
}

/// Frame-only trim, split and merge kernels. Text, speaker metadata, UUID
/// creation, document replacement, Undo and save remain app responsibilities.
public enum PackagedSubtitleSegmentEditPolicy {
    public static func trim(
        range: PackagedSubtitleSegmentFrameRange,
        edge: PackagedSubtitleBoundaryEdge,
        targetFrame: Int,
        totalFrames: Int,
        minimumDurationFrames: Int = 1
    ) -> PackagedSubtitleSegmentFrameRange? {
        guard totalFrames > 0 else { return nil }
        let minimumDuration = max(1, minimumDurationFrames)
        let boundedEnd = min(max(range.endFrame, 0), totalFrames)
        let boundedStart = min(max(range.startFrame, 0), boundedEnd)
        switch edge {
        case .start:
            let latest = boundedEnd - minimumDuration
            guard latest >= 0 else { return nil }
            return .init(
                startFrame: min(max(0, targetFrame), latest),
                endFrame: boundedEnd
            )
        case .end:
            let (minimumEnd, overflowed) = boundedStart
                .addingReportingOverflow(minimumDuration)
            guard !overflowed, minimumEnd <= totalFrames else { return nil }
            return .init(
                startFrame: boundedStart,
                endFrame: min(max(minimumEnd, targetFrame), totalFrames)
            )
        }
    }

    public static func split(
        range: PackagedSubtitleSegmentFrameRange,
        at proposedFrame: Int,
        minimumSideFrames: Int = 1
    ) -> PackagedSubtitleSegmentSplitResult? {
        let minimum = max(1, minimumSideFrames)
        let (minimumTotal, overflowed) = minimum.multipliedReportingOverflow(
            by: 2
        )
        guard !overflowed, range.durationFrames >= minimumTotal else {
            return nil
        }
        let lower = range.startFrame + minimum
        let upper = range.endFrame - minimum
        let splitFrame = min(max(lower, proposedFrame), upper)
        return .init(
            leading: .init(
                startFrame: range.startFrame,
                endFrame: splitFrame
            ),
            trailing: .init(
                startFrame: splitFrame,
                endFrame: range.endFrame
            )
        )
    }

    public static func mergedRange(
        _ ranges: [PackagedSubtitleSegmentFrameRange]
    ) -> PackagedSubtitleSegmentFrameRange? {
        guard let start = ranges.map(\.startFrame).min(),
              let end = ranges.map(\.endFrame).max() else {
            return nil
        }
        return .init(startFrame: start, endFrame: end)
    }
}

public struct PackagedSubtitleBoundaryHandleKey: Equatable, Hashable, Sendable {
    public let segmentID: UUID
    public let edge: PackagedSubtitleBoundaryEdge

    public init(segmentID: UUID, edge: PackagedSubtitleBoundaryEdge) {
        self.segmentID = segmentID
        self.edge = edge
    }
}

public enum PackagedSubtitleSharedSeamOwnershipPolicy {
    public static func resolveHandleOwners(
        orderedRealSegmentIDs: [UUID],
        attachedHandleKeys: Set<PackagedSubtitleBoundaryHandleKey>,
        selectedSegmentID: UUID?
    ) -> Set<PackagedSubtitleBoundaryHandleKey> {
        var owners: Set<PackagedSubtitleBoundaryHandleKey> = []
        owners.reserveCapacity(max(2, orderedRealSegmentIDs.count - 1))
        if let selectedSegmentID,
           orderedRealSegmentIDs.contains(selectedSegmentID) {
            owners.insert(.init(segmentID: selectedSegmentID, edge: .start))
            owners.insert(.init(segmentID: selectedSegmentID, edge: .end))
        }
        for (leftID, rightID) in zip(
            orderedRealSegmentIDs.dropLast(),
            orderedRealSegmentIDs.dropFirst()
        ) {
            let leftEnd = PackagedSubtitleBoundaryHandleKey(
                segmentID: leftID,
                edge: .end
            )
            let rightStart = PackagedSubtitleBoundaryHandleKey(
                segmentID: rightID,
                edge: .start
            )
            guard attachedHandleKeys.contains(leftEnd),
                  attachedHandleKeys.contains(rightStart) else {
                continue
            }
            owners.remove(leftEnd)
            owners.remove(rightStart)
            owners.insert(selectedSegmentID == rightID ? rightStart : leftEnd)
        }
        return owners
    }

    public static func ownsStartSeam(
        segmentID: UUID,
        previousSegmentID: UUID?,
        selectedSegmentID: UUID?
    ) -> Bool {
        previousSegmentID == nil || selectedSegmentID == segmentID
    }

    public static func ownsEndSeam(
        segmentID _: UUID,
        nextSegmentID: UUID?,
        selectedSegmentID: UUID?
    ) -> Bool {
        guard let nextSegmentID else { return true }
        return selectedSegmentID != nextSegmentID
    }
}

/// Result of a UI-free whole-row reorder. `Row` remains the caller's value;
/// this avoids materializing a second 1,288-row document on every input sample.
public struct PackagedSubtitleSegmentReorderResult<Row, FrameRange> {
    public let rows: [Row]
    public let changedRanges: [UUID: FrameRange]
    public let affectedSegmentIDs: Set<UUID>
    public let didAdjust: Bool

    public init(
        rows: [Row],
        changedRanges: [UUID: FrameRange],
        affectedSegmentIDs: Set<UUID>,
        didAdjust: Bool
    ) {
        self.rows = rows
        self.changedRanges = changedRanges
        self.affectedSegmentIDs = affectedSegmentIDs
        self.didAdjust = didAdjust
    }
}

extension PackagedSubtitleSegmentReorderResult: Equatable
where Row: Equatable, FrameRange: Equatable {}

extension PackagedSubtitleSegmentReorderResult: Sendable
where Row: Sendable, FrameRange: Sendable {}

/// Frame-native reorder calculations shared by real and silence segments.
public enum PackagedSubtitleSegmentReorderPolicy {
    /// Resolves the insertion slot without allocating a converted row array.
    public static func insertionIndex<Row>(
        rows: [Row],
        movingIndex: Int,
        cursorFrame: Int,
        direction: PackagedSubtitleSegmentMoveDirection?,
        includesSilenceRows: Bool,
        countsRightMoveByEndFrame: Bool,
        isSilence: (Row) -> Bool,
        frameRange: (Row) -> PackagedSubtitleSegmentFrameRange?
    ) -> Int {
        guard rows.indices.contains(movingIndex), direction != nil else {
            return movingIndex
        }

        let clampedFrame = max(0, cursorFrame)
        var insertionIndex = 0
        for (offset, row) in rows.enumerated() where offset != movingIndex {
            guard includesSilenceRows || !isSilence(row),
                  let range = frameRange(row) else {
                continue
            }
            let isAheadOfCursor: Bool
            switch direction {
            case .next:
                if countsRightMoveByEndFrame {
                    isAheadOfCursor = range.endFrame <= clampedFrame
                } else if offset == movingIndex + 1 {
                    isAheadOfCursor = range.startFrame <= clampedFrame
                } else {
                    isAheadOfCursor = range.startFrame < clampedFrame
                }
            case .previous:
                isAheadOfCursor = range.endFrame <= clampedFrame
            case nil:
                isAheadOfCursor = false
            }
            if isAheadOfCursor {
                insertionIndex += 1
            }
        }
        return min(max(insertionIndex, 0), max(0, rows.count - 1))
    }

    /// Reorders one row and repacks only the crossed range. Every crossed real
    /// or silence row keeps its identity and duration.
    public static func reorder<Row, FrameRange>(
        rows: [Row],
        ranges: [UUID: FrameRange],
        movingIndex: Int,
        destinationIndex: Int,
        materializeRows: Bool = true,
        id: (Row) -> UUID,
        frameRange: (FrameRange) -> PackagedSubtitleSegmentFrameRange,
        makeFrameRange: (Int, Int) -> FrameRange
    ) -> PackagedSubtitleSegmentReorderResult<Row, FrameRange> {
        guard rows.indices.contains(movingIndex) else {
            return .init(
                rows: rows,
                changedRanges: [:],
                affectedSegmentIDs: [],
                didAdjust: false
            )
        }
        let insertionIndex = min(max(destinationIndex, 0), rows.count - 1)
        guard insertionIndex != movingIndex else {
            return .init(
                rows: rows,
                changedRanges: [:],
                affectedSegmentIDs: [],
                didAdjust: false
            )
        }

        let affectedLowerBound = min(movingIndex, insertionIndex)
        let affectedUpperBound = max(movingIndex, insertionIndex)
        // Repack IDs without copying the caller's rows or requesting the
        // same ID again for the minimum, changed ranges and affected set.
        var affectedIDs = rows[affectedLowerBound...affectedUpperBound].map(id)
        let movingID = affectedIDs.remove(at: movingIndex - affectedLowerBound)
        affectedIDs.insert(movingID, at: insertionIndex - affectedLowerBound)

        let packStartFrame: Int
        if affectedLowerBound > 0,
           let previousRange = ranges[id(rows[affectedLowerBound - 1])] {
            packStartFrame = frameRange(previousRange).endFrame
        } else {
            var earliest: Int?
            for rowID in affectedIDs {
                guard let range = ranges[rowID] else { continue }
                earliest = min(earliest ?? Int.max, frameRange(range).startFrame)
            }
            packStartFrame = earliest ?? 0
        }

        var changedRanges: [UUID: FrameRange] = [:]
        changedRanges.reserveCapacity(affectedIDs.count)
        var cursor = packStartFrame
        for rowID in affectedIDs {
            guard let originalRange = ranges[rowID] else { continue }
            let packagedRange = frameRange(originalRange)
            let duration = packagedRange.durationFrames
            let (updatedEndFrame, overflowed) = cursor.addingReportingOverflow(
                duration
            )
            guard !overflowed else {
                return .init(
                    rows: rows,
                    changedRanges: [:],
                    affectedSegmentIDs: [],
                    didAdjust: false
                )
            }
            let updatedRange = makeFrameRange(cursor, updatedEndFrame)
            if frameRange(updatedRange) != packagedRange {
                changedRanges[rowID] = updatedRange
            }
            cursor = updatedEndFrame
        }

        let outputRows: [Row]
        if materializeRows {
            var reorderedRows = rows
            reorderedRows.remove(at: movingIndex)
            reorderedRows.insert(rows[movingIndex], at: insertionIndex)
            outputRows = reorderedRows
        } else {
            outputRows = rows
        }
        return .init(
            rows: outputRows,
            changedRanges: changedRanges,
            affectedSegmentIDs: Set(affectedIDs),
            didAdjust: true
        )
    }

    /// A terminal sample that returns to the source frame is a visible update
    /// during the hold and a complete no-op on release.
    public static func shouldPublishUpdate(
        direction: PackagedSubtitleSegmentMoveDirection?,
        targetStartFrame: Int?,
        sourceStartFrame: Int,
        priorUpdateCount: Int
    ) -> Bool {
        direction != nil
            || (
                priorUpdateCount > 0
                    && targetStartFrame == sourceStartFrame
            )
    }
}

public enum PackagedSubtitleSegmentOperation: String, CaseIterable, Hashable, Sendable {
    case select
    case trim
    case reorder
    case split
    case merge
    case overwrite
    case delete
    case silenceAdd
    case cancel
}

public struct PackagedSubtitleSegmentOperationContract: Equatable, Sendable {
    public let updatesVisibleStatePerInput: Bool
    public let commitsDocumentOnRelease: Bool
    public let requiresExplicitConfirmation: Bool
    public let supportsSilenceSegment: Bool

    public init(
        updatesVisibleStatePerInput: Bool,
        commitsDocumentOnRelease: Bool,
        requiresExplicitConfirmation: Bool,
        supportsSilenceSegment: Bool
    ) {
        self.updatesVisibleStatePerInput = updatesVisibleStatePerInput
        self.commitsDocumentOnRelease = commitsDocumentOnRelease
        self.requiresExplicitConfirmation = requiresExplicitConfirmation
        self.supportsSilenceSegment = supportsSilenceSegment
    }
}

/// Public inventory of the subtitle-segment edit contract. It describes when
/// app-owned document/Undo/save adapters may commit; it performs no side effect.
public enum PackagedSubtitleSegmentOperationPolicy {
    public static func contract(
        for operation: PackagedSubtitleSegmentOperation
    ) -> PackagedSubtitleSegmentOperationContract {
        switch operation {
        case .select:
            return .init(
                updatesVisibleStatePerInput: true,
                commitsDocumentOnRelease: false,
                requiresExplicitConfirmation: false,
                supportsSilenceSegment: true
            )
        case .trim:
            return .init(
                updatesVisibleStatePerInput: true,
                commitsDocumentOnRelease: true,
                requiresExplicitConfirmation: false,
                supportsSilenceSegment: true
            )
        case .reorder:
            return .init(
                updatesVisibleStatePerInput: true,
                commitsDocumentOnRelease: true,
                requiresExplicitConfirmation: false,
                supportsSilenceSegment: true
            )
        case .split:
            return .init(
                updatesVisibleStatePerInput: true,
                commitsDocumentOnRelease: false,
                requiresExplicitConfirmation: true,
                supportsSilenceSegment: false
            )
        case .merge, .overwrite, .delete:
            return .init(
                updatesVisibleStatePerInput: true,
                commitsDocumentOnRelease: false,
                requiresExplicitConfirmation: true,
                supportsSilenceSegment: false
            )
        case .silenceAdd:
            return .init(
                updatesVisibleStatePerInput: true,
                commitsDocumentOnRelease: false,
                requiresExplicitConfirmation: true,
                supportsSilenceSegment: true
            )
        case .cancel:
            return .init(
                updatesVisibleStatePerInput: true,
                commitsDocumentOnRelease: false,
                requiresExplicitConfirmation: false,
                supportsSilenceSegment: true
            )
        }
    }
}

/// Timer-free duplicate suppression for the full-screen split outside-contact
/// surface. UIKit owns touch delivery; the first contact invokes app-owned
/// cancellation synchronously and later callbacks in that sequence do nothing.
public struct PackagedSubtitleOutsideDismissTouchState: Equatable, Sendable {
    public private(set) var isTouchSequenceActive = false

    public init() {}

    @discardableResult
    public mutating func begin() -> Bool {
        guard !isTouchSequenceActive else { return false }
        isTouchSequenceActive = true
        return true
    }

    public mutating func end() {
        isTouchSequenceActive = false
    }
}

public struct PackagedSubtitleSegmentVisualState: Equatable, Sendable {
    public let isHighlighted: Bool
    public let retainsSilenceFill: Bool
    public let usesRealSubtitleHighlightOutline: Bool

    public init(
        isHighlighted: Bool,
        retainsSilenceFill: Bool,
        usesRealSubtitleHighlightOutline: Bool
    ) {
        self.isHighlighted = isHighlighted
        self.retainsSilenceFill = retainsSilenceFill
        self.usesRealSubtitleHighlightOutline = usesRealSubtitleHighlightOutline
    }
}

/// UI-free color-role decision. Palette conversion remains in the app.
public enum PackagedSubtitleSegmentVisualPolicy {
    public static func resolve(
        isSilence: Bool,
        isPlayheadContained: Bool,
        isSelected: Bool,
        isEditing: Bool
    ) -> PackagedSubtitleSegmentVisualState {
        let highlighted = isPlayheadContained || isSelected || isEditing
        return .init(
            isHighlighted: highlighted,
            retainsSilenceFill: isSilence,
            usesRealSubtitleHighlightOutline: isSilence && highlighted
        )
    }
}
