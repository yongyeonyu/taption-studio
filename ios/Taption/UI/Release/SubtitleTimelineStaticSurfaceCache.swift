import SwiftUI
import Combine
import UIKit

struct SubtitleTimelineStaticTextRasterResolution: Equatable {
    let tiles: [SegmentTimelineStaticTextRasterTile]
    let lookupCount: Int
    let hitCount: Int
    let missCount: Int
    let fallbackRenderCount: Int
    let evictionCount: Int
    let stabilityKey: String
}

struct SegmentTimelineStaticTextCompositedSurface: Identifiable, Equatable {
    let id: String
    let rect: CGRect
    let cgImage: CGImage
    let scale: CGFloat
    let cacheKey: String

    static func == (
        lhs: SegmentTimelineStaticTextCompositedSurface,
        rhs: SegmentTimelineStaticTextCompositedSurface
    ) -> Bool {
        lhs.id == rhs.id &&
            lhs.rect == rhs.rect &&
            lhs.scale == rhs.scale &&
            lhs.cacheKey == rhs.cacheKey
    }
}

struct SubtitleTimelineStaticTextSurfaceResolution: Equatable {
    let surfaces: [SegmentTimelineStaticTextCompositedSurface]
    let sourceTileCount: Int
    let lookupCount: Int
    let hitCount: Int
    let missCount: Int
    let rebuildCount: Int
    let fallbackRenderCount: Int
    let evictionCount: Int
    let stabilityKey: String
}

struct SubtitleTimelineStaticFillSurfaceResolution: Equatable {
    let surfaces: [SegmentTimelineStaticFillSurface]
    let sourcePrimitiveCount: Int
    let lookupCount: Int
    let hitCount: Int
    let missCount: Int
    let rebuildCount: Int
    let fallbackRenderCount: Int
    let evictionCount: Int
    let stabilityKey: String
}

/// IMPORTANT!! Single owner-selectable knob for retained subtitle text
/// raster residency.
///
/// Explicit test/debug overrides remain `0`. Production owners with no
/// override read their disjoint live byte share from the adaptive governor.
///
/// Raising a budget keeps that many bytes of *inactive* entries resident,
/// most-recently-used first. Nothing else has to move: change one literal.
/// Both budgets are hard byte caps, so worst-case memory is
/// `resident active bytes + budget`.
nonisolated enum SubtitleTimelineStaticRasterRetentionPolicy {
    /// Inactive bytes kept by `SubtitleTimelineStaticTextRasterCache`.
    /// `0` = explicit deterministic no-slack override.
    static let inactiveTileByteBudget: Int = 0

    /// Inactive bytes kept by `SubtitleTimelineStaticTextSurfaceCache`
    /// (the composited c119 pages). `0` = explicit no-slack override.
    static let inactivePageByteBudget: Int = 0
}

@MainActor
final class SubtitleTimelineStaticTextRasterCache: ObservableObject {
    private struct CacheKey: Hashable {
        let segmentID: UUID
        let displayLines: [String]
        let pixelWidth: Int
        let pixelHeight: Int
        let edgeInsetPixels: Int
        let fontSizeMillis: Int
        let displayScaleMillis: Int
        let textColorSignature: String
        let hasUnsavedTextChange: Bool
        let hasRecognizedVoiceInputText: Bool

        var diagnosticsID: String {
            [
                segmentID.uuidString,
                "\(pixelWidth)x\(pixelHeight)",
                "\(edgeInsetPixels)",
                "\(fontSizeMillis)",
                "\(displayScaleMillis)",
                textColorSignature,
                hasUnsavedTextChange ? "unsaved" : "clean",
                hasRecognizedVoiceInputText ? "voice" : "manual",
                displayLines.joined(separator: "\\n")
            ].joined(separator: ":")
        }
    }

    private struct CachedTile {
        let cgImage: CGImage
        let cacheKey: String
        let byteCount: Int
        var lastUseTick: UInt64
    }

    /// Survives the mode-transition host swap so a newly mounted lane adopts
    /// the outgoing raster instead of paying a `first_render` pass. Bounded by
    /// the same adaptive byte policy as the per-instance cache.
    private static let carryOver = SubtitleTimelineStaticSurfaceCarryOverStore<
        CacheKey, CachedTile
    >()

    private var cache: [CacheKey: CachedTile] = [:]
    private let inactiveByteBudgetOverride: Int?
    private var useTick: UInt64 = 0
    /// Adoption is limited to the first pass of a freshly mounted host, so pan,
    /// zoom and eviction behaviour after that is byte-identical to before.
    private var hasCompletedFirstResolvePass = false
    /// Bytes currently held by this cache (active + retained inactive).
    /// Measurement input only; not part of any render decision.
    private(set) var residentByteCount = 0
    /// Tiles this instance adopted from the shared carry-over store instead of
    /// rasterising. Measurement input only.
    private(set) var carryOverAdoptionCount = 0

    init(
        inactiveByteBudget: Int? = nil
    ) {
        inactiveByteBudgetOverride = inactiveByteBudget.map { max(0, $0) }
    }

    private var inactiveByteBudget: Int {
        inactiveByteBudgetOverride
            ?? AdaptiveCacheByteAllocationPolicy.currentByteLimit(
                for: .rasterTextTiles
            )
    }

    /// The carry-over never exceeds what this instance is already allowed to
    /// hold as inactive bytes, so the adaptive limits stay authoritative.
    private var carryOverByteBudget: Int {
        SubtitleTimelineStaticSurfaceCarryOverPolicy.carryOverByteBudget(
            roleByteLimit: inactiveByteBudget
        )
    }

    func resolveTiles(
        primitives: [SegmentTimelineStaticTextPrimitive],
        fontSize: CGFloat,
        displayScale: CGFloat,
        primaryTextColor: Color,
        warningTextColor: Color,
        recognizedVoiceTextColor: Color
    ) -> SubtitleTimelineStaticTextRasterResolution {
        let scale = max(1, displayScale)
        let inactiveByteBudget = self.inactiveByteBudget
        var activeKeys = Set<CacheKey>()
        activeKeys.reserveCapacity(primitives.count)
        var tiles: [SegmentTimelineStaticTextRasterTile] = []
        tiles.reserveCapacity(primitives.count)
        var lookupCount = 0
        var hitCount = 0
        var missCount = 0
        var fallbackRenderCount = 0
        useTick &+= 1
        let tick = useTick

        for sourcePrimitive in primitives {
            // 668: bake and place every tile on the device pixel grid the
            // block fills already use. An unaligned tile rect is resampled
            // twice (page composite, then screen draw) and the glyph stems
            // smear into their neighbouring pixel column.
            let primitive = Self.pixelAligned(
                sourcePrimitive,
                displayScale: scale
            )
            let textColor = resolvedTextUIColor(
                primitive: primitive,
                primaryTextColor: primaryTextColor,
                warningTextColor: warningTextColor,
                recognizedVoiceTextColor: recognizedVoiceTextColor
            )
            let key = cacheKey(
                for: primitive,
                fontSize: fontSize,
                displayScale: scale,
                textColor: textColor
            )
            activeKeys.insert(key)
            lookupCount += 1
            let cachedTile: CachedTile
            if let cached = cache[key] {
                NLEReactiveBodyInstrumentationPolicy.logCacheBuild(
                    cache: PerfSignpost.Cache.staticTextRaster.rawValue,
                    hit: true
                )
                hitCount += 1
                cachedTile = cached
                if inactiveByteBudget > 0 {
                    cache[key]?.lastUseTick = tick
                }
            } else if let carried = Self.carryOver.value(
                for: key,
                isFirstResolvePass: !hasCompletedFirstResolvePass,
                byteBudget: carryOverByteBudget
            ) {
                // A mode transition mounts a new lane instance with an empty
                // cache. The carried tile belongs to this exact key, so the
                // incoming host adopts it instead of re-rasterising the page.
                NLEReactiveBodyInstrumentationPolicy.logCacheBuild(
                    cache: PerfSignpost.Cache.staticTextRaster.rawValue,
                    hit: true
                )
                hitCount += 1
                cachedTile = CachedTile(
                    cgImage: carried.cgImage,
                    cacheKey: carried.cacheKey,
                    byteCount: carried.byteCount,
                    lastUseTick: tick
                )
                cache[key] = cachedTile
                residentByteCount += cachedTile.byteCount
                carryOverAdoptionCount += 1
            } else if let rendered = renderTile(
                primitive: primitive,
                fontSize: fontSize,
                displayScale: scale,
                textColor: textColor
            ) {
                NLEReactiveBodyInstrumentationPolicy.logCacheBuild(
                    cache: PerfSignpost.Cache.staticTextRaster.rawValue,
                    hit: false
                )
                missCount += 1
                cachedTile = CachedTile(
                    cgImage: rendered,
                    cacheKey: key.diagnosticsID,
                    byteCount: Self.byteCount(of: rendered),
                    lastUseTick: tick
                )
                cache[key] = cachedTile
                residentByteCount += cachedTile.byteCount
                Self.carryOver.store(
                    cachedTile,
                    byteCount: cachedTile.byteCount,
                    for: key,
                    byteBudget: carryOverByteBudget
                )
            } else {
                NLEReactiveBodyInstrumentationPolicy.logCacheBuild(
                    cache: PerfSignpost.Cache.staticTextRaster.rawValue,
                    hit: false
                )
                missCount += 1
                fallbackRenderCount += 1
                continue
            }

            tiles.append(SegmentTimelineStaticTextRasterTile(
                id: primitive.id,
                rect: primitive.rect,
                cgImage: cachedTile.cgImage,
                scale: scale,
                cacheKey: cachedTile.cacheKey
            ))
        }

        let evictionCount = retainOnly(activeKeys)
        hasCompletedFirstResolvePass = true
        return SubtitleTimelineStaticTextRasterResolution(
            tiles: tiles,
            lookupCount: lookupCount,
            hitCount: hitCount,
            missCount: missCount,
            fallbackRenderCount: fallbackRenderCount,
            evictionCount: evictionCount,
            stabilityKey: stabilityKey(for: activeKeys)
        )
    }

    /// Snaps a text primitive's rect onto the shared static-artwork pixel
    /// grid. `displayLines` are resolved upstream at settled cadence and are
    /// deliberately not re-wrapped here: the rect moves by at most half a
    /// device pixel, which cannot change a line break.
    static func pixelAligned(
        _ primitive: SegmentTimelineStaticTextPrimitive,
        displayScale: CGFloat
    ) -> SegmentTimelineStaticTextPrimitive {
        let alignedRect = SegmentTimelineStaticTextRectPolicy.pixelAlignedRect(
            primitive.rect,
            displayScale: displayScale
        )
        guard alignedRect != primitive.rect else { return primitive }
        return SegmentTimelineStaticTextPrimitive(
            id: primitive.id,
            rect: alignedRect,
            displayLines: primitive.displayLines,
            hasUnsavedTextChange: primitive.hasUnsavedTextChange,
            hasRecognizedVoiceInputText: primitive.hasRecognizedVoiceInputText,
            edgeInset: primitive.edgeInset
        )
    }

    private func resolvedTextUIColor(
        primitive: SegmentTimelineStaticTextPrimitive,
        primaryTextColor: Color,
        warningTextColor: Color,
        recognizedVoiceTextColor: Color
    ) -> UIColor {
        let color = primitive.hasUnsavedTextChange
            ? (primitive.hasRecognizedVoiceInputText ? recognizedVoiceTextColor : warningTextColor)
            : primaryTextColor
        return UIColor(color).resolvedColor(with: UITraitCollection.current)
    }

    private func cacheKey(
        for primitive: SegmentTimelineStaticTextPrimitive,
        fontSize: CGFloat,
        displayScale: CGFloat,
        textColor: UIColor
    ) -> CacheKey {
        CacheKey(
            segmentID: primitive.id,
            displayLines: primitive.displayLines,
            pixelWidth: max(1, Int((primitive.rect.width * displayScale).rounded(.up))),
            pixelHeight: max(1, Int((primitive.rect.height * displayScale).rounded(.up))),
            edgeInsetPixels: max(0, Int((primitive.edgeInset * displayScale).rounded(.up))),
            fontSizeMillis: max(1, Int((fontSize * 1_000).rounded())),
            displayScaleMillis: max(1, Int((displayScale * 1_000).rounded())),
            textColorSignature: textColor.rgbaDiagnosticsSignature,
            hasUnsavedTextChange: primitive.hasUnsavedTextChange,
            hasRecognizedVoiceInputText: primitive.hasRecognizedVoiceInputText
        )
    }

    private func renderTile(
        primitive: SegmentTimelineStaticTextPrimitive,
        fontSize: CGFloat,
        displayScale: CGFloat,
        textColor: UIColor
    ) -> CGImage? {
        let size = SegmentTimelineStaticRasterBakeSize.exactPixelSize(
            for: CGSize(
                width: max(1, primitive.rect.width),
                height: max(1, primitive.rect.height)
            ),
            displayScale: displayScale
        )
        let format = UIGraphicsImageRendererFormat()
        format.scale = max(1, displayScale)
        format.opaque = false
        let renderer = UIGraphicsImageRenderer(size: size, format: format)
        let image = renderer.image { _ in
            let paragraphStyle = NSMutableParagraphStyle()
            paragraphStyle.alignment = .left
            paragraphStyle.lineBreakMode = .byClipping
            let font = UIFont.systemFont(ofSize: fontSize, weight: .medium)
            let attributes: [NSAttributedString.Key: Any] = [
                .font: font,
                .foregroundColor: textColor,
                .paragraphStyle: paragraphStyle
            ]
            // Shared with the SwiftUI surface that covers this raster while a
            // segment owns the edit session. If these drift, selecting a
            // segment makes its text jump.
            let topInset = SegmentTimelineStaticTextGeometry.topInset
            let lineAdvance = SegmentTimelineStaticTextGeometry
                .lineAdvance(fontSize: fontSize)
            let maxTextWidth = max(1, size.width - primitive.edgeInset * 2)
            let maxY = size.height - topInset
            for (index, line) in primitive.displayLines.enumerated() {
                let y = SegmentTimelineStaticTextGeometry.lineTopY(
                    index: index,
                    fontSize: fontSize
                )
                guard y <= maxY else { break }
                let rect = CGRect(
                    x: primitive.edgeInset,
                    y: y,
                    width: maxTextWidth,
                    height: lineAdvance
                )
                (line.isEmpty ? " " : line).draw(
                    with: rect,
                    options: [.usesLineFragmentOrigin, .truncatesLastVisibleLine],
                    attributes: attributes,
                    context: nil
                )
            }
        }
        return image.cgImage
    }

    private func retainOnly(_ activeKeys: Set<CacheKey>) -> Int {
        let previousCount = cache.count
        guard inactiveByteBudget > 0 else {
            var removedBytes = 0
            cache = cache.filter { key, tile in
                guard activeKeys.contains(key) else {
                    removedBytes += tile.byteCount
                    return false
                }
                return true
            }
            residentByteCount = max(0, residentByteCount - removedBytes)
            return max(0, previousCount - cache.count)
        }

        // Budgeted LRU: active keys are never dropped; inactive keys survive
        // most-recently-used first until the byte budget is spent.
        var inactive: [(key: CacheKey, tick: UInt64, bytes: Int)] = []
        for (key, tile) in cache where !activeKeys.contains(key) {
            inactive.append((key, tile.lastUseTick, tile.byteCount))
        }
        guard !inactive.isEmpty else { return 0 }
        inactive.sort { $0.tick > $1.tick }
        var retainedInactiveBytes = 0
        var removedBytes = 0
        for entry in inactive {
            if retainedInactiveBytes + entry.bytes <= inactiveByteBudget {
                retainedInactiveBytes += entry.bytes
            } else {
                cache.removeValue(forKey: entry.key)
                removedBytes += entry.bytes
            }
        }
        residentByteCount = max(0, residentByteCount - removedBytes)
        return max(0, previousCount - cache.count)
    }

    private static func byteCount(of image: CGImage) -> Int {
        image.bytesPerRow * image.height
    }

    private func stabilityKey(for keys: Set<CacheKey>) -> String {
        guard !keys.isEmpty else { return "idle" }
        let orderedIDs = keys
            .map(\.diagnosticsID)
            .sorted()
        let first = orderedIDs.first?.prefix(16) ?? "none"
        let last = orderedIDs.last?.prefix(16) ?? "none"
        return "\(orderedIDs.count):\(first):\(last)"
    }
}

@MainActor
final class SubtitleTimelineStaticTextSurfaceCache: ObservableObject {
    private static let maxSurfacePhysicalPixelWidth = 12_288

    private struct CacheKey: Hashable {
        let pageIndex: Int
        let pixelMinX: Int
        let pixelMinY: Int
        let pixelWidth: Int
        let pixelHeight: Int
        let displayScaleMillis: Int
        let tileKeys: [String]

        var diagnosticsID: String {
            let first = tileKeys.first?.prefix(16) ?? "none"
            let last = tileKeys.last?.prefix(16) ?? "none"
            return [
                "\(pageIndex)",
                "\(pixelMinX),\(pixelMinY)",
                "\(pixelWidth)x\(pixelHeight)",
                "\(displayScaleMillis)",
                "\(tileKeys.count)",
                String(first),
                String(last)
            ].joined(separator: ":")
        }
    }

    private struct CachedSurface {
        let surface: SegmentTimelineStaticTextCompositedSurface
        let byteCount: Int
        var lastUseTick: UInt64
    }

    /// Composited pages survive the mode-transition host swap for the same
    /// reason the tiles do: their key already pins geometry, scale and content.
    private static let carryOver = SubtitleTimelineStaticSurfaceCarryOverStore<
        CacheKey, CachedSurface
    >()

    private var cache: [CacheKey: CachedSurface] = [:]
    private let inactiveByteBudgetOverride: Int?
    private var useTick: UInt64 = 0
    /// See the tile cache: adoption is confined to the post-host-swap mount.
    private var hasCompletedFirstResolvePass = false
    /// Bytes currently held by this cache (active + retained inactive).
    /// Measurement input only; not part of any render decision.
    private(set) var residentByteCount = 0
    /// Pages adopted from the shared carry-over store instead of composited.
    private(set) var carryOverAdoptionCount = 0

    init(
        inactiveByteBudget: Int? = nil
    ) {
        inactiveByteBudgetOverride = inactiveByteBudget.map { max(0, $0) }
    }

    private var inactiveByteBudget: Int {
        inactiveByteBudgetOverride
            ?? AdaptiveCacheByteAllocationPolicy.currentByteLimit(
                for: .rasterTextPages
            )
    }

    /// Bounded by this instance's own inactive allowance, like the tile cache.
    private var carryOverByteBudget: Int {
        SubtitleTimelineStaticSurfaceCarryOverPolicy.carryOverByteBudget(
            roleByteLimit: inactiveByteBudget
        )
    }

    func resolveSurfaces(
        tiles: [SegmentTimelineStaticTextRasterTile],
        displayScale: CGFloat
    ) -> SubtitleTimelineStaticTextSurfaceResolution {
        guard !tiles.isEmpty else {
            cache.removeAll(keepingCapacity: true)
            residentByteCount = 0
            return SubtitleTimelineStaticTextSurfaceResolution(
                surfaces: [],
                sourceTileCount: 0,
                lookupCount: 0,
                hitCount: 0,
                missCount: 0,
                rebuildCount: 0,
                fallbackRenderCount: 0,
                evictionCount: 0,
                stabilityKey: "idle"
            )
        }

        let scale = max(1, displayScale)
        let inactiveByteBudget = self.inactiveByteBudget
        let pageWidth = max(
            1,
            CGFloat(Self.maxSurfacePhysicalPixelWidth) / scale
        )
        let pages = Dictionary(grouping: tiles) { tile in
            Int(floor(max(0, tile.rect.midX) / pageWidth))
        }
        var activeKeys = Set<CacheKey>()
        activeKeys.reserveCapacity(pages.count)
        var surfaces: [SegmentTimelineStaticTextCompositedSurface] = []
        surfaces.reserveCapacity(pages.count)
        var lookupCount = 0
        var hitCount = 0
        var missCount = 0
        var rebuildCount = 0
        var fallbackRenderCount = 0
        useTick &+= 1
        let tick = useTick

        for pageIndex in pages.keys.sorted() {
            let pageTiles = (pages[pageIndex] ?? []).sorted { lhs, rhs in
                if lhs.rect.minX == rhs.rect.minX {
                    return lhs.rect.minY < rhs.rect.minY
                }
                return lhs.rect.minX < rhs.rect.minX
            }
            guard let bounds = Self.unionRect(
                for: pageTiles,
                displayScale: scale
            ) else { continue }
            let key = cacheKey(
                pageIndex: pageIndex,
                bounds: bounds,
                tiles: pageTiles,
                displayScale: scale
            )
            activeKeys.insert(key)
            lookupCount += 1

            if let cached = cache[key] {
                NLEReactiveBodyInstrumentationPolicy.logCacheBuild(
                    cache: PerfSignpost.Cache.staticTextSurface.rawValue,
                    hit: true
                )
                hitCount += 1
                if inactiveByteBudget > 0 {
                    cache[key]?.lastUseTick = tick
                }
                surfaces.append(cached.surface)
                continue
            }
            if let carried = Self.carryOver.value(
                for: key,
                isFirstResolvePass: !hasCompletedFirstResolvePass,
                byteBudget: carryOverByteBudget
            ) {
                NLEReactiveBodyInstrumentationPolicy.logCacheBuild(
                    cache: PerfSignpost.Cache.staticTextSurface.rawValue,
                    hit: true
                )
                hitCount += 1
                carryOverAdoptionCount += 1
                let adopted = CachedSurface(
                    surface: carried.surface,
                    byteCount: carried.byteCount,
                    lastUseTick: tick
                )
                cache[key] = adopted
                residentByteCount += adopted.byteCount
                surfaces.append(adopted.surface)
                continue
            }
            guard let surface = renderSurface(
                pageIndex: pageIndex,
                bounds: bounds,
                tiles: pageTiles,
                displayScale: scale,
                cacheKey: key.diagnosticsID
            ) else {
                NLEReactiveBodyInstrumentationPolicy.logCacheBuild(
                    cache: PerfSignpost.Cache.staticTextSurface.rawValue,
                    hit: false
                )
                missCount += 1
                fallbackRenderCount += 1
                continue
            }
            NLEReactiveBodyInstrumentationPolicy.logCacheBuild(
                cache: PerfSignpost.Cache.staticTextSurface.rawValue,
                hit: false
            )
            missCount += 1
            rebuildCount += 1
            let cachedSurface = CachedSurface(
                surface: surface,
                byteCount: surface.cgImage.bytesPerRow * surface.cgImage.height,
                lastUseTick: tick
            )
            cache[key] = cachedSurface
            residentByteCount += cachedSurface.byteCount
            Self.carryOver.store(
                cachedSurface,
                byteCount: cachedSurface.byteCount,
                for: key,
                byteBudget: carryOverByteBudget
            )
            surfaces.append(surface)
        }

        let evictionCount = retainOnly(activeKeys)
        let fallbackCount = fallbackRenderCount > 0 ? lookupCount : 0
        hasCompletedFirstResolvePass = true
        return SubtitleTimelineStaticTextSurfaceResolution(
            surfaces: fallbackRenderCount > 0 ? [] : surfaces,
            sourceTileCount: tiles.count,
            lookupCount: lookupCount,
            hitCount: hitCount,
            missCount: missCount,
            rebuildCount: rebuildCount,
            fallbackRenderCount: fallbackCount,
            evictionCount: evictionCount,
            stabilityKey: stabilityKey(for: activeKeys)
        )
    }

    private static func unionRect(
        for tiles: [SegmentTimelineStaticTextRasterTile],
        displayScale: CGFloat
    ) -> CGRect? {
        tiles.reduce(CGRect?.none) { partial, tile in
            // Mirrors the fill pager: the page origin must itself sit on the
            // pixel grid, otherwise every tile offset inside the page picks
            // the fractional phase back up.
            let rect = SegmentTimelineStaticTextRectPolicy.pixelAlignedRect(
                tile.rect,
                displayScale: displayScale
            )
            guard rect.width > 1, rect.height > 1 else { return partial }
            return partial?.union(rect) ?? rect
        }
    }

    private func cacheKey(
        pageIndex: Int,
        bounds: CGRect,
        tiles: [SegmentTimelineStaticTextRasterTile],
        displayScale: CGFloat
    ) -> CacheKey {
        CacheKey(
            pageIndex: pageIndex,
            pixelMinX: Int((bounds.minX * displayScale).rounded(.down)),
            pixelMinY: Int((bounds.minY * displayScale).rounded(.down)),
            pixelWidth: max(1, Int((bounds.width * displayScale).rounded(.up))),
            pixelHeight: max(1, Int((bounds.height * displayScale).rounded(.up))),
            displayScaleMillis: max(1, Int((displayScale * 1_000).rounded())),
            tileKeys: tiles.map { tile in
                [
                    tile.id.uuidString,
                    Self.roundedRectKey(tile.rect),
                    tile.cacheKey
                ].joined(separator: ":")
            }
        )
    }

    private func renderSurface(
        pageIndex: Int,
        bounds: CGRect,
        tiles: [SegmentTimelineStaticTextRasterTile],
        displayScale: CGFloat,
        cacheKey: String
    ) -> SegmentTimelineStaticTextCompositedSurface? {
        let size = SegmentTimelineStaticRasterBakeSize.exactPixelSize(
            for: CGSize(
                width: max(1, bounds.width),
                height: max(1, bounds.height)
            ),
            displayScale: displayScale
        )
        guard size.width * displayScale <= CGFloat(Self.maxSurfacePhysicalPixelWidth),
              size.height * displayScale <= 4_096 else {
            return nil
        }
        let format = UIGraphicsImageRendererFormat()
        format.scale = max(1, displayScale)
        format.opaque = false
        let renderer = UIGraphicsImageRenderer(size: size, format: format)
        let image = renderer.image { _ in
            for tile in tiles {
                let drawRect = SegmentTimelineStaticTextRectPolicy.pixelAlignedRect(
                    tile.rect,
                    displayScale: displayScale
                )
                .offsetBy(dx: -bounds.minX, dy: -bounds.minY)
                UIImage(cgImage: tile.cgImage, scale: tile.scale, orientation: .up)
                    .draw(in: drawRect)
            }
        }
        guard let cgImage = image.cgImage else { return nil }
        return SegmentTimelineStaticTextCompositedSurface(
            id: "\(pageIndex):\(cacheKey)",
            rect: bounds,
            cgImage: cgImage,
            scale: displayScale,
            cacheKey: cacheKey
        )
    }

    private func retainOnly(_ activeKeys: Set<CacheKey>) -> Int {
        let previousCount = cache.count
        guard inactiveByteBudget > 0 else {
            var removedBytes = 0
            cache = cache.filter { key, cached in
                guard activeKeys.contains(key) else {
                    removedBytes += cached.byteCount
                    return false
                }
                return true
            }
            residentByteCount = max(0, residentByteCount - removedBytes)
            return max(0, previousCount - cache.count)
        }

        // Budgeted LRU: active pages are never dropped; inactive pages
        // survive most-recently-used first until the byte budget is spent.
        var inactive: [(key: CacheKey, tick: UInt64, bytes: Int)] = []
        for (key, cached) in cache where !activeKeys.contains(key) {
            inactive.append((key, cached.lastUseTick, cached.byteCount))
        }
        guard !inactive.isEmpty else { return 0 }
        inactive.sort { $0.tick > $1.tick }
        var retainedInactiveBytes = 0
        var removedBytes = 0
        for entry in inactive {
            if retainedInactiveBytes + entry.bytes <= inactiveByteBudget {
                retainedInactiveBytes += entry.bytes
            } else {
                cache.removeValue(forKey: entry.key)
                removedBytes += entry.bytes
            }
        }
        residentByteCount = max(0, residentByteCount - removedBytes)
        return max(0, previousCount - cache.count)
    }

    private func stabilityKey(for keys: Set<CacheKey>) -> String {
        guard !keys.isEmpty else { return "idle" }
        let orderedIDs = keys
            .map(\.diagnosticsID)
            .sorted()
        let first = orderedIDs.first?.prefix(16) ?? "none"
        let last = orderedIDs.last?.prefix(16) ?? "none"
        return "\(orderedIDs.count):\(first):\(last)"
    }

    private static func roundedRectKey(_ rect: CGRect) -> String {
        [
            rect.minX,
            rect.minY,
            rect.width,
            rect.height
        ]
        .map { String(Int(($0 * 100).rounded())) }
        .joined(separator: ",")
    }
}

enum SubtitleSegmentTrackStaticFillPrimitiveFactory {
    static func primitives(
        renderBlocks: [SegmentTimelineRenderBlock],
        overlappingSubtitleIDs: Set<UUID>,
        boundaryDragAdjustedSegmentIDs: Set<UUID>,
        longPressSelectedSegmentIDs: Set<UUID>,
        mergePreviewCandidateSegmentIDs: Set<UUID>,
        usesWhiteMode: Bool,
        showsBoundaryArrows: Bool,
        allowsTimelineEditing: Bool,
        palette: EditorChromePalette,
        zoomPercent: Int = 100,
        displayScale: CGFloat = 1
    ) -> [SegmentTimelineStaticFillPrimitive] {
        let _ = overlappingSubtitleIDs
        let _ = boundaryDragAdjustedSegmentIDs
        let _ = longPressSelectedSegmentIDs
        let traitCollection = UITraitCollection.current
        let gapFillColor = UIColor(palette.panelBackgroundAlt.opacity(0.56))
            .resolvedColor(with: traitCollection)
        let mergePreviewFillColor = UIColor(palette.accentPrimary.opacity(0.50))
            .resolvedColor(with: traitCollection)
        // Owner (device, dark mode): zoomed out with many subtitles the
        // blocks "disappeared" — this rasterized path baked the near-
        // transparent inactive fill while the per-block fallback (which the
        // test harness happens to hit) swaps to the high-contrast aggregated
        // fill below the boundary-arrow zoom gate. Bake the same swap so
        // both render paths agree; the fill signature already participates
        // in the surface cache key, so crossing the gate re-rasterizes.
        let aggregatedFillColor = UIColor(palette.lowZoomAggregatedSubtitleFill)
            .resolvedColor(with: traitCollection)
        let plainInactiveFillColor = SegmentTimelineLowZoomSubtitleShadingPolicy.uiColor(
            fill: palette.inactiveSegmentFill,
            stroke: palette.inactiveSegmentStroke,
            zoomPercent: zoomPercent,
            traitCollection: traitCollection
        )
        let denseLineColor = UIColor(palette.inactiveSegmentStroke)
            .resolvedColor(with: traitCollection)
        let signatureModeSuffix = usesWhiteMode ? ":white" : ":normal"
        let gapFillSignature = gapFillColor.rgbaDiagnosticsSignature + signatureModeSuffix
        let mergePreviewFillSignature = mergePreviewFillColor.rgbaDiagnosticsSignature + signatureModeSuffix
        let aggregatedFillSignature = aggregatedFillColor.rgbaDiagnosticsSignature + signatureModeSuffix
        let plainInactiveFillSignature = plainInactiveFillColor.rgbaDiagnosticsSignature + signatureModeSuffix
        let denseLineFillSignature = denseLineColor.rgbaDiagnosticsSignature
            + signatureModeSuffix
            + ":dense-line"
        let separatorColor = UIColor(palette.appBackground.opacity(0.92))
            .resolvedColor(with: traitCollection)
        let separatorFillSignature = separatorColor.rgbaDiagnosticsSignature
            + signatureModeSuffix
            + ":group-separator"
        let subtitleBoundaryColor = UIColor(palette.inactiveSegmentStroke)
            .resolvedColor(with: traitCollection)
        let subtitleBoundarySignature = subtitleBoundaryColor.rgbaDiagnosticsSignature
            + signatureModeSuffix
            + ":subtitle-boundary"
        let gapBoundaryColor = UIColor(palette.gapStroke)
            .resolvedColor(with: traitCollection)
        let gapBoundarySignature = gapBoundaryColor.rgbaDiagnosticsSignature
            + signatureModeSuffix
            + ":gap-boundary"
        let subtitleBoundaryWidth = 1 / max(1, displayScale)

        var primitives: [SegmentTimelineStaticFillPrimitive] = []
        primitives.reserveCapacity(
            renderBlocks.count + renderBlocks.reduce(0) { $0 + $1.internalSeparatorXs.count }
        )
        let separatorWidth = 1 / max(1, displayScale)
        for block in renderBlocks {
            let fillColor: UIColor
            let fillColorSignature: String
            let isMergePreview = mergePreviewCandidateSegmentIDs.contains(block.id)
            // One policy call per block with the REAL classification — the
            // rasterized path and SegmentTimelineChromeLayers.draw(block:)
            // must keep answering this identically or the two render paths
            // diverge again (the low-zoom "blocks disappeared" family).
            let usesAggregatedFill = SegmentTimelineLowZoomVisibilityPolicy.usesAggregatedSubtitleFill(
                showsBoundaryArrows: showsBoundaryArrows,
                allowsTimelineEditing: allowsTimelineEditing,
                isGap: block.segment.isGap,
                isMergePreview: isMergePreview
            )
            let visualLOD = SegmentTimelineSubtitleVisualLODPolicy.style(
                renderWidth: block.rect.width,
                displayScale: displayScale,
                segmentHeight: block.rect.height
            )
            let primitiveRect: CGRect
            if block.segment.isGap || visualLOD.mode != .line {
                primitiveRect = block.rect
            } else {
                primitiveRect = CGRect(
                    x: block.rect.minX,
                    y: block.rect.midY - visualLOD.lineThickness / 2,
                    width: block.rect.width,
                    height: visualLOD.lineThickness
                )
            }
            if block.segment.isGap {
                fillColor = gapFillColor
                fillColorSignature = gapFillSignature
            } else if isMergePreview {
                fillColor = mergePreviewFillColor
                fillColorSignature = mergePreviewFillSignature
            } else if visualLOD.mode == .line {
                fillColor = denseLineColor
                fillColorSignature = denseLineFillSignature
            } else if usesAggregatedFill {
                fillColor = aggregatedFillColor
                fillColorSignature = aggregatedFillSignature
            } else {
                fillColor = plainInactiveFillColor
                fillColorSignature = plainInactiveFillSignature
            }
            primitives.append(SegmentTimelineStaticFillPrimitive(
                id: block.id,
                rect: primitiveRect,
                fillColor: fillColor,
                fillColorSignature: fillColorSignature,
                // Bake the neutral one-pixel border into the resident static
                // page in edit mode too. Selection/overlap/trim chrome remains
                // a thin dynamic overlay above it, but a late dynamic update
                // can no longer make every segment outline disappear.
                strokeColor: block.segment.isGap
                    ? gapBoundaryColor
                    : subtitleBoundaryColor,
                strokeColorSignature: block.segment.isGap
                    ? gapBoundarySignature
                    : subtitleBoundarySignature,
                strokeWidth: visualLOD.mode == .line
                    ? min(primitiveRect.height, subtitleBoundaryWidth)
                    : subtitleBoundaryWidth,
                strokeRect: visualLOD.mode == .line ? primitiveRect : block.rect
            ))
            for separatorX in block.internalSeparatorXs where separatorX.isFinite {
                primitives.append(
                    SegmentTimelineStaticFillPrimitive(
                        id: block.id,
                        rect: CGRect(
                            x: separatorX - separatorWidth / 2,
                            y: block.rect.minY,
                            width: separatorWidth,
                            height: block.rect.height
                        ),
                        fillColor: separatorColor,
                        fillColorSignature: separatorFillSignature
                    )
                )
            }
        }
        return primitives
    }
}

@MainActor
final class SubtitleTimelineStaticFillSurfaceCache: ObservableObject {
    private static let maxSurfacePhysicalPixelWidth = 12_288

    private struct CacheKey: Hashable {
        let pageIndex: Int
        let pixelMinX: Int
        let pixelMinY: Int
        let pixelWidth: Int
        let pixelHeight: Int
        let displayScaleMillis: Int
        let primitiveKeys: [String]

        var diagnosticsID: String {
            let first = primitiveKeys.first?.prefix(16) ?? "none"
            let last = primitiveKeys.last?.prefix(16) ?? "none"
            return [
                "\(pageIndex)",
                "\(pixelMinX),\(pixelMinY)",
                "\(pixelWidth)x\(pixelHeight)",
                "\(displayScaleMillis)",
                "\(primitiveKeys.count)",
                String(first),
                String(last)
            ].joined(separator: ":")
        }
    }

    private struct CachedSurface {
        let surface: SegmentTimelineStaticFillSurface
    }

    private struct ResolutionSignature: Equatable {
        let displayScaleMillis: Int
        let primitiveCount: Int
        let primitiveHash: UInt64
    }

    /// #6 levers A/D movement retention input: the current static render
    /// signature/content width plus whether a continuous zoom gesture is
    /// in flight. Dark-flagged at the call site.
    struct MovementRetentionInput {
        let signature: SegmentTimelineStaticRenderSignature
        let contentWidth: CGFloat
        let isMovementInFlight: Bool
    }

    /// Same cross-host carry-over as the text raster cache: the mode-transition
    /// host swap must not force a full fill re-rasterisation when the incoming
    /// page geometry, scale, palette and primitives are identical.
    private static let carryOver = SubtitleTimelineStaticSurfaceCarryOverStore<
        CacheKey, CachedSurface
    >()

    /// Bounded by the same adaptive page allowance the composited text pages
    /// use, halved so one transition never doubles resident raster bytes.
    private var carryOverByteBudget: Int {
        SubtitleTimelineStaticSurfaceCarryOverPolicy.carryOverByteBudget(
            roleByteLimit: AdaptiveCacheByteAllocationPolicy.currentByteLimit(
                for: .rasterTextPages
            )
        )
    }

    /// Adoption is confined to the mount that follows a mode host swap.
    private var hasCompletedFirstResolvePass = false

    private var cache: [CacheKey: CachedSurface] = [:]
    private var lastResolutionSignature: ResolutionSignature?
    private var lastResolution: SubtitleTimelineStaticFillSurfaceResolution?
    private var lastGeneration: UInt64?
    /// Surfaces adopted from the shared carry-over store instead of rendered.
    private(set) var carryOverAdoptionCount = 0
    private var movementRetentionBaseSignature: SegmentTimelineStaticRenderSignature?
    private var movementRetentionBaseContentWidth: CGFloat?
    private var movementRetentionBaseResolution: SubtitleTimelineStaticFillSurfaceResolution?
    private var movementRetentionBaseColorHash: UInt64?
    private(set) var movementTransformReuseCount = 0

    func resolveSurfaces(
        primitives: [SegmentTimelineStaticFillPrimitive],
        displayScale: CGFloat,
        generation: UInt64? = nil,
        movementRetention: MovementRetentionInput? = nil
    ) -> SubtitleTimelineStaticFillSurfaceResolution {
        guard !primitives.isEmpty else {
            cache.removeAll(keepingCapacity: true)
            lastResolutionSignature = nil
            lastResolution = nil
            lastGeneration = generation
            movementRetentionBaseSignature = nil
            movementRetentionBaseContentWidth = nil
            movementRetentionBaseResolution = nil
            movementRetentionBaseColorHash = nil
            return SubtitleTimelineStaticFillSurfaceResolution(
                surfaces: [],
                sourcePrimitiveCount: 0,
                lookupCount: 0,
                hitCount: 0,
                missCount: 0,
                rebuildCount: 0,
                fallbackRenderCount: 0,
                evictionCount: 0,
                stabilityKey: "idle"
            )
        }

        if let generation,
           generation == lastGeneration,
           movementRetention?.isMovementInFlight != true,
           let lastResolution,
           !lastResolution.surfaces.isEmpty {
            NLEReactiveBodyInstrumentationPolicy.logCacheBuild(
                cache: PerfSignpost.Cache.staticFillSurface.rawValue,
                hit: true
            )
            let lookupCount = lastResolution.surfaces.count
            return SubtitleTimelineStaticFillSurfaceResolution(
                surfaces: lastResolution.surfaces,
                sourcePrimitiveCount: primitives.count,
                lookupCount: lookupCount,
                hitCount: lookupCount,
                missCount: 0,
                rebuildCount: 0,
                fallbackRenderCount: 0,
                evictionCount: 0,
                stabilityKey: lastResolution.stabilityKey
            )
        }

        // IMPORTANT!! #6 levers A/D: while a zoom gesture is in flight and only the
        // rects moved (transform-only), reuse the base raster repositioned
        // by an exact x-scale about the content origin instead of
        // re-rasterizing every pinch step; settle (or a structural change)
        // falls through to one rebuild.
        // Color guard: geometryChangeClass only sees geometry, but the
        // base raster baked fill colors in. Any change to a primitive's
        // fillColorSignature (selection stroke fills, merge preview,
        // white-mode/palette swaps) must refuse transform reuse.
        if let movementRetention,
           movementRetention.isMovementInFlight,
           let baseSignature = movementRetentionBaseSignature,
           let baseContentWidth = movementRetentionBaseContentWidth,
           let baseResolution = movementRetentionBaseResolution,
           !baseResolution.surfaces.isEmpty,
           movementRetentionBaseColorHash == Self.colorHash(for: primitives) {
            let changeClass = SegmentTimelineStaticRenderCoalescingPolicy.geometryChangeClass(
                previous: baseSignature,
                current: movementRetention.signature
            )
            if case .reuse(let transform) = SegmentTimelineStaticSurfaceTransformPolicy.projection(
                geometryChangeClass: changeClass,
                baseContentWidth: baseContentWidth,
                currentContentWidth: movementRetention.contentWidth,
                maxScaleDriftForCrispReuse: SegmentTimelineStaticSurfaceTransformWiring.maxScaleDriftForCrispReuse
            ) {
                movementTransformReuseCount += 1
                NLEReactiveBodyInstrumentationPolicy.logCacheBuild(
                    cache: PerfSignpost.Cache.staticFillSurface.rawValue,
                    hit: true
                )
                let transformedSurfaces = baseResolution.surfaces.map { surface in
                    SegmentTimelineStaticFillSurface(
                        id: surface.id,
                        rect: CGRect(
                            x: surface.rect.minX * transform.scaleX,
                            y: surface.rect.minY,
                            width: surface.rect.width * transform.scaleX,
                            height: surface.rect.height
                        ),
                        cgImage: surface.cgImage,
                        scale: surface.scale,
                        cacheKey: surface.cacheKey
                    )
                }
                return SubtitleTimelineStaticFillSurfaceResolution(
                    surfaces: transformedSurfaces,
                    sourcePrimitiveCount: primitives.count,
                    lookupCount: transformedSurfaces.count,
                    hitCount: transformedSurfaces.count,
                    missCount: 0,
                    rebuildCount: 0,
                    fallbackRenderCount: 0,
                    evictionCount: 0,
                    stabilityKey: baseResolution.stabilityKey + ":transform"
                )
            }
        }

        let scale = max(1, displayScale)
        let signature = resolutionSignature(
            primitives: primitives,
            displayScale: scale
        )
        let resolutionCacheHit = signature == lastResolutionSignature
            && lastResolution?.surfaces.isEmpty == false
        NLEReactiveBodyInstrumentationPolicy.logCacheBuild(
            cache: PerfSignpost.Cache.staticFillSurface.rawValue,
            hit: resolutionCacheHit
        )
        if resolutionCacheHit,
           let lastResolution,
           !lastResolution.surfaces.isEmpty {
            lastGeneration = generation
            let lookupCount = lastResolution.surfaces.count
            return SubtitleTimelineStaticFillSurfaceResolution(
                surfaces: lastResolution.surfaces,
                sourcePrimitiveCount: primitives.count,
                lookupCount: lookupCount,
                hitCount: lookupCount,
                missCount: 0,
                rebuildCount: 0,
                fallbackRenderCount: 0,
                evictionCount: 0,
                stabilityKey: lastResolution.stabilityKey
            )
        }
        let pageWidth = max(
            1,
            CGFloat(Self.maxSurfacePhysicalPixelWidth) / scale
        )
        let pages = Self.pagePrimitives(
            from: primitives,
            pageWidth: pageWidth,
            displayScale: scale
        )
        var activeKeys = Set<CacheKey>()
        activeKeys.reserveCapacity(pages.count)
        var surfaces: [SegmentTimelineStaticFillSurface] = []
        surfaces.reserveCapacity(pages.count)
        var lookupCount = 0
        var hitCount = 0
        var missCount = 0
        var rebuildCount = 0
        var fallbackRenderCount = 0

        for pageIndex in pages.keys.sorted() {
            let pagePrimitives = (pages[pageIndex] ?? []).sorted { lhs, rhs in
                if lhs.rect.minX == rhs.rect.minX {
                    return lhs.rect.minY < rhs.rect.minY
                }
                return lhs.rect.minX < rhs.rect.minX
            }
            guard let bounds = Self.unionRect(for: pagePrimitives, displayScale: scale) else {
                continue
            }
            let key = cacheKey(
                pageIndex: pageIndex,
                bounds: bounds,
                primitives: pagePrimitives,
                displayScale: scale
            )
            activeKeys.insert(key)
            lookupCount += 1

            if let cached = cache[key] {
                hitCount += 1
                surfaces.append(cached.surface)
                continue
            }
            if let carried = Self.carryOver.value(
                for: key,
                isFirstResolvePass: !hasCompletedFirstResolvePass,
                byteBudget: carryOverByteBudget
            ) {
                hitCount += 1
                carryOverAdoptionCount += 1
                cache[key] = carried
                surfaces.append(carried.surface)
                continue
            }
            guard let surface = renderSurface(
                pageIndex: pageIndex,
                bounds: bounds,
                primitives: pagePrimitives,
                displayScale: scale,
                cacheKey: key.diagnosticsID
            ) else {
                missCount += 1
                fallbackRenderCount += 1
                continue
            }
            missCount += 1
            rebuildCount += 1
            let cachedSurface = CachedSurface(surface: surface)
            cache[key] = cachedSurface
            Self.carryOver.store(
                cachedSurface,
                byteCount: Self.byteCount(of: surface.cgImage),
                for: key,
                byteBudget: carryOverByteBudget
            )
            surfaces.append(surface)
        }

        let evictionCount = retainOnly(activeKeys)
        let fallbackCount = fallbackRenderCount > 0 ? lookupCount : 0
        hasCompletedFirstResolvePass = true
        let resolution = SubtitleTimelineStaticFillSurfaceResolution(
            surfaces: fallbackRenderCount > 0 ? [] : surfaces,
            sourcePrimitiveCount: primitives.count,
            lookupCount: lookupCount,
            hitCount: hitCount,
            missCount: missCount,
            rebuildCount: rebuildCount,
            fallbackRenderCount: fallbackCount,
            evictionCount: evictionCount,
            stabilityKey: stabilityKey(for: activeKeys)
        )
        if fallbackRenderCount > 0 {
            lastResolutionSignature = nil
            lastResolution = nil
            lastGeneration = nil
        } else {
            lastResolutionSignature = signature
            lastResolution = resolution
            lastGeneration = generation
        }
        // #6 levers A/D: a fully-rastered pass becomes the new transform
        // base; fallback passes clear it so retention never reuses a
        // partial surface set.
        if let movementRetention {
            if fallbackRenderCount > 0 {
                movementRetentionBaseSignature = nil
                movementRetentionBaseContentWidth = nil
                movementRetentionBaseResolution = nil
                movementRetentionBaseColorHash = nil
            } else {
                movementRetentionBaseSignature = movementRetention.signature
                movementRetentionBaseContentWidth = movementRetention.contentWidth
                movementRetentionBaseResolution = resolution
                movementRetentionBaseColorHash = Self.colorHash(for: primitives)
            }
        }
        return resolution
    }

    private static func pagePrimitives(
        from primitives: [SegmentTimelineStaticFillPrimitive],
        pageWidth: CGFloat,
        displayScale: CGFloat
    ) -> [Int: [SegmentTimelineStaticFillPrimitive]] {
        primitives.reduce(into: [:]) { pages, primitive in
            let alignedRect = SegmentTimelineStaticFillRectPolicy.pixelAlignedRect(
                primitive.rect,
                displayScale: displayScale
            )
            guard alignedRect.width > 0, alignedRect.height > 0 else { return }
            let startPage = Int(floor(max(0, alignedRect.minX) / pageWidth))
            let endPage = Int(floor(max(0, alignedRect.maxX - (1 / displayScale)) / pageWidth))
            for pageIndex in startPage...max(startPage, endPage) {
                let pageRect = CGRect(
                    x: CGFloat(pageIndex) * pageWidth,
                    y: alignedRect.minY,
                    width: pageWidth,
                    height: alignedRect.height
                )
                let clippedRect = alignedRect.intersection(pageRect)
                guard clippedRect.width > 0, clippedRect.height > 0 else { continue }
                pages[pageIndex, default: []].append(
                    SegmentTimelineStaticFillPrimitive(
                        id: primitive.id,
                        rect: clippedRect,
                        fillColor: primitive.fillColor,
                        fillColorSignature: primitive.fillColorSignature,
                        strokeColor: primitive.strokeColor,
                        strokeColorSignature: primitive.strokeColorSignature,
                        strokeWidth: primitive.strokeWidth,
                        strokeRect: primitive.strokeRect
                    )
                )
            }
        }
    }

    private static func unionRect(
        for primitives: [SegmentTimelineStaticFillPrimitive],
        displayScale: CGFloat
    ) -> CGRect? {
        primitives.reduce(CGRect?.none) { partial, primitive in
            let rect = SegmentTimelineStaticFillRectPolicy.pixelAlignedRect(
                primitive.rect,
                displayScale: displayScale
            )
            guard rect.width > 0, rect.height > 0 else { return partial }
            return partial?.union(rect) ?? rect
        }
    }

    private func cacheKey(
        pageIndex: Int,
        bounds: CGRect,
        primitives: [SegmentTimelineStaticFillPrimitive],
        displayScale: CGFloat
    ) -> CacheKey {
        CacheKey(
            pageIndex: pageIndex,
            pixelMinX: Int((bounds.minX * displayScale).rounded(.down)),
            pixelMinY: Int((bounds.minY * displayScale).rounded(.down)),
            pixelWidth: max(1, Int((bounds.width * displayScale).rounded(.up))),
            pixelHeight: max(1, Int((bounds.height * displayScale).rounded(.up))),
            displayScaleMillis: max(1, Int((displayScale * 1_000).rounded())),
            primitiveKeys: primitives.map { primitive in
                [
                    primitive.id.uuidString,
                    Self.roundedRectKey(primitive.rect),
                    primitive.fillColorSignature,
                    primitive.strokeColorSignature ?? "no-stroke",
                    String(Int((primitive.strokeWidth * displayScale * 1_000).rounded())),
                    primitive.strokeRect.map(Self.roundedRectKey) ?? "no-stroke-rect"
                ].joined(separator: ":")
            }
        )
    }

    private func renderSurface(
        pageIndex: Int,
        bounds: CGRect,
        primitives: [SegmentTimelineStaticFillPrimitive],
        displayScale: CGFloat,
        cacheKey: String
    ) -> SegmentTimelineStaticFillSurface? {
        let size = CGSize(
            width: max(1, bounds.width),
            height: max(1, bounds.height)
        )
        guard size.width * displayScale <= CGFloat(Self.maxSurfacePhysicalPixelWidth),
              size.height * displayScale <= 4_096 else {
            return nil
        }
        let format = UIGraphicsImageRendererFormat()
        format.scale = max(1, displayScale)
        format.opaque = false
        let renderer = UIGraphicsImageRenderer(size: size, format: format)
        let image = renderer.image { context in
            for primitive in primitives {
                let drawRect = SegmentTimelineStaticFillRectPolicy.pixelAlignedRect(
                    primitive.rect,
                    displayScale: displayScale
                )
                .offsetBy(dx: -bounds.minX, dy: -bounds.minY)
                primitive.fillColor.setFill()
                context.cgContext.fill(drawRect)
                if let strokeColor = primitive.strokeColor,
                   primitive.strokeWidth > 0 {
                    let halfWidth = primitive.strokeWidth / 2
                    let strokeRect = (primitive.strokeRect ?? primitive.rect)
                        .offsetBy(dx: -bounds.minX, dy: -bounds.minY)
                        .insetBy(dx: halfWidth, dy: halfWidth)
                    guard strokeRect.width > 0, strokeRect.height > 0 else { continue }
                    strokeColor.setStroke()
                    context.cgContext.setLineWidth(primitive.strokeWidth)
                    context.cgContext.stroke(strokeRect)
                }
            }
        }
        guard let cgImage = image.cgImage else { return nil }
        return SegmentTimelineStaticFillSurface(
            id: "\(pageIndex):\(cacheKey)",
            rect: bounds,
            cgImage: cgImage,
            scale: displayScale,
            cacheKey: cacheKey
        )
    }

    private func retainOnly(_ activeKeys: Set<CacheKey>) -> Int {
        let previousCount = cache.count
        cache = cache.filter { activeKeys.contains($0.key) }
        return max(0, previousCount - cache.count)
    }

    private static func byteCount(of image: CGImage) -> Int {
        image.bytesPerRow * image.height
    }

    private func stabilityKey(for keys: Set<CacheKey>) -> String {
        guard !keys.isEmpty else { return "idle" }
        let orderedIDs = keys
            .map(\.diagnosticsID)
            .sorted()
        let first = orderedIDs.first?.prefix(16) ?? "none"
        let last = orderedIDs.last?.prefix(16) ?? "none"
        return "\(orderedIDs.count):\(first):\(last)"
    }

    /// Cheap order-sensitive FNV-1a over every primitive's
    /// fillColorSignature — the movement-retention fast path compares it
    /// against the base raster's stored value before transform reuse.
    private static func colorHash(
        for primitives: [SegmentTimelineStaticFillPrimitive]
    ) -> UInt64 {
        var hash: UInt64 = 14_695_981_039_346_656_037
        append(primitives.count, to: &hash)
        for primitive in primitives {
            append(primitive.fillColorSignature, to: &hash)
            append(primitive.strokeColorSignature ?? "no-stroke", to: &hash)
            append(Int((primitive.strokeWidth * 1_000).rounded()), to: &hash)
            append(primitive.strokeRect.map(Self.roundedRectKey) ?? "no-stroke-rect", to: &hash)
        }
        return hash
    }

    private func resolutionSignature(
        primitives: [SegmentTimelineStaticFillPrimitive],
        displayScale: CGFloat
    ) -> ResolutionSignature {
        var hash: UInt64 = 14_695_981_039_346_656_037
        Self.append(primitives.count, to: &hash)
        for primitive in primitives {
            Self.append(primitive.id, to: &hash)
            Self.appendRoundedRect(primitive.rect, to: &hash)
            Self.append(primitive.fillColorSignature, to: &hash)
            Self.append(primitive.strokeColorSignature ?? "no-stroke", to: &hash)
            Self.append(Int((primitive.strokeWidth * 1_000).rounded()), to: &hash)
            Self.append(
                primitive.strokeRect.map(Self.roundedRectKey) ?? "no-stroke-rect",
                to: &hash
            )
        }
        return ResolutionSignature(
            displayScaleMillis: max(1, Int((displayScale * 1_000).rounded())),
            primitiveCount: primitives.count,
            primitiveHash: hash
        )
    }

    private static func append(_ id: UUID, to hash: inout UInt64) {
        var uuid = id.uuid
        withUnsafeBytes(of: &uuid) { bytes in
            for byte in bytes {
                append(byte, to: &hash)
            }
        }
        append(UInt8(0xff), to: &hash)
    }

    private static func appendRoundedRect(_ rect: CGRect, to hash: inout UInt64) {
        append(Int((rect.minX * 100).rounded()), to: &hash)
        append(Int((rect.minY * 100).rounded()), to: &hash)
        append(Int((rect.width * 100).rounded()), to: &hash)
        append(Int((rect.height * 100).rounded()), to: &hash)
    }

    private static func append(_ value: Int, to hash: inout UInt64) {
        let value = UInt64(bitPattern: Int64(value))
        for shift in stride(from: 0, through: 56, by: 8) {
            append(UInt8(truncatingIfNeeded: value >> UInt64(shift)), to: &hash)
        }
    }

    private static func append(_ value: String, to hash: inout UInt64) {
        for byte in value.utf8 {
            append(byte, to: &hash)
        }
        append(UInt8(0xff), to: &hash)
    }

    private static func append(_ byte: UInt8, to hash: inout UInt64) {
        hash ^= UInt64(byte)
        hash = hash &* 1_099_511_628_211
    }

    private static func roundedRectKey(_ rect: CGRect) -> String {
        [
            rect.minX,
            rect.minY,
            rect.width,
            rect.height
        ]
        .map { String(Int(($0 * 100).rounded())) }
        .joined(separator: ",")
    }
}
