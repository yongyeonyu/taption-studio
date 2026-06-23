import CoreGraphics
import Foundation
import UIKit

enum TimelineInputKind: String, Equatable {
    case touch
    case pencil
    case indirect
    case unknown
}

struct TimelineInputSample: Equatable {
    let kind: TimelineInputKind
    let location: CGPoint
    let timestamp: TimeInterval
    let coalescedLocations: [CGPoint]
    let predictedLocations: [CGPoint]

    var previewLocations: [CGPoint] {
        coalescedLocations.isEmpty ? [location] : coalescedLocations
    }

    var predictedPreviewLocations: [CGPoint] {
        predictedLocations
    }

    var commitLocation: CGPoint {
        location
    }
}

nonisolated enum TimelineInputHitTarget: Equatable {
    case none
    case segment(UUID)
    case boundaryHandle(UUID, SubtitleBoundaryEdge)
    case playhead
    case globalCanvas
}

nonisolated enum TimelineInputOverlayCaptureDecision: Equatable {
    case capture
    case passThrough
}

struct TimelineInputRouter {
    struct OnDemandPrimitiveSegmentIDs: Equatable {
        let boundaryControlSegmentIDs: Set<UUID>
        let chromeOverlaySegmentIDs: Set<UUID>
    }

    enum CoordinateSpace: String, Equatable {
        case viewport
        case content
    }

    let packet: TimelineRenderPacket

    func hitTest(
        _ point: CGPoint,
        coordinateSpace: CoordinateSpace = .viewport,
        segmentHeightPadding: CGFloat = 8,
        boundaryTolerance: CGFloat = 28,
        playheadTolerance: CGFloat = 26
    ) -> TimelineInputHitTarget {
        let viewportPoint = Self.viewportPoint(
            from: point,
            coordinateSpace: coordinateSpace,
            layout: packet.layout
        )
        if let boundaryTarget = boundaryHandleTarget(at: point, coordinateSpace: coordinateSpace) {
            return .boundaryHandle(boundaryTarget.segmentID, boundaryTarget.edge)
        }

        if abs(viewportPoint.x - packet.playhead.viewportX) <= playheadTolerance {
            return .playhead
        }

        let contentPoint = Self.contentPoint(
            from: point,
            coordinateSpace: coordinateSpace,
            layout: packet.layout
        )
        for segment in packet.segments.reversed() {
            let expandedRect = segment.rect.insetBy(dx: 0, dy: -segmentHeightPadding)
            guard expandedRect.contains(contentPoint) else { continue }
            if abs(contentPoint.x - segment.rect.minX) <= boundaryTolerance {
                return .boundaryHandle(segment.segmentID, .start)
            }
            if abs(contentPoint.x - segment.rect.maxX) <= boundaryTolerance {
                return .boundaryHandle(segment.segmentID, .end)
            }
            return .segment(segment.segmentID)
        }
        if packet.rectPrimitives.contains(where: {
            $0.role == .globalCanvasBackground && $0.rect.contains(contentPoint)
        }) {
            return .globalCanvas
        }
        return .none
    }

    func boundaryHandleTarget(
        at point: CGPoint,
        coordinateSpace: CoordinateSpace = .viewport
    ) -> TimelineBoundaryHandleInputTarget? {
        let contentPoint = Self.contentPoint(
            from: point,
            coordinateSpace: coordinateSpace,
            layout: packet.layout
        )
        let matchingTargets = packet.boundaryInputTargets.enumerated().filter { _, target in
            target.rect.contains(contentPoint)
        }
        return matchingTargets.min { lhs, rhs in
            let lhsCenter = CGPoint(x: lhs.element.rect.midX, y: lhs.element.rect.midY)
            let rhsCenter = CGPoint(x: rhs.element.rect.midX, y: rhs.element.rect.midY)
            let lhsDistance = Self.squaredDistance(from: contentPoint, to: lhsCenter)
            let rhsDistance = Self.squaredDistance(from: contentPoint, to: rhsCenter)
            if abs(lhsDistance - rhsDistance) > 1 {
                return lhsDistance < rhsDistance
            }
            if lhs.element.kind != rhs.element.kind {
                return lhs.element.kind == .diamond
            }
            return lhs.offset > rhs.offset
        }?.element
    }

    private static func squaredDistance(from point: CGPoint, to target: CGPoint) -> CGFloat {
        let dx = point.x - target.x
        let dy = point.y - target.y
        return dx * dx + dy * dy
    }

    static func viewportPoint(
        from point: CGPoint,
        coordinateSpace: CoordinateSpace,
        layout: TimelineViewportLayout
    ) -> CGPoint {
        switch coordinateSpace {
        case .viewport:
            return point
        case .content:
            return CGPoint(x: point.x + layout.contentOffsetX, y: point.y)
        }
    }

    static func contentPoint(
        from point: CGPoint,
        coordinateSpace: CoordinateSpace,
        layout: TimelineViewportLayout
    ) -> CGPoint {
        switch coordinateSpace {
        case .viewport:
            return CGPoint(x: point.x - layout.contentOffsetX, y: point.y)
        case .content:
            return point
        }
    }

    static func diagnosticFields(
        target: TimelineInputHitTarget,
        prefix: String = "target"
    ) -> [String: AutomationLogValue] {
        switch target {
        case .none:
            return ["\(prefix)_kind": .string("none")]
        case .playhead:
            return ["\(prefix)_kind": .string("playhead")]
        case .globalCanvas:
            return ["\(prefix)_kind": .string("global_canvas")]
        case .segment(let id):
            return [
                "\(prefix)_kind": .string("segment"),
                "\(prefix)_segment_id": .string(id.uuidString)
            ]
        case .boundaryHandle(let id, let edge):
            return [
                "\(prefix)_kind": .string("boundary_handle"),
                "\(prefix)_segment_id": .string(id.uuidString),
                "\(prefix)_edge": .string(edge.rawValue)
            ]
        }
    }

    static func overlayCaptureDecision(
        for target: TimelineInputHitTarget,
        interactionMode: TimelineInteractionMode,
        hasBoundaryInputTarget: Bool = true
    ) -> TimelineInputOverlayCaptureDecision {
        switch (target, interactionMode) {
        case (.playhead, _):
            return .capture
        case (.boundaryHandle, _):
            return hasBoundaryInputTarget ? .capture : .passThrough
        case (.globalCanvas, _):
            return .capture
        case (.segment, .normal),
             (.segment, .subtitleEditing),
             (.none, _):
            return .passThrough
        }
    }

    static func inputKind(for touch: UITouch) -> TimelineInputKind {
        switch touch.type {
        case .direct:
            return .touch
        case .pencil:
            return .pencil
        case .indirect, .indirectPointer:
            return .indirect
        @unknown default:
            return .unknown
        }
    }

    static func sample(
        from touch: UITouch,
        event: UIEvent?,
        in view: UIView
    ) -> TimelineInputSample {
        let coalescedLocations = (event?.coalescedTouches(for: touch) ?? [])
            .map { $0.location(in: view) }
        let predictedLocations = (event?.predictedTouches(for: touch) ?? [])
            .map { $0.location(in: view) }
        return TimelineInputSample(
            kind: inputKind(for: touch),
            location: touch.location(in: view),
            timestamp: touch.timestamp,
            coalescedLocations: coalescedLocations,
            predictedLocations: predictedLocations
        )
    }

    static func onDemandBoundaryControlSegmentIDs(
        visibleSegmentIDs: [UUID],
        pinnedSegmentIDs: Set<UUID>
    ) -> Set<UUID> {
        guard !visibleSegmentIDs.isEmpty else { return [] }
        guard !pinnedSegmentIDs.isEmpty else { return [] }

        let visibleIDSet = Set(visibleSegmentIDs)
        var result = pinnedSegmentIDs.intersection(visibleIDSet)
        for (index, id) in visibleSegmentIDs.enumerated() where pinnedSegmentIDs.contains(id) {
            if index > visibleSegmentIDs.startIndex {
                result.insert(visibleSegmentIDs[index - 1])
            }
            let nextIndex = index + 1
            if visibleSegmentIDs.indices.contains(nextIndex) {
                result.insert(visibleSegmentIDs[nextIndex])
            }
        }
        return result
    }

    static func onDemandChromeOverlaySegmentIDs(
        pinnedSegmentIDs: Set<UUID>,
        overlappingSegmentIDs: Set<UUID>,
        restoredLastEditedSubtitleID: UUID?
    ) -> Set<UUID> {
        var result = pinnedSegmentIDs.union(overlappingSegmentIDs)
        if let restoredLastEditedSubtitleID {
            result.insert(restoredLastEditedSubtitleID)
        }
        return result
    }

    static func onDemandPrimitiveSegmentIDs(
        visibleSegmentIDs: [UUID],
        orderedSegments: [SubtitleSegment],
        pinnedSegmentIDs: Set<UUID>,
        overlappingSegmentIDs: Set<UUID>,
        restoredLastEditedSubtitleID: UUID?
    ) -> OnDemandPrimitiveSegmentIDs {
        let expandedPinnedSegmentIDs = pinnedSegmentIDs.union(
            gapAdjacentBoundaryControlSegmentIDs(
                orderedSegments: orderedSegments,
                pinnedSegmentIDs: pinnedSegmentIDs
            )
        )
        return OnDemandPrimitiveSegmentIDs(
            boundaryControlSegmentIDs: onDemandBoundaryControlSegmentIDs(
                visibleSegmentIDs: visibleSegmentIDs,
                pinnedSegmentIDs: expandedPinnedSegmentIDs
            ),
            chromeOverlaySegmentIDs: onDemandChromeOverlaySegmentIDs(
                pinnedSegmentIDs: expandedPinnedSegmentIDs,
                overlappingSegmentIDs: overlappingSegmentIDs,
                restoredLastEditedSubtitleID: restoredLastEditedSubtitleID
            )
        )
    }

    static func gapAdjacentBoundaryControlSegmentIDs(
        orderedSegments: [SubtitleSegment],
        pinnedSegmentIDs: Set<UUID>
    ) -> Set<UUID> {
        guard !orderedSegments.isEmpty, !pinnedSegmentIDs.isEmpty else { return [] }
        var result: Set<UUID> = []
        for index in orderedSegments.indices {
            let segment = orderedSegments[index]
            guard segment.isGap, pinnedSegmentIDs.contains(segment.id) else { continue }
            if let previous = orderedSegments[..<index].last(where: { !$0.isGap }) {
                result.insert(previous.id)
            }
            let nextIndex = orderedSegments.index(after: index)
            if nextIndex < orderedSegments.endIndex,
               let next = orderedSegments[nextIndex...].first(where: { !$0.isGap }) {
                result.insert(next.id)
            }
        }
        return result
    }
}
