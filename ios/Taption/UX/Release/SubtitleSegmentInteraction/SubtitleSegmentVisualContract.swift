import CoreGraphics
import Foundation

/// Single source of truth for subtitle-segment interaction chrome.
///
/// Do not duplicate these values in SwiftUI or retained-layer owners. The
/// architecture tests intentionally fail when the UX constants escape this
/// folder because drift between the two surfaces caused the 2026-08-01
/// diamond/preview regressions.
nonisolated enum SubtitleSegmentVisualContract {
    static let sourceGhostOpacity: Float = 0.30
    static let sourceGhostStrokeOpacity: CGFloat = 0.92
    static let dimmedSegmentOpacity: Float = 0.30
    static let sharpSegmentOpacity: Float = 1
    static let selectedDiamondOpacity: Float = 0.70
    static let selectedDiamondShadowOpacity: Double = 0.28
    static let mergeDiamondShadowOpacity: Double = 0.76
    static let segmentMoveShadowOpacity: Float = 0.58
    static let diamondGuideOpacity: CGFloat = 0.34
    static let normalSegmentZ: CGFloat = 0
    static let sourceGhostZ: CGFloat = 10
    static let selectedSegmentZ: CGFloat = 20
    static let movingSegmentZ: CGFloat = 40
    static let overwriteBoundaryZ: CGFloat = 50
    static let inactiveHandleZ: CGFloat = 55
    static let activeHandleZ: CGFloat = 60
    static let boundaryDashPattern: [CGFloat] = [4, 3]
    static let diamondGuideDashPattern: [CGFloat] = [2, 4]
    static let boundaryLayerDashPattern: [NSNumber] = boundaryDashPattern.map {
        NSNumber(value: Double($0))
    }
    static let diamondGuideLayerDashPattern: [NSNumber] =
        diamondGuideDashPattern.map {
            NSNumber(value: Double($0))
        }

    static func diamondPath(center: CGPoint, size: CGFloat) -> CGPath {
        let half = max(1, size) / 2
        let path = CGMutablePath()
        path.move(to: CGPoint(x: center.x, y: center.y - half))
        path.addLine(to: CGPoint(x: center.x + half, y: center.y))
        path.addLine(to: CGPoint(x: center.x, y: center.y + half))
        path.addLine(to: CGPoint(x: center.x - half, y: center.y))
        path.closeSubpath()
        path.move(to: CGPoint(x: center.x - 4, y: center.y))
        path.addLine(to: CGPoint(x: center.x + 4, y: center.y))
        return path
    }
}

/// One whole-subtitle move has exactly one live visual treatment across the
/// retained and SwiftUI lanes.  The moved subtitle and every subtitle affected
/// by that move replace their canonical pixels with the same black body, red
/// outline and white text until the gesture resolves.
nonisolated enum SubtitleWholeSegmentMoveVisualPolicy {
    static func replacementSegmentIDs(
        visualKind: SubtitleTimelineLivePresentationPacket.VisualKind,
        previewSegmentIDs: Set<UUID>,
        sharpSegmentIDs: Set<UUID>,
        dimmedSegmentIDs: Set<UUID>,
        affectedSegmentIDs: Set<UUID> = []
    ) -> Set<UUID> {
        guard visualKind.isWholeSegmentMove else { return [] }
        return previewSegmentIDs
            .union(sharpSegmentIDs)
            .union(dimmedSegmentIDs)
            .union(affectedSegmentIDs)
    }

    /// A reorder's visible replacement set must outlive an individual preview
    /// sample. A later cursor position can return an earlier crossed segment
    /// to its canonical geometry, but its canonical artwork must not reappear
    /// mid-drag beneath the still-live reorder presentation.
    static func accumulatedReplacementSegmentIDs(
        previousSegmentIDs: Set<UUID>,
        visualKind: SubtitleTimelineLivePresentationPacket.VisualKind,
        previewSegmentIDs: Set<UUID>,
        sharpSegmentIDs: Set<UUID>,
        dimmedSegmentIDs: Set<UUID>,
        affectedSegmentIDs: Set<UUID> = []
    ) -> Set<UUID> {
        guard visualKind.isWholeSegmentMove else { return [] }
        return previousSegmentIDs.union(
            replacementSegmentIDs(
                visualKind: visualKind,
                previewSegmentIDs: previewSegmentIDs,
                sharpSegmentIDs: sharpSegmentIDs,
                dimmedSegmentIDs: dimmedSegmentIDs,
                affectedSegmentIDs: affectedSegmentIDs
            )
        )
    }
}

/// Exactly one subtitle owns the pixels and hit chrome at an attached seam.
/// Selection wins ownership; otherwise the earlier subtitle owns the seam.
nonisolated enum SubtitleSharedSeamOwnershipPolicy {
    static func ownsStartSeam(
        segmentID: UUID,
        previousSegmentID: UUID?,
        selectedSegmentID: UUID?
    ) -> Bool {
        guard previousSegmentID != nil else { return true }
        return selectedSegmentID == segmentID
    }

    static func ownsEndSeam(
        segmentID: UUID,
        nextSegmentID: UUID?,
        selectedSegmentID: UUID?
    ) -> Bool {
        guard let nextSegmentID else { return true }
        return selectedSegmentID != nextSegmentID
    }
}
