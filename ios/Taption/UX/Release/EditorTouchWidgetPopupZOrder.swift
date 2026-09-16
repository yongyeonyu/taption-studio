import CoreGraphics
import Foundation

/// Owner 2026-08-05: the voice panel must paint above the touch widget when it
/// rises from the bottom menu. The old context-help `?` badge participated in
/// this stack, but all such badges were retired on 2026-09-16; this contract now
/// describes only the two live layers.
nonisolated enum EditorTouchWidgetPopupZOrder {
    /// The trackpad's own drawing surface.
    static let trackpadSurface: Double = 0

    /// Any bottom-menu popup that rises into the touch-widget region.
    static let voicePanel: Double = 20

    /// True when `popup` paints in front of the trackpad surface.
    static func popupIsInFrontOfTrackpad(_ popup: Double) -> Bool {
        popup > trackpadSurface
    }
}
