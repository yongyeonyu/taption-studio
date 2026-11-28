import CoreGraphics
import Foundation

/// Owner (2026-11-27, KBF1127A01): "빨강색 박스 메뉴를 플로팅 위젯 메뉴로 만들고
/// 지금 위치에 자석 스냅 효과로 붙게 해주고 키보드 위를 포함해서 화면 안 배치를
/// 자유롭게 할 수 있게 해줘".
///
/// The software-keyboard editing toolbar keeps its shipped home frame (above the
/// playback transport). A saved placement moves it anywhere inside the overlay
/// bounds, which include the software keyboard. Within `snapDistance` of home it
/// docks again and follows home through layout changes. All frames use the
/// overlay window's coordinates.
public struct PackagedSubtitleKeyboardToolbarPlacement: Codable, Equatable, Sendable {
    /// Toolbar centre as a fraction of the overlay bounds, so a placement survives
    /// rotation and window resizing.
    public var unitCenterX: Double
    public var unitCenterY: Double

    public init(unitCenterX: Double, unitCenterY: Double) {
        self.unitCenterX = unitCenterX
        self.unitCenterY = unitCenterY
    }
}

public enum PackagedSubtitleKeyboardToolbarPlacementPolicy {
    /// Same magnet distance as the playback-widget reposition snap.
    public static let snapDistance: CGFloat = PackagedWidgetRepositionGesturePolicy.snapDistance
    /// Gap kept between the toolbar and the edge of the safe bounds.
    public static let edgeInset: CGFloat = 6

    /// Resting frame: home when docked, otherwise the saved centre kept on screen.
    public static func frame(
        home: CGRect,
        placement: PackagedSubtitleKeyboardToolbarPlacement?,
        bounds: CGRect
    ) -> CGRect {
        guard let placement, isUsable(bounds),
              placement.unitCenterX.isFinite, placement.unitCenterY.isFinite else { return home }
        let center = CGPoint(
            x: bounds.minX + CGFloat(placement.unitCenterX) * bounds.width,
            y: bounds.minY + CGFloat(placement.unitCenterY) * bounds.height
        )
        return clamped(
            CGRect(x: center.x - home.width / 2, y: center.y - home.height / 2,
                   width: home.width, height: home.height),
            in: bounds
        )
    }

    /// Live frame for one drag input: follows the finger, stays on screen and is
    /// pulled onto home once inside the magnet distance.
    public static func dragFrame(
        start: CGRect,
        translation: CGSize,
        home: CGRect,
        bounds: CGRect
    ) -> CGRect {
        let moved = clamped(start.offsetBy(dx: translation.width, dy: translation.height), in: bounds)
        return isDocked(moved, home: home) ? home : moved
    }

    /// Placement saved on release; `nil` means docked at home.
    public static func releasedPlacement(
        dropped: CGRect,
        home: CGRect,
        bounds: CGRect
    ) -> PackagedSubtitleKeyboardToolbarPlacement? {
        guard isUsable(bounds) else { return nil }
        let frame = clamped(dropped, in: bounds)
        guard !isDocked(frame, home: home) else { return nil }
        return PackagedSubtitleKeyboardToolbarPlacement(
            unitCenterX: Double((frame.midX - bounds.minX) / bounds.width),
            unitCenterY: Double((frame.midY - bounds.minY) / bounds.height)
        )
    }

    public static func isDocked(_ frame: CGRect, home: CGRect) -> Bool {
        hypot(frame.midX - home.midX, frame.midY - home.midY) <= snapDistance
    }

    /// Keeps `rect` inside `bounds` minus `edgeInset`; centres it on an axis that
    /// is too small to hold it.
    public static func clamped(_ rect: CGRect, in bounds: CGRect) -> CGRect {
        guard isUsable(bounds) else { return rect }
        let area = bounds.insetBy(dx: edgeInset, dy: edgeInset)
        func axis(_ origin: CGFloat, _ length: CGFloat, _ minValue: CGFloat, _ maxValue: CGFloat) -> CGFloat {
            guard maxValue - minValue >= length else { return (minValue + maxValue - length) / 2 }
            return min(max(origin, minValue), maxValue - length)
        }
        return CGRect(
            x: axis(rect.minX, rect.width, area.minX, area.maxX),
            y: axis(rect.minY, rect.height, area.minY, area.maxY),
            width: rect.width, height: rect.height
        )
    }

    private static func isUsable(_ bounds: CGRect) -> Bool {
        !bounds.isNull && !bounds.isInfinite && bounds.width > 0 && bounds.height > 0
    }
}
