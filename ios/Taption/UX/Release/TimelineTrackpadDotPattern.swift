import CoreGraphics
import Foundation

enum TimelineTrackpadDotPattern {
    static let dotDiameter: CGFloat = 2
    static let horizontalSpacing: CGFloat = 18
    static let verticalSpacing: CGFloat = 18
    static let edgeInset: CGFloat = 14
    static let staggerOffset: CGFloat = horizontalSpacing / 2

    static func defaultExcludedRects(for size: CGSize) -> [CGRect] {
        []
    }

    static func dotCenters(
        in size: CGSize,
        excludedRects: [CGRect] = [],
        dotEdgeInset: CGFloat = edgeInset
    ) -> [CGPoint] {
        let cacheKey = DotPatternCacheKey(
            size: size,
            excludedRects: excludedRects,
            dotEdgeInset: dotEdgeInset
        )
        if let cached = DotPatternCache.shared.centers(forKey: cacheKey) {
            return cached
        }

        let computed = uncachedDotCenters(
            in: size,
            excludedRects: excludedRects,
            dotEdgeInset: dotEdgeInset
        )
        DotPatternCache.shared.setCenters(computed, forKey: cacheKey)
        return computed
    }

    static func dotPath(
        in size: CGSize,
        excludedRects: [CGRect] = [],
        dotEdgeInset: CGFloat = edgeInset
    ) -> CGPath {
        let cacheKey = DotPatternCacheKey(
            size: size,
            excludedRects: excludedRects,
            dotEdgeInset: dotEdgeInset
        )
        if let cached = DotPatternCache.shared.path(forKey: cacheKey) {
            return cached
        }

        let centers = dotCenters(in: size, excludedRects: excludedRects, dotEdgeInset: dotEdgeInset)
        let radius = dotDiameter / 2
        let path = CGMutablePath()
        for center in centers {
            path.addEllipse(
                in: CGRect(
                    x: center.x - radius,
                    y: center.y - radius,
                    width: dotDiameter,
                    height: dotDiameter
                )
            )
        }
        let resolvedPath = path.copy() ?? CGMutablePath()
        DotPatternCache.shared.setPath(resolvedPath, forKey: cacheKey)
        return resolvedPath
    }

    private static func uncachedDotCenters(
        in size: CGSize,
        excludedRects: [CGRect] = [],
        dotEdgeInset: CGFloat = edgeInset
    ) -> [CGPoint] {
        let resolvedEdgeInset = max(0, dotEdgeInset)
        guard size.width > resolvedEdgeInset * 2, size.height > resolvedEdgeInset * 2 else {
            return []
        }

        let maxX = size.width - resolvedEdgeInset
        let maxY = size.height - resolvedEdgeInset
        let radius = dotDiameter / 2
        let expandedExclusions = excludedRects.map { $0.insetBy(dx: -radius, dy: -radius) }

        var centers: [CGPoint] = []
        var rowIndex = 0
        var y = resolvedEdgeInset

        while y <= maxY {
            let rowOffset = rowIndex.isMultiple(of: 2) ? 0 : staggerOffset
            var x = resolvedEdgeInset + rowOffset

            while x <= maxX {
                let center = CGPoint(x: x, y: y)
                if expandedExclusions.allSatisfy({ !$0.contains(center) }) {
                    centers.append(center)
                }
                x += horizontalSpacing
            }

            y += verticalSpacing
            rowIndex += 1
        }

        return centers
    }

}

private struct DotPatternCacheKey: Hashable {
    let width: Int
    let height: Int
    let dotEdgeInset: Int
    let excludedRects: [DotPatternRectKey]

    init(size: CGSize, excludedRects: [CGRect], dotEdgeInset: CGFloat) {
        width = Int(size.width.rounded())
        height = Int(size.height.rounded())
        self.dotEdgeInset = Int(max(0, dotEdgeInset).rounded())
        self.excludedRects = excludedRects.map { DotPatternRectKey(rect: $0) }
    }
}

private struct DotPatternRectKey: Hashable {
    let x: Int
    let y: Int
    let width: Int
    let height: Int

    init(rect: CGRect) {
        x = Int(rect.origin.x.rounded())
        y = Int(rect.origin.y.rounded())
        width = Int(rect.size.width.rounded())
        height = Int(rect.size.height.rounded())
    }
}

private struct DotPatternCacheEntry {
    var centers: [CGPoint]?
    var path: CGPath?
}

private final class DotPatternCache {
    static let shared = DotPatternCache()

    private let lock = NSLock()
    private var values: [DotPatternCacheKey: DotPatternCacheEntry] = [:]
    private var keyOrder: [DotPatternCacheKey] = []
    private let maxEntries = 24

    private init() {}

    func centers(forKey key: DotPatternCacheKey) -> [CGPoint]? {
        lock.lock()
        defer { lock.unlock() }
        return values[key]?.centers
    }

    func setCenters(_ centers: [CGPoint], forKey key: DotPatternCacheKey) {
        lock.lock()
        defer { lock.unlock() }
        var entry = values[key] ?? DotPatternCacheEntry()
        entry.centers = centers
        values[key] = entry
        touch(key: key)
    }

    func path(forKey key: DotPatternCacheKey) -> CGPath? {
        lock.lock()
        defer { lock.unlock() }
        return values[key]?.path
    }

    func setPath(_ path: CGPath, forKey key: DotPatternCacheKey) {
        lock.lock()
        defer { lock.unlock() }
        var entry = values[key] ?? DotPatternCacheEntry()
        entry.path = path
        values[key] = entry
        touch(key: key)
    }

    private func touch(key: DotPatternCacheKey) {
        if let index = keyOrder.firstIndex(of: key) {
            keyOrder.remove(at: index)
        }
        keyOrder.append(key)
        while keyOrder.count > maxEntries {
            let removed = keyOrder.removeFirst()
            values.removeValue(forKey: removed)
        }
    }
}
