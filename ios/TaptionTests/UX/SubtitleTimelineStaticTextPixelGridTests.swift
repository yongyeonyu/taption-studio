import CoreGraphics
import Foundation
import SwiftUI
import Testing
import UIKit

@testable import Taption

/// 668 defect: settled subtitle text looked double-struck while the same text
/// mid-pinch (retained vector scene) looked clean.
///
/// Two independent causes were found and are pinned here:
///
/// 1. **Resample.** The baked glyph tiles were composited into their page and
///    then drawn to screen at fractional device-pixel offsets, so every stem
///    bled into the neighbouring pixel column. The block fills never had this
///    bug because they have always aligned through
///    `SegmentTimelineStaticFillRectPolicy`.
/// 2. **Linear-light compositing.** The settled text surface ran through
///    `drawingGroup(colorMode: .linear)` while the vector scene's
///    `CATextLayer` composites in the display color space.
///
/// Geometry below is the owner's 668 packet regime: `displayScale` 2, 63%
/// zoom, so block origins and widths are arbitrary fractions.
@MainActor
@Suite(.serialized)
struct SubtitleTimelineStaticTextPixelGridTests {
    private static let displayScale: CGFloat = 2
    private static let fontSize: CGFloat = 15
    private static let blockHeight: CGFloat = 70

    /// Fractional 63%-zoom block rects, as `blockLayout.visualX` produces.
    private static let sourceRects: [CGRect] = [
        CGRect(x: 137.4321, y: 24, width: 213.4712, height: blockHeight),
        CGRect(x: 352.9033, y: 24, width: 168.2274, height: blockHeight),
        CGRect(x: 523.1307, y: 24, width: 241.0053, height: blockHeight)
    ]

    private static func stableID(_ index: Int) -> UUID {
        var bytes = [UInt8](repeating: 0, count: 16)
        bytes[0] = UInt8(index & 0xFF)
        return UUID(uuid: (
            bytes[0], bytes[1], bytes[2], bytes[3],
            bytes[4], bytes[5], bytes[6], bytes[7],
            bytes[8], bytes[9], bytes[10], bytes[11],
            bytes[12], bytes[13], bytes[14], bytes[15]
        ))
    }

    private static func primitives() -> [SegmentTimelineStaticTextPrimitive] {
        sourceRects.enumerated().map { index, rect in
            SegmentTimelineStaticTextPrimitive(
                id: stableID(index),
                rect: rect,
                displayLines: [
                    "일단 술 자체를 거의 안 먹게 됐고",
                    "두 번째 줄 \(index)"
                ],
                hasUnsavedTextChange: false,
                hasRecognizedVoiceInputText: false,
                edgeInset: 6
            )
        }
    }

    private struct Plane {
        let width: Int
        let height: Int
        /// One byte per pixel: the premultiplied luminance-carrying channel.
        let pixels: [UInt8]
        /// Non-zero bytes. Zero here means the sample carried no glyph ink and
        /// any equality result below would be a false pass.
        let inkPixelCount: Int
    }

    private static func plane(of image: CGImage) -> Plane? {
        let width = image.width
        let height = image.height
        var rgba = [UInt8](repeating: 0, count: width * height * 4)
        var drew = false
        rgba.withUnsafeMutableBytes { raw in
            guard let context = CGContext(
                data: raw.baseAddress,
                width: width,
                height: height,
                bitsPerComponent: 8,
                bytesPerRow: width * 4,
                space: CGColorSpace(name: CGColorSpace.sRGB)!,
                bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue
            ) else { return }
            context.draw(
                image,
                in: CGRect(x: 0, y: 0, width: width, height: height)
            )
            drew = true
        }
        guard drew else { return nil }
        var channel = [UInt8](repeating: 0, count: width * height)
        var inkPixelCount = 0
        for index in 0..<(width * height) {
            // Green of ARGB premultiplied.
            let value = rgba[index * 4 + 2]
            channel[index] = value
            if value > 0 { inkPixelCount += 1 }
        }
        return Plane(
            width: width,
            height: height,
            pixels: channel,
            inkPixelCount: inkPixelCount
        )
    }

    // MARK: - Grid contract

    @Test func textSharesTheFillPixelGridSoBlockAndGlyphsRoundTogether() {
        for rect in Self.sourceRects {
            let text = SegmentTimelineStaticTextRectPolicy.pixelAlignedRect(
                rect,
                displayScale: Self.displayScale
            )
            let fill = SegmentTimelineStaticFillRectPolicy.pixelAlignedRect(
                rect,
                displayScale: Self.displayScale
            )
            #expect(text == fill)
        }
    }

    @Test func alignedTextRectLandsOnWholeDevicePixels() {
        for rect in Self.sourceRects {
            let aligned = SegmentTimelineStaticTextRectPolicy.pixelAlignedRect(
                rect,
                displayScale: Self.displayScale
            )
            for edge in [aligned.minX, aligned.minY, aligned.maxX, aligned.maxY] {
                let pixels = edge * Self.displayScale
                #expect(abs(pixels - pixels.rounded()) < 0.0001)
            }
        }
    }

    /// Pinch hands the lane back to this surface. A snap that could move text
    /// by more than half a device pixel would break the handoff contract.
    @Test func alignmentNeverMovesTextMoreThanHalfADevicePixel() {
        let tolerance = 0.5 / Self.displayScale + 0.0001
        for rect in Self.sourceRects {
            let aligned = SegmentTimelineStaticTextRectPolicy.pixelAlignedRect(
                rect,
                displayScale: Self.displayScale
            )
            #expect(abs(aligned.minX - rect.minX) <= tolerance)
            #expect(abs(aligned.minY - rect.minY) <= tolerance)
            #expect(abs(aligned.maxX - rect.maxX) <= tolerance)
            #expect(abs(aligned.maxY - rect.maxY) <= tolerance)
        }
    }

    @Test func clipWindowOriginSnapsWithoutMovingAbsoluteArtwork() {
        let sourceOrigin: CGFloat = 1_487.3719
        let snapped = SegmentTimelineStaticTextRectPolicy.pixelAlignedOriginX(
            sourceOrigin,
            displayScale: Self.displayScale
        )
        let pixels = snapped * Self.displayScale
        #expect(abs(pixels - pixels.rounded()) < 0.0001)
        #expect(abs(snapped - sourceOrigin) <= 0.5 / Self.displayScale + 0.0001)

        // The layer subtracts the origin from every rect and adds it back as
        // its own offset, so the absolute position is invariant for any origin.
        for rect in Self.sourceRects {
            let drawn = rect.offsetBy(dx: -snapped, dy: 0)
            #expect(abs(drawn.minX + snapped - rect.minX) < 0.0001)
        }
    }

    // MARK: - The defect itself

    /// The measurement that named the bug: composite the baked tiles into
    /// their page and compare the page pixels against each source tile. With
    /// fractional rects this reported thousands of disturbed glyph pixels
    /// (worst channel delta 63/255); on the shared pixel grid it must be an
    /// exact blit.
    @Test func compositedPageIsAPixelExactBlitOfEveryBakedTile() {
        let rasterCache = SubtitleTimelineStaticTextRasterCache()
        let surfaceCache = SubtitleTimelineStaticTextSurfaceCache()

        let rasterResolution = rasterCache.resolveTiles(
            primitives: Self.primitives(),
            fontSize: Self.fontSize,
            displayScale: Self.displayScale,
            primaryTextColor: .white,
            warningTextColor: .orange,
            recognizedVoiceTextColor: .green
        )
        #expect(rasterResolution.tiles.count == Self.sourceRects.count)

        let surfaceResolution = surfaceCache.resolveSurfaces(
            tiles: rasterResolution.tiles,
            displayScale: Self.displayScale
        )
        #expect(surfaceResolution.surfaces.count == 1)
        guard let surface = surfaceResolution.surfaces.first else { return }

        guard let page = Self.plane(of: surface.cgImage) else {
            Issue.record("could not read composited page pixels")
            return
        }
        #expect(page.inkPixelCount > 0)
        var comparedPixels = 0
        var mismatchedPixels = 0
        var worstDelta = 0
        var tileInkPixelCount = 0

        for tile in rasterResolution.tiles {
            guard let tilePlane = Self.plane(of: tile.cgImage) else {
                Issue.record("could not read baked tile pixels")
                return
            }
            tileInkPixelCount += tilePlane.inkPixelCount
            let offsetX = Int(
                ((tile.rect.minX - surface.rect.minX) * Self.displayScale).rounded()
            )
            let offsetY = Int(
                ((tile.rect.minY - surface.rect.minY) * Self.displayScale).rounded()
            )
            for y in 0..<tilePlane.height {
                for x in 0..<tilePlane.width {
                    let pageX = offsetX + x
                    let pageY = offsetY + y
                    guard pageX >= 0, pageX < page.width,
                          pageY >= 0, pageY < page.height else { continue }
                    comparedPixels += 1
                    let expected = Int(tilePlane.pixels[y * tilePlane.width + x])
                    let actual = Int(page.pixels[pageY * page.width + pageX])
                    let delta = abs(expected - actual)
                    if delta > 0 { mismatchedPixels += 1 }
                    worstDelta = max(worstDelta, delta)
                }
            }
        }

        #expect(comparedPixels > 100_000)
        // Guards against a false pass on two empty bitmaps.
        #expect(tileInkPixelCount > 1_000)
        #expect(mismatchedPixels == 0)
        #expect(worstDelta == 0)
    }

    /// Baked tiles and the page they land in must both sit on the grid, or
    /// the exact-blit result above is an accident of one sample.
    @Test func bakedTilesAndTheirPageAllSitOnTheDevicePixelGrid() {
        let rasterCache = SubtitleTimelineStaticTextRasterCache()
        let surfaceCache = SubtitleTimelineStaticTextSurfaceCache()
        let rasterResolution = rasterCache.resolveTiles(
            primitives: Self.primitives(),
            fontSize: Self.fontSize,
            displayScale: Self.displayScale,
            primaryTextColor: .white,
            warningTextColor: .orange,
            recognizedVoiceTextColor: .green
        )
        let surfaceResolution = surfaceCache.resolveSurfaces(
            tiles: rasterResolution.tiles,
            displayScale: Self.displayScale
        )

        var checkedRects = 0
        for rect in rasterResolution.tiles.map(\.rect)
            + surfaceResolution.surfaces.map(\.rect) {
            for edge in [rect.minX, rect.minY, rect.maxX, rect.maxY] {
                let pixels = edge * Self.displayScale
                #expect(abs(pixels - pixels.rounded()) < 0.0001)
            }
            checkedRects += 1
        }
        #expect(checkedRects == Self.sourceRects.count + 1)

        // The bitmap must also be exactly as many pixels as its rect claims,
        // otherwise the screen draw rescales it even on an aligned rect.
        for tile in rasterResolution.tiles {
            #expect(
                tile.cgImage.width
                    == Int((tile.rect.width * Self.displayScale).rounded())
            )
            #expect(
                tile.cgImage.height
                    == Int((tile.rect.height * Self.displayScale).rounded())
            )
        }
    }

    /// Line breaking is resolved upstream at settled cadence; snapping must
    /// not silently re-wrap or drop a line.
    @Test func alignmentPreservesEveryDisplayLine() {
        let source = Self.primitives()
        for primitive in source {
            let aligned = SubtitleTimelineStaticTextRasterCache.pixelAligned(
                primitive,
                displayScale: Self.displayScale
            )
            #expect(aligned.id == primitive.id)
            #expect(aligned.displayLines == primitive.displayLines)
            #expect(aligned.edgeInset == primitive.edgeInset)
            #expect(
                aligned.hasUnsavedTextChange == primitive.hasUnsavedTextChange
            )
        }
    }

    // MARK: - Bake scale == display scale

    /// 671 requirement: the settled raster is always baked at the display
    /// scale, never at one scale and shown at another. Covers a non-integer
    /// zoom (67%, the owner's 671 packet) at both 2x and 3x, so the claim is
    /// not a 2x-only accident.
    @Test(arguments: [CGFloat(2), CGFloat(3)])
    func settledTilesAreBakedAtExactlyTheDisplayScale(displayScale: CGFloat) {
        // 67% of a set of round block widths — deliberately non-integer.
        let zoomedRects: [CGRect] = [420, 331, 474].enumerated().map { index, width in
            CGRect(
                x: 137.4321 + CGFloat(index) * 613.77,
                y: 24,
                width: CGFloat(width) * 0.67,
                height: Self.blockHeight
            )
        }
        let primitives = zoomedRects.enumerated().map { index, rect in
            SegmentTimelineStaticTextPrimitive(
                id: Self.stableID(index + 32),
                rect: rect,
                displayLines: ["일단 술 자체를 거의 안 먹게 됐고"],
                hasUnsavedTextChange: false,
                hasRecognizedVoiceInputText: false,
                edgeInset: 6
            )
        }
        let rasterCache = SubtitleTimelineStaticTextRasterCache()
        let resolution = rasterCache.resolveTiles(
            primitives: primitives,
            fontSize: Self.fontSize,
            displayScale: displayScale,
            primaryTextColor: .white,
            warningTextColor: .orange,
            recognizedVoiceTextColor: .green
        )
        #expect(resolution.tiles.count == zoomedRects.count)
        for tile in resolution.tiles {
            // Baked at the display scale...
            #expect(tile.scale == displayScale)
            // ...and 1:1 with the rect it will be drawn into, so the screen
            // draw cannot rescale it. `1/3` is not representable in binary, so
            // the bake size is derived from the target pixel count rather than
            // from the point size (see `SegmentTimelineStaticRasterBakeSize`).
            #expect(
                CGFloat(tile.cgImage.width)
                    == SegmentTimelineStaticRasterBakeSize.pixelCount(
                        forPoints: tile.rect.width,
                        displayScale: displayScale
                    )
            )
            #expect(
                CGFloat(tile.cgImage.height)
                    == SegmentTimelineStaticRasterBakeSize.pixelCount(
                        forPoints: tile.rect.height,
                        displayScale: displayScale
                    )
            )
            // The residual scale the screen draw would apply must be nothing.
            let drawnPointWidth = CGFloat(tile.cgImage.width) / displayScale
            #expect(abs(drawnPointWidth - tile.rect.width) <= 0.5 / displayScale)
        }
    }

    // MARK: - Color space

    @Test func settledTextCompositesInTheSameSpaceAsTheVectorSceneTextLayer() {
        #expect(
            SubtitleSegmentStaticTextColorRenderingPolicy.colorMode == .nonLinear
        )
        #expect(
            SubtitleSegmentStaticTextColorRenderingPolicy.fillColorMode == .linear
        )
    }
}
