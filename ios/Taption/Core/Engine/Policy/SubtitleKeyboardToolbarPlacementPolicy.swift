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

    /// The part of `bounds` above the software keyboard. iPadOS draws the
    /// keyboard over every app window, so anything below its top edge is
    /// invisible and takes no touches. An edge outside the bounds cuts nothing.
    static func movableBounds(_ bounds: CGRect, keyboardTop: CGFloat) -> CGRect {
        guard keyboardTop > bounds.minY, keyboardTop < bounds.maxY else { return bounds }
        return CGRect(x: bounds.minX, y: bounds.minY,
                      width: bounds.width, height: keyboardTop - bounds.minY)
    }

    /// A saved placement keeps its meaning against the full `bounds`; only the
    /// shown frame is held above the keyboard.
    static func frame(
        home: CGRect,
        placement: SubtitleKeyboardToolbarPlacement?,
        bounds: CGRect,
        keyboardTop: CGFloat = .infinity
    ) -> CGRect {
        let resting = Package.frame(home: home, placement: placement?.packageValue, bounds: bounds)
        guard placement != nil else { return resting }
        return clamped(resting, in: movableBounds(bounds, keyboardTop: keyboardTop))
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
