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
}

nonisolated enum TimelineInputHitTarget: Equatable {
    case none
    case segment(UUID)
    case boundaryHandle(UUID, SubtitleBoundaryEdge)
    case playhead
    case globalCanvas
}

struct TimelineInputRouter {
    let packet: TimelineRenderPacket

    func hitTest(
        _ point: CGPoint,
        segmentHeightPadding: CGFloat = 8,
        boundaryTolerance: CGFloat = 28,
        playheadTolerance: CGFloat = 26
    ) -> TimelineInputHitTarget {
        if abs(point.x - packet.playhead.viewportX) <= playheadTolerance {
            return .playhead
        }

        let contentPoint = CGPoint(x: point.x - packet.layout.contentOffsetX, y: point.y)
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
        return .none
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

        var result = pinnedSegmentIDs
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
}
