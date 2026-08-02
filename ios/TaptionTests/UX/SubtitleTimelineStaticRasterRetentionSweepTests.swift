import CoreGraphics
import Foundation
import SwiftUI
import Testing
import UIKit

@testable import Taption

/// Pan-sweep measurement harness for the retained subtitle text raster caches.
///
/// Geometry is taken from the physical-device packet samples in
/// `handoff/01.06.33-665-*` / `handoff/01.06.34-666-*`
/// (`timeline_render_packet_sample`): viewport 1366pt, displayScale 2,
/// retained c125 source window 8196pt wide (6 viewports: the 4-viewport GPU
/// page plus 1.4/0.6 retention padding), 54 text tiles inside that window,
/// segment block height 70pt (timelineBaseFontSize 15).
///
/// The sweep pans the source window 4 viewports away in half-viewport steps
/// and back, which is the interaction the eviction question is about.
@MainActor
@Suite(.serialized)
struct SubtitleTimelineStaticRasterRetentionSweepTests {
    private static let viewportWidth: CGFloat = 1366
    private static let sourceWindowWidth: CGFloat = 8196
    private static let displayScale: CGFloat = 2
    private static let blockHeight: CGFloat = 70
    private static let fontSize: CGFloat = 15
    private static let tilesPerWindow = 54
    private static let panStep: CGFloat = 683
    private static let panStepCount = 8

    private var tilePitch: CGFloat { Self.sourceWindowWidth / CGFloat(Self.tilesPerWindow) }

    private struct SweepMetrics {
        var tileRerasterCount = 0
        var tileEvictionCount = 0
        var pageRebuildCount = 0
        var pageEvictionCount = 0
        var elapsedMilliseconds: Double = 0
        var peakTileBytes = 0
        var peakPageBytes = 0
        var finalTileBytes = 0
        var finalPageBytes = 0

        var peakTotalBytes: Int { peakTileBytes + peakPageBytes }
    }

    /// One synthetic subtitle every `tilePitch` points across a long timeline.
    private func primitives(inWindowMinX minX: CGFloat) -> [SegmentTimelineStaticTextPrimitive] {
        let pitch = tilePitch
        let firstIndex = Int((minX / pitch).rounded(.down))
        return (0..<Self.tilesPerWindow).map { offset in
            let index = firstIndex + offset
            return SegmentTimelineStaticTextPrimitive(
                id: Self.stableID(for: index),
                rect: CGRect(
                    x: CGFloat(index) * pitch,
                    y: 0,
                    width: pitch - 4,
                    height: Self.blockHeight
                ),
                displayLines: [
                    "subtitle line \(index) alpha",
                    "second row \(index)"
                ],
                hasUnsavedTextChange: false,
                hasRecognizedVoiceInputText: false,
                edgeInset: 6
            )
        }
    }

    private static func stableID(for index: Int) -> UUID {
        var bytes = [UInt8](repeating: 0, count: 16)
        var value = UInt32(bitPattern: Int32(index))
        for byteIndex in 0..<4 {
            bytes[byteIndex] = UInt8(truncatingIfNeeded: value)
            value >>= 8
        }
        return UUID(uuid: (
            bytes[0], bytes[1], bytes[2], bytes[3],
            bytes[4], bytes[5], bytes[6], bytes[7],
            bytes[8], bytes[9], bytes[10], bytes[11],
            bytes[12], bytes[13], bytes[14], bytes[15]
        ))
    }

    /// Pan the retained source window out `panStepCount` half-viewport steps
    /// and back to the origin window, measuring both cache levels.
    private func runSweep(
        tileByteBudget: Int,
        pageByteBudget: Int
    ) -> SweepMetrics {
        let rasterCache = SubtitleTimelineStaticTextRasterCache(
            inactiveByteBudget: tileByteBudget
        )
        let surfaceCache = SubtitleTimelineStaticTextSurfaceCache(
            inactiveByteBudget: pageByteBudget
        )
        var offsets: [CGFloat] = []
        for step in 0...Self.panStepCount {
            offsets.append(CGFloat(step) * Self.panStep)
        }
        for step in stride(from: Self.panStepCount - 1, through: 0, by: -1) {
            offsets.append(CGFloat(step) * Self.panStep)
        }

        var metrics = SweepMetrics()
        // Warm the first window outside the measured interval: the question is
        // the cost of panning away and back, not of the first paint.
        _ = resolve(
            windowMinX: offsets[0],
            rasterCache: rasterCache,
            surfaceCache: surfaceCache
        )
        let start = CFAbsoluteTimeGetCurrent()
        for windowMinX in offsets.dropFirst() {
            let step = resolve(
                windowMinX: windowMinX,
                rasterCache: rasterCache,
                surfaceCache: surfaceCache
            )
            metrics.tileRerasterCount += step.tile.missCount
            metrics.tileEvictionCount += step.tile.evictionCount
            metrics.pageRebuildCount += step.page.rebuildCount
            metrics.pageEvictionCount += step.page.evictionCount
            metrics.peakTileBytes = max(metrics.peakTileBytes, rasterCache.residentByteCount)
            metrics.peakPageBytes = max(metrics.peakPageBytes, surfaceCache.residentByteCount)
        }
        metrics.elapsedMilliseconds = (CFAbsoluteTimeGetCurrent() - start) * 1_000
        metrics.finalTileBytes = rasterCache.residentByteCount
        metrics.finalPageBytes = surfaceCache.residentByteCount
        return metrics
    }

    private func resolve(
        windowMinX: CGFloat,
        rasterCache: SubtitleTimelineStaticTextRasterCache,
        surfaceCache: SubtitleTimelineStaticTextSurfaceCache
    ) -> (
        tile: SubtitleTimelineStaticTextRasterResolution,
        page: SubtitleTimelineStaticTextSurfaceResolution
    ) {
        let tileResolution = rasterCache.resolveTiles(
            primitives: primitives(inWindowMinX: windowMinX),
            fontSize: Self.fontSize,
            displayScale: Self.displayScale,
            primaryTextColor: .white,
            warningTextColor: .yellow,
            recognizedVoiceTextColor: .cyan
        )
        let pageResolution = surfaceCache.resolveSurfaces(
            tiles: tileResolution.tiles,
            displayScale: Self.displayScale
        )
        return (tileResolution, pageResolution)
    }

    /// Repeats the sweep so the reported time is not a single contended
    /// sample. Cache-count metrics are deterministic and identical per
    /// repetition; only the elapsed time is summarized.
    private func measure(
        _ label: String,
        tileByteBudget: Int,
        pageByteBudget: Int,
        repetitions: Int = 5
    ) -> SweepMetrics {
        var samples: [Double] = []
        var last = SweepMetrics()
        for _ in 0..<repetitions {
            last = runSweep(
                tileByteBudget: tileByteBudget,
                pageByteBudget: pageByteBudget
            )
            samples.append(last.elapsedMilliseconds)
        }
        samples.sort()
        report(
            label,
            last,
            minimumMilliseconds: samples.first ?? 0,
            medianMilliseconds: samples[samples.count / 2],
            maximumMilliseconds: samples.last ?? 0
        )
        return last
    }

    private func report(
        _ label: String,
        _ metrics: SweepMetrics,
        minimumMilliseconds: Double,
        medianMilliseconds: Double,
        maximumMilliseconds: Double
    ) {
        print("""
        [retention-sweep] \(label) \
        tile_reraster=\(metrics.tileRerasterCount) \
        tile_eviction=\(metrics.tileEvictionCount) \
        page_rebuild=\(metrics.pageRebuildCount) \
        page_eviction=\(metrics.pageEvictionCount) \
        ms_min=\(String(format: "%.1f", minimumMilliseconds)) \
        ms_median=\(String(format: "%.1f", medianMilliseconds)) \
        ms_max=\(String(format: "%.1f", maximumMilliseconds)) \
        peak_tile_bytes=\(metrics.peakTileBytes) \
        peak_page_bytes=\(metrics.peakPageBytes) \
        peak_total_bytes=\(metrics.peakTotalBytes) \
        final_tile_bytes=\(metrics.finalTileBytes) \
        final_page_bytes=\(metrics.finalPageBytes)
        """)
    }

    /// Baseline: shipped behavior. One resident window of tiles, everything
    /// else dropped the instant it leaves the source window.
    @Test func panSweepWithShippedZeroSlackBudget() {
        let metrics = measure("budget=shipped(0,0)", tileByteBudget: 0, pageByteBudget: 0)
        #expect(metrics.tileRerasterCount > 0)
        #expect(metrics.tileEvictionCount > 0)
    }

    /// Candidate 1: one viewport of inactive tiles, one extra c119 page.
    @Test func panSweepWithOneViewportSlackBudget() {
        let metrics = measure(
            "budget=1viewport",
            tileByteBudget: Self.candidateTileBudgetOneViewport,
            pageByteBudget: Self.candidatePageBudgetOnePage
        )
        #expect(metrics.tileRerasterCount >= 0)
    }

    /// Candidate 2: two viewports of inactive tiles, two extra c119 pages.
    @Test func panSweepWithTwoViewportSlackBudget() {
        let metrics = measure(
            "budget=2viewport",
            tileByteBudget: 2 * Self.candidateTileBudgetOneViewport,
            pageByteBudget: 2 * Self.candidatePageBudgetOnePage
        )
        #expect(metrics.tileRerasterCount >= 0)
    }

    /// Candidate 3: full sweep span (4 viewports of tiles, 4 extra pages),
    /// i.e. the smallest budget that can make the return leg free.
    @Test func panSweepWithFourViewportSlackBudget() {
        let metrics = measure(
            "budget=4viewport",
            tileByteBudget: 4 * Self.candidateTileBudgetOneViewport,
            pageByteBudget: 4 * Self.candidatePageBudgetOnePage
        )
        #expect(metrics.tileRerasterCount >= 0)
    }

    /// Separates the two knobs: page budget only, tiles left at shipped zero.
    @Test func panSweepWithPageOnlyBudget() {
        let metrics = measure(
            "budget=tiles-0,pages-4",
            tileByteBudget: 0,
            pageByteBudget: 4 * Self.candidatePageBudgetOnePage
        )
        #expect(metrics.tileRerasterCount >= 0)
    }

    /// Isolates question 3: does dropping tiles force c119 page recomposition?
    /// Run the sweep with an unbounded tile budget but zero page budget; if the
    /// page rebuild count is unchanged from the shipped baseline, page
    /// recomposition is driven by the tile *set* changing, not by eviction.
    @Test func pageRecompositionIsIndependentOfTileEviction() {
        let baseline = runSweep(tileByteBudget: 0, pageByteBudget: 0)
        let tilesFullyRetained = measure(
            "budget=tiles-unbounded,pages-0",
            tileByteBudget: Int.max / 2,
            pageByteBudget: 0
        )
        #expect(tilesFullyRetained.pageRebuildCount == baseline.pageRebuildCount)
        #expect(tilesFullyRetained.tileRerasterCount < baseline.tileRerasterCount)
    }

    /// Stale-safety: a tile that survives as an inactive LRU entry and is then
    /// reused must be byte-identical to a freshly rendered tile for the same
    /// key, and any keyed attribute change must produce a different tile.
    @Test func retainedInactiveTileMatchesFreshRenderAndKeyChangeStillRebuilds() {
        let retainingCache = SubtitleTimelineStaticTextRasterCache(
            inactiveByteBudget: 64 * 1_024 * 1_024
        )
        let homeWindow = primitives(inWindowMinX: 0)
        let awayWindow = primitives(inWindowMinX: Self.panStep * CGFloat(Self.panStepCount))
        let first = retainingCache.resolveTiles(
            primitives: homeWindow,
            fontSize: Self.fontSize,
            displayScale: Self.displayScale,
            primaryTextColor: .white,
            warningTextColor: .yellow,
            recognizedVoiceTextColor: .cyan
        )
        _ = retainingCache.resolveTiles(
            primitives: awayWindow,
            fontSize: Self.fontSize,
            displayScale: Self.displayScale,
            primaryTextColor: .white,
            warningTextColor: .yellow,
            recognizedVoiceTextColor: .cyan
        )
        let returned = retainingCache.resolveTiles(
            primitives: homeWindow,
            fontSize: Self.fontSize,
            displayScale: Self.displayScale,
            primaryTextColor: .white,
            warningTextColor: .yellow,
            recognizedVoiceTextColor: .cyan
        )
        #expect(returned.hitCount == returned.lookupCount)
        #expect(returned.missCount == 0)

        let freshCache = SubtitleTimelineStaticTextRasterCache(inactiveByteBudget: 0)
        let fresh = freshCache.resolveTiles(
            primitives: homeWindow,
            fontSize: Self.fontSize,
            displayScale: Self.displayScale,
            primaryTextColor: .white,
            warningTextColor: .yellow,
            recognizedVoiceTextColor: .cyan
        )
        #expect(returned.tiles.count == fresh.tiles.count)
        for (retained, reference) in zip(returned.tiles, fresh.tiles) {
            #expect(retained.cacheKey == reference.cacheKey)
            #expect(Self.pixelData(of: retained.cgImage) == Self.pixelData(of: reference.cgImage))
        }
        #expect(first.tiles.count == returned.tiles.count)

        // A keyed attribute change (edited text) must not reuse the retained
        // tile: same segment IDs, different display lines.
        let editedWindow = homeWindow.map { primitive in
            SegmentTimelineStaticTextPrimitive(
                id: primitive.id,
                rect: primitive.rect,
                displayLines: primitive.displayLines.map { $0 + " edited" },
                hasUnsavedTextChange: true,
                hasRecognizedVoiceInputText: primitive.hasRecognizedVoiceInputText,
                edgeInset: primitive.edgeInset
            )
        }
        let edited = retainingCache.resolveTiles(
            primitives: editedWindow,
            fontSize: Self.fontSize,
            displayScale: Self.displayScale,
            primaryTextColor: .white,
            warningTextColor: .yellow,
            recognizedVoiceTextColor: .cyan
        )
        #expect(edited.missCount == edited.lookupCount)
    }

    /// Deterministic sweeps retain the explicit zero-slack control even though
    /// production owners now use the governor's live byte allocation.
    @Test func retentionPolicyKeepsExplicitZeroSlackOverride() {
        #expect(SubtitleTimelineStaticRasterRetentionPolicy.inactiveTileByteBudget == 0)
        #expect(SubtitleTimelineStaticRasterRetentionPolicy.inactivePageByteBudget == 0)
    }

    @Test func zeroWarmBudgetStillPreservesEveryActiveVisibleTile() {
        let visible = primitives(inWindowMinX: 0)
        let cache = SubtitleTimelineStaticTextRasterCache(
            inactiveByteBudget: 0
        )
        let resolution = cache.resolveTiles(
            primitives: visible,
            fontSize: Self.fontSize,
            displayScale: Self.displayScale,
            primaryTextColor: .white,
            warningTextColor: .yellow,
            recognizedVoiceTextColor: .cyan
        )

        #expect(resolution.tiles.count == visible.count)
        #expect(cache.residentByteCount > 0)
        #expect(resolution.fallbackRenderCount == 0)
    }

    private static func pixelData(of image: CGImage) -> Data? {
        image.dataProvider?.data as Data?
    }

    /// One viewport of inactive tiles at the measured device geometry:
    /// 1366pt / 151.8pt pitch = 9 tiles, each 296x140 physical pixels.
    private static let candidateTileBudgetOneViewport = 9 * 296 * 4 * 140

    /// One extra composited c119 page at the measured device geometry:
    /// 12,288 x 140 physical pixels.
    private static let candidatePageBudgetOnePage = 12_288 * 4 * 140
}
