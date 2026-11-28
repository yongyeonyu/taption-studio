import CoreGraphics
import TaptionCoreEngine

/// App seam for the software-keyboard toolbar placement (KBF1127A01,
/// REFACT1128 A5). The app owns the persisted value (same coding keys); all
/// geometry delegates to `TaptionCoreEngine`.
nonisolated struct SubtitleKeyboardToolbarPlacement: Codable, Equatable, Sendable {
    /// Toolbar centre as a fraction of the overlay bounds, so a placement survives
    /// rotation and window resizing.
    var unitCenterX: Double
    var unitCenterY: Double

    fileprivate var packageValue: TaptionCoreEngine.PackagedSubtitleKeyboardToolbarPlacement {
        .init(unitCenterX: unitCenterX, unitCenterY: unitCenterY)
    }
}

nonisolated enum SubtitleKeyboardToolbarPlacementPolicy {
    private typealias Package = TaptionCoreEngine.PackagedSubtitleKeyboardToolbarPlacementPolicy

    static let snapDistance: CGFloat = Package.snapDistance
    static let edgeInset: CGFloat = Package.edgeInset

    static func frame(
        home: CGRect,
        placement: SubtitleKeyboardToolbarPlacement?,
        bounds: CGRect
    ) -> CGRect {
        Package.frame(home: home, placement: placement?.packageValue, bounds: bounds)
    }

    static func dragFrame(
        start: CGRect,
        translation: CGSize,
        home: CGRect,
        bounds: CGRect
    ) -> CGRect {
        Package.dragFrame(start: start, translation: translation, home: home, bounds: bounds)
    }

    static func releasedPlacement(
        dropped: CGRect,
        home: CGRect,
        bounds: CGRect
    ) -> SubtitleKeyboardToolbarPlacement? {
        Package.releasedPlacement(dropped: dropped, home: home, bounds: bounds).map {
            SubtitleKeyboardToolbarPlacement(unitCenterX: $0.unitCenterX, unitCenterY: $0.unitCenterY)
        }
    }

    static func isDocked(_ frame: CGRect, home: CGRect) -> Bool {
        Package.isDocked(frame, home: home)
    }

    static func clamped(_ rect: CGRect, in bounds: CGRect) -> CGRect {
        Package.clamped(rect, in: bounds)
    }
}
