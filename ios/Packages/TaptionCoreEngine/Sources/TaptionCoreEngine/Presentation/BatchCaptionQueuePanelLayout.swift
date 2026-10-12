import Foundation

/// Geometry uses measured transport chrome, including ancestor scaling/offsets.
/// It never changes the transport or the queue's processing state.
public struct PackagedBatchCaptionQueuePanelLayout: Equatable, Sendable {
    public let frame: CGRect
    public let collapsedHeight: CGFloat

    public static func resolve(
        container: CGRect,
        transportFrames: [CGRect],
        controlColumnWidth: CGFloat,
        prefersTrailing: Bool,
        isCollapsed: Bool,
        prefersWideRows: Bool = false,
        gap: CGFloat,
        minimumTouchHeight: CGFloat,
        controlColumnFrame: CGRect? = nil
    ) -> Self {
        guard Self.isValid(container), gap.isFinite, gap >= 0,
              controlColumnWidth.isFinite, minimumTouchHeight.isFinite, minimumTouchHeight > 0 else {
            return Self(frame: .zero, collapsedHeight: 0)
        }
        // Only bars near this container influence its height. Duplicate geometry
        // from nested overlays must not multiply free-region candidates.
        let validTransports = transportFrames.filter {
            Self.isValid($0) && $0.insetBy(dx: -gap, dy: -gap).intersects(container)
        }.reduce(into: [CGRect]()) { frames, frame in
            if !frames.contains(frame) { frames.append(frame) }
        }.sorted { lhs, rhs in
            if lhs.minX != rhs.minX { return lhs.minX < rhs.minX }
            if lhs.minY != rhs.minY { return lhs.minY < rhs.minY }
            if lhs.width != rhs.width { return lhs.width < rhs.width }
            return lhs.height < rhs.height
        }
        let nearest = validTransports.min {
            abs($0.midY - container.midY) < abs($1.midY - container.midY)
        }
        let collapsedHeight = min(
            max(0, container.height),
            nearest?.height ?? minimumTouchHeight
        )
        let measuredColumn = prefersWideRows ? controlColumnFrame.flatMap { frame -> CGRect? in
            Self.isValid(frame) && frame.insetBy(dx: -gap, dy: -gap).intersects(container)
                ? frame : nil
        } : nil
        let reservedWidth = measuredColumn == nil
            ? min(container.width, max(0, controlColumnWidth) + (controlColumnWidth > 0 ? gap : 0))
            : 0
        let domain = CGRect(
            x: container.minX + (prefersTrailing ? reservedWidth : 0),
            y: container.minY,
            width: max(0, container.width - reservedWidth),
            height: isCollapsed && !prefersWideRows ? collapsedHeight
                : max(0, container.height - (prefersWideRows ? gap : 0))
        )
        var regions = [domain]
        let obstacles = validTransports + (measuredColumn.map { [$0] } ?? [])
        for control in obstacles {
            let obstacle = control.insetBy(dx: -gap, dy: -gap)
            regions = regions.flatMap { region -> [CGRect] in
                let hit = region.intersection(obstacle)
                guard !hit.isNull, !hit.isEmpty else { return [region] }
                return [
                    CGRect(x: region.minX, y: region.minY, width: hit.minX - region.minX, height: region.height),
                    CGRect(x: hit.maxX, y: region.minY, width: region.maxX - hit.maxX, height: region.height),
                    CGRect(x: region.minX, y: region.minY, width: region.width, height: hit.minY - region.minY),
                    CGRect(x: region.minX, y: hit.maxY, width: region.width, height: region.maxY - hit.maxY)
                ].filter { $0.width > 0 && $0.height > 0 }
            }
            // Remove duplicate/contained rectangles after each subtraction.
            // These cannot win selection and cause combinatorial growth.
            var maximal: [CGRect] = []
            for region in regions {
                guard !maximal.contains(where: { $0.contains(region) }) else { continue }
                maximal.removeAll { region.contains($0) }
                maximal.append(region)
            }
            regions = maximal
        }
        let minimumWidth = max(minimumTouchHeight, min(160, domain.width))
        let usable = regions.filter { $0.width >= minimumWidth && $0.height >= collapsedHeight }
        let preferred = usable.filter {
            abs((prefersTrailing ? $0.maxX - domain.maxX : $0.minX - domain.minX)) < 1
                && abs($0.minY - domain.minY) < 1
                && abs($0.height - domain.height) < 1
        }
        let expandedHeight: CGFloat = 320
        // Keep three rows when enough vertical space exists. A wider but short
        // strip below the special column must not squeeze the expanded list.
        let fullHeightRegions = usable.filter { $0.height >= min(expandedHeight, domain.height) }
        let candidates = prefersWideRows && !isCollapsed && !fullHeightRegions.isEmpty
            ? fullHeightRegions
            : (prefersWideRows || preferred.isEmpty ? usable : preferred)
        // Portrait rows need room for filename, metadata and actions, rather
        // than stretching across all of the unused touch-widget surface.
        let maximumWidth: CGFloat = prefersWideRows ? min(domain.width, 740) : 480
        guard let region = candidates.max(by: {
            if prefersWideRows, $0.maxY != $1.maxY {
                return $0.maxY < $1.maxY
            }
            if prefersWideRows, $0.width != $1.width {
                return $0.width < $1.width
            }
            return min(maximumWidth, $0.width) * $0.height < min(maximumWidth, $1.width) * $1.height
        }) else {
            return Self(frame: .zero, collapsedHeight: collapsedHeight)
        }
        let horizontalInset = min(gap, max(0, (region.width - minimumWidth) / 2))
        let paddedRegion = region.insetBy(dx: horizontalInset, dy: 0)
        let width = min(maximumWidth, paddedRegion.width)
        let height = isCollapsed ? collapsedHeight
            : (prefersWideRows ? min(expandedHeight, region.height) : region.height)
        return Self(frame: CGRect(
            x: paddedRegion.midX - width / 2,
            y: prefersWideRows ? region.maxY - height : region.minY,
            width: width,
            height: height
        ), collapsedHeight: collapsedHeight)
    }

    private static func isValid(_ rect: CGRect) -> Bool {
        !rect.isNull && !rect.isInfinite && rect.minX.isFinite && rect.minY.isFinite
            && rect.maxX.isFinite && rect.maxY.isFinite && rect.width > 0 && rect.height > 0
    }

}
