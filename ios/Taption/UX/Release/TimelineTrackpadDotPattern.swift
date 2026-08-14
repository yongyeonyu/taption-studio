import CoreGraphics
import Foundation
import TaptionCoreEngine

enum TimelineTrackpadDotPattern {
    static let dotDiameter = TouchWidgetTrackpadDotPatternGeometry.dotDiameter
    static let horizontalSpacing =
        TouchWidgetTrackpadDotPatternGeometry.horizontalSpacing
    static let verticalSpacing =
        TouchWidgetTrackpadDotPatternGeometry.verticalSpacing
    static let edgeInset = TouchWidgetTrackpadDotPatternGeometry.edgeInset
    static let staggerOffset = TouchWidgetTrackpadDotPatternGeometry.staggerOffset

    static func defaultExcludedRects(for size: CGSize) -> [CGRect] {
        TouchWidgetTrackpadDotPatternGeometry.defaultExcludedRects(for: size)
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

        let computed = TouchWidgetTrackpadDotPatternGeometry.centers(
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
