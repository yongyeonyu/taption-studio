import CoreGraphics

/// `KAO1125A01`: where the kaomoji picker opens next to the floating subtitle
/// keyboard toolbar. The panel lives in the toolbar's never-key overlay window,
/// so it may cover the keyboard but must stay inside the safe bounds and never
/// cover the toolbar itself.
nonisolated enum KaomojiPickerPanelPlacementPolicy {
    static let preferredSize = CGSize(width: 420, height: 320)
    static let minimumSize = CGSize(width: 280, height: 200)
    static let gap: CGFloat = 8
    static let inset: CGFloat = 6

    /// Above the toolbar when it fits there, otherwise below, otherwise on the
    /// taller side shrunk to fit. Horizontally centred on the toolbar and
    /// clamped to the bounds. Nil when even the minimum size does not fit.
    static func frame(toolbar: CGRect, bounds: CGRect) -> CGRect? {
        let area = bounds.insetBy(dx: inset, dy: inset)
        guard !toolbar.isNull, !toolbar.isEmpty, !area.isNull,
              area.width >= minimumSize.width else { return nil }
        let width = min(preferredSize.width, area.width)
        let above = toolbar.minY - gap - area.minY
        let below = area.maxY - (toolbar.maxY + gap)
        let height: CGFloat
        let placeAbove: Bool
        if above >= preferredSize.height {
            (height, placeAbove) = (preferredSize.height, true)
        } else if below >= preferredSize.height {
            (height, placeAbove) = (preferredSize.height, false)
        } else {
            placeAbove = above >= below
            height = min(preferredSize.height, max(above, below))
        }
        guard height >= minimumSize.height else { return nil }
        let x = min(max(area.minX, toolbar.midX - width / 2), area.maxX - width)
        let y = placeAbove ? toolbar.minY - gap - height : toolbar.maxY + gap
        return CGRect(x: x, y: y, width: width, height: height)
    }
}
