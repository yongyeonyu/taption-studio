import CoreGraphics
import Foundation

/// A short, still touch on the ruler adds a marker or opens the one under it;
/// anything longer or further stays a scrub.
nonisolated enum TimelineRulerMarkerTapPolicy {
    static let maximumDuration: TimeInterval = 0.45
    static let maximumMovement: CGFloat = 8
    static let markerHitRadius: CGFloat = 22

    enum Action: Equatable {
        case add(frame: Int)
        case edit(TimelineMarker)
    }

    static func isTap(maximumObservedMovement: CGFloat, elapsed: TimeInterval) -> Bool {
        maximumObservedMovement <= maximumMovement && elapsed < maximumDuration
    }

    /// The playhead stays at one screen X, so the touched frame is the anchor
    /// frame plus the distance from it. Nil outside the media.
    static func frame(
        touchX: CGFloat,
        playheadScreenX: CGFloat,
        anchorFrame: Int,
        contentWidth: CGFloat,
        totalFrames: Int
    ) -> Int? {
        let frame = anchorFrame + FixedCenterPlayheadScrollPolicy.scrubFrameDelta(
            dragPointsX: playheadScreenX - touchX,
            contentWidth: contentWidth,
            totalFrames: totalFrames
        )
        return (0...max(1, totalFrames)).contains(frame) ? frame : nil
    }

    static func action(
        frame: Int,
        markers: [TimelineMarker],
        contentWidth: CGFloat,
        totalFrames: Int
    ) -> Action {
        let pointsPerFrame = contentWidth / CGFloat(max(1, totalFrames))
        let nearest = markers.min { abs($0.frame - frame) < abs($1.frame - frame) }
        if let nearest,
           CGFloat(abs(nearest.frame - frame)) * pointsPerFrame <= markerHitRadius {
            return .edit(nearest)
        }
        return .add(frame: frame)
    }

    /// A still touch held past `maximumDuration` deletes the marker under it
    /// (Help and the ruler hint: "hold a marker to delete it"). Empty ruler: nil.
    static func holdTarget(
        frame: Int,
        markers: [TimelineMarker],
        contentWidth: CGFloat,
        totalFrames: Int
    ) -> TimelineMarker? {
        guard case .edit(let marker) = action(
            frame: frame, markers: markers,
            contentWidth: contentWidth, totalFrames: totalFrames
        ) else { return nil }
        return marker
    }
}
