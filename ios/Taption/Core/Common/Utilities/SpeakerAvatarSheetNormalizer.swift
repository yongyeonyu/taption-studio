import CoreGraphics
import Foundation
import ImageIO
import TaptionAvatarPolicy
import UniformTypeIdentifiers

/// Non-destructive placement applied to every logical cell of an imported
/// square sheet before it becomes a strict 1,800-pixel production sheet
/// (`AVTPCK1104`). Values are in logical 360-pixel cell units: `offsetX` /
/// `offsetY` move the cell content right / down by that many production pixels.
nonisolated struct SpeakerAvatarSheetAdjustment: Equatable, Sendable {
    static let identity = SpeakerAvatarSheetAdjustment()
    static let scaleRange = 0.5...2.0
    static let offsetRange = -180.0...180.0

    var scale: Double = 1
    var offsetX: Double = 0
    var offsetY: Double = 0

    var isIdentity: Bool { self == .identity }

    var clamped: SpeakerAvatarSheetAdjustment {
        SpeakerAvatarSheetAdjustment(
            scale: min(Self.scaleRange.upperBound, max(Self.scaleRange.lowerBound, scale.isFinite ? scale : 1)),
            offsetX: min(Self.offsetRange.upperBound, max(Self.offsetRange.lowerBound, offsetX.isFinite ? offsetX : 0)),
            offsetY: min(Self.offsetRange.upperBound, max(Self.offsetRange.lowerBound, offsetY.isFinite ? offsetY : 0))
        )
    }
}

/// An oriented, bounded, square source image. Never larger than the production
/// sheet on either side, so later renders never allocate more than one sheet.
nonisolated struct SpeakerAvatarSheetSource: @unchecked Sendable {
    let image: CGImage
    /// Declared pixel size before orientation and downsampling.
    let declaredPixelWidth: Int
    let declaredPixelHeight: Int
    let orientation: CGImagePropertyOrientation
    let wasDownsampled: Bool
    /// True when the oriented image was within tolerance of square and was
    /// center-cropped to an exact square.
    let wasCropped: Bool

    var pixelSide: Int { image.width }
    /// Pixel size of one logical cell in the source.
    var logicalCellSide: Double { Double(image.width) / Double(SpeakerAvatarSheetPolicy.gridDimension) }
}

nonisolated enum SpeakerAvatarSheetNormalizerError: Error, Equatable, Sendable {
    case unreadable
    case fileTooLarge(byteCount: Int)
    case pixelDimensionsTooLarge(width: Int, height: Int)
    case pixelDimensionsTooSmall(width: Int, height: Int)
    case notSquare(width: Int, height: Int)
    case renderFailed
}

/// Per-tile placement diagnostics on the rendered production sheet. Pixel
/// values follow `SpeakerAvatarSheetPolicy` (alpha above 4 is visible).
nonisolated struct SpeakerAvatarTileDiagnostic: Equatable, Sendable {
    let tile: Int
    let isPopulated: Bool
    /// A visible pixel lies in the outer two-pixel ring of the cell: the subject
    /// is most likely cut by the cell boundary.
    let touchesCellEdge: Bool
    /// A visible pixel lies outside the radius-174 safe circle.
    let exceedsSafeCircle: Bool
    /// Cell-local bounds of visible pixels (x, y, width, height) in production pixels.
    let subjectMinX: Int
    let subjectMinY: Int
    let subjectMaxX: Int
    let subjectMaxY: Int

    var hasIssue: Bool { isPopulated && (touchesCellEdge || exceedsSafeCircle) }

    var subjectWidth: Int { isPopulated ? subjectMaxX - subjectMinX + 1 : 0 }
    var subjectHeight: Int { isPopulated ? subjectMaxY - subjectMinY + 1 : 0 }
}

nonisolated struct SpeakerAvatarSheetDiagnostics: Equatable, Sendable {
    let kind: SpeakerAvatarPackKind
    let tiles: [SpeakerAvatarTileDiagnostic]
    /// False when no pixel of the sheet is fully transparent, which is the
    /// signature of an opaque (white or checkerboard) background.
    let hasTransparentBackground: Bool

    var populatedTiles: [Int] { tiles.filter(\.isPopulated).map(\.tile) }
    var issueTiles: [Int] { tiles.filter(\.hasIssue).map(\.tile) }
    var isTalkingTileOnePopulated: Bool { tiles.first?.isPopulated == true }
    /// What the strict validator would accept as-is.
    var passesContract: Bool {
        hasTransparentBackground
            && issueTiles.isEmpty
            && (kind == .expression || isTalkingTileOnePopulated)
    }
}

/// Deterministic arbitrary-square import: orientation, bounded downsampling,
/// logical 5-by-5 split, non-destructive placement, tile replacement and
/// diagnostics. The only output is a strict 1,800-pixel RGBA sheet that still
/// has to pass `SpeakerAvatarPackValidator`.
nonisolated enum SpeakerAvatarSheetNormalizer {
    static let sheetPixelSize = SpeakerAvatarSheetPolicy.sheetPixelSize
    static let gridDimension = SpeakerAvatarSheetPolicy.gridDimension
    static let tilePixelSize = SpeakerAvatarSheetPolicy.tilePixelSize
    /// Same ceiling as the strict validator: a legitimate sheet is far smaller.
    static let maximumEncodedByteCount = 64 * 1_024 * 1_024
    /// Declared pixel sides above this are refused before any decode.
    static let maximumSourcePixelSide = 8_192
    /// Below this a 5-by-5 split cannot hold a usable tile.
    static let minimumSourcePixelSide = 100
    /// Width/height may differ by this fraction and still be center-cropped.
    static let squareTolerance = 0.02
    /// Tile replacements are decoded to at most this side.
    static let maximumReplacementPixelSide = 2 * SpeakerAvatarSheetPolicy.tilePixelSize

    // MARK: Source loading

    static func loadSource(url: URL) throws -> SpeakerAvatarSheetSource {
        let didAccess = url.startAccessingSecurityScopedResource()
        defer { if didAccess { url.stopAccessingSecurityScopedResource() } }
        let values = try? url.resourceValues(forKeys: [.fileSizeKey, .isRegularFileKey])
        guard values?.isRegularFile == true else { throw SpeakerAvatarSheetNormalizerError.unreadable }
        if let size = values?.fileSize, size > maximumEncodedByteCount {
            throw SpeakerAvatarSheetNormalizerError.fileTooLarge(byteCount: size)
        }
        return try loadSource(data: Data(contentsOf: url, options: [.mappedIfSafe]))
    }

    static func loadSource(data: Data) throws -> SpeakerAvatarSheetSource {
        guard data.count <= maximumEncodedByteCount else {
            throw SpeakerAvatarSheetNormalizerError.fileTooLarge(byteCount: data.count)
        }
        guard let source = CGImageSourceCreateWithData(data as CFData, [kCGImageSourceShouldCache: false] as CFDictionary),
              CGImageSourceGetCount(source) >= 1,
              let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let declaredWidth = (properties[kCGImagePropertyPixelWidth] as? NSNumber)?.intValue,
              let declaredHeight = (properties[kCGImagePropertyPixelHeight] as? NSNumber)?.intValue,
              declaredWidth > 0, declaredHeight > 0 else {
            throw SpeakerAvatarSheetNormalizerError.unreadable
        }
        guard declaredWidth <= maximumSourcePixelSide, declaredHeight <= maximumSourcePixelSide else {
            throw SpeakerAvatarSheetNormalizerError.pixelDimensionsTooLarge(width: declaredWidth, height: declaredHeight)
        }
        let orientationValue = (properties[kCGImagePropertyOrientation] as? NSNumber)?.uint32Value ?? 1
        let orientation = CGImagePropertyOrientation(rawValue: orientationValue) ?? .up
        let swapsAxes: Bool
        switch orientation {
        case .left, .leftMirrored, .right, .rightMirrored: swapsAxes = true
        default: swapsAxes = false
        }
        let orientedWidth = swapsAxes ? declaredHeight : declaredWidth
        let orientedHeight = swapsAxes ? declaredWidth : declaredHeight
        guard min(orientedWidth, orientedHeight) >= minimumSourcePixelSide else {
            throw SpeakerAvatarSheetNormalizerError.pixelDimensionsTooSmall(width: orientedWidth, height: orientedHeight)
        }
        let difference = abs(orientedWidth - orientedHeight)
        guard Double(difference) <= Double(max(orientedWidth, orientedHeight)) * squareTolerance else {
            throw SpeakerAvatarSheetNormalizerError.notSquare(width: orientedWidth, height: orientedHeight)
        }

        // ImageIO applies the orientation and bounds the decode to the production
        // sheet size, so an 8,192-pixel source never materializes in full.
        let wasDownsampled = max(orientedWidth, orientedHeight) > sheetPixelSize
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceThumbnailMaxPixelSize: min(sheetPixelSize, max(orientedWidth, orientedHeight))
        ]
        guard let decoded = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else {
            throw SpeakerAvatarSheetNormalizerError.unreadable
        }
        let side = min(decoded.width, decoded.height)
        guard side >= minimumSourcePixelSide else {
            throw SpeakerAvatarSheetNormalizerError.pixelDimensionsTooSmall(width: decoded.width, height: decoded.height)
        }
        var image = decoded
        var wasCropped = false
        if decoded.width != decoded.height {
            let cropRect = CGRect(
                x: (decoded.width - side) / 2,
                y: (decoded.height - side) / 2,
                width: side,
                height: side
            )
            guard let cropped = decoded.cropping(to: cropRect) else {
                throw SpeakerAvatarSheetNormalizerError.unreadable
            }
            image = cropped
            wasCropped = true
        }
        // Normalize to a known RGBA layout once so every later render reads the
        // same premultiplied buffer (a JPEG source has no alpha at all).
        guard let normalized = rgbaCopy(of: image) else {
            throw SpeakerAvatarSheetNormalizerError.unreadable
        }
        return SpeakerAvatarSheetSource(
            image: normalized,
            declaredPixelWidth: declaredWidth,
            declaredPixelHeight: declaredHeight,
            orientation: orientation,
            wasDownsampled: wasDownsampled,
            wasCropped: wasCropped
        )
    }

    /// A replacement for one tile. Bounded like a sheet, oriented, downsampled
    /// to at most two tiles wide; any aspect ratio is accepted and fitted later.
    static func loadTileReplacement(url: URL) throws -> CGImage {
        let didAccess = url.startAccessingSecurityScopedResource()
        defer { if didAccess { url.stopAccessingSecurityScopedResource() } }
        let values = try? url.resourceValues(forKeys: [.fileSizeKey, .isRegularFileKey])
        guard values?.isRegularFile == true else { throw SpeakerAvatarSheetNormalizerError.unreadable }
        if let size = values?.fileSize, size > maximumEncodedByteCount {
            throw SpeakerAvatarSheetNormalizerError.fileTooLarge(byteCount: size)
        }
        return try loadTileReplacement(data: Data(contentsOf: url, options: [.mappedIfSafe]))
    }

    static func loadTileReplacement(data: Data) throws -> CGImage {
        guard data.count <= maximumEncodedByteCount else {
            throw SpeakerAvatarSheetNormalizerError.fileTooLarge(byteCount: data.count)
        }
        guard let source = CGImageSourceCreateWithData(data as CFData, [kCGImageSourceShouldCache: false] as CFDictionary),
              CGImageSourceGetCount(source) >= 1,
              let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let width = (properties[kCGImagePropertyPixelWidth] as? NSNumber)?.intValue,
              let height = (properties[kCGImagePropertyPixelHeight] as? NSNumber)?.intValue,
              width > 0, height > 0 else {
            throw SpeakerAvatarSheetNormalizerError.unreadable
        }
        guard width <= maximumSourcePixelSide, height <= maximumSourcePixelSide else {
            throw SpeakerAvatarSheetNormalizerError.pixelDimensionsTooLarge(width: width, height: height)
        }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceThumbnailMaxPixelSize: maximumReplacementPixelSide
        ]
        guard let decoded = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary),
              let normalized = rgbaCopy(of: decoded) else {
            throw SpeakerAvatarSheetNormalizerError.unreadable
        }
        return normalized
    }

    // MARK: Rendering

    /// Renders the strict production sheet. Each logical source cell is drawn
    /// into its 360-pixel production cell with the adjustment applied about the
    /// cell center and clipped to the cell, so nothing bleeds into a neighbor.
    /// A replacement is aspect-fitted into its cell and ignores the adjustment.
    static func render(
        source: SpeakerAvatarSheetSource?,
        adjustment: SpeakerAvatarSheetAdjustment,
        replacements: [Int: CGImage] = [:],
        outputSide: Int = SpeakerAvatarSheetPolicy.sheetPixelSize
    ) throws -> CGImage {
        guard outputSide > 0, outputSide % gridDimension == 0 else {
            throw SpeakerAvatarSheetNormalizerError.renderFailed
        }
        let adjustment = adjustment.clamped
        guard let context = CGContext(
            data: nil,
            width: outputSide,
            height: outputSide,
            bitsPerComponent: 8,
            bytesPerRow: outputSide * 4,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue
        ) else {
            throw SpeakerAvatarSheetNormalizerError.renderFailed
        }
        context.clear(CGRect(x: 0, y: 0, width: outputSide, height: outputSide))
        context.interpolationQuality = .high
        let cell = CGFloat(outputSide) / CGFloat(gridDimension)
        let unit = cell / CGFloat(tilePixelSize)

        for tile in SpeakerAvatarTileSelection.validTileRange {
            let zeroBased = tile - 1
            let column = zeroBased % gridDimension
            let row = zeroBased / gridDimension
            // Core Graphics draws with a bottom-left origin; tile rows count from the top.
            let cellRect = CGRect(
                x: CGFloat(column) * cell,
                y: CGFloat(outputSide) - CGFloat(row + 1) * cell,
                width: cell,
                height: cell
            )
            context.saveGState()
            context.clip(to: cellRect)
            if let replacement = replacements[tile] {
                let fit = min(cell / CGFloat(replacement.width), cell / CGFloat(replacement.height))
                let size = CGSize(width: CGFloat(replacement.width) * fit, height: CGFloat(replacement.height) * fit)
                context.draw(replacement, in: CGRect(
                    x: cellRect.midX - size.width / 2,
                    y: cellRect.midY - size.height / 2,
                    width: size.width,
                    height: size.height
                ))
            } else if let source {
                // Map the whole source so that its logical cell lands on this
                // production cell, scaled about the cell center and offset.
                let sourceCell = CGFloat(source.logicalCellSide)
                let scale = (cell / sourceCell) * CGFloat(adjustment.scale)
                let drawnSide = CGFloat(source.pixelSide) * scale
                let center = CGPoint(
                    x: cellRect.midX + CGFloat(adjustment.offsetX) * unit,
                    y: cellRect.midY - CGFloat(adjustment.offsetY) * unit
                )
                // Only this logical cell's pixels may appear: clip to where the
                // source cell lands, so shrinking never reveals a neighbor.
                let mappedSide = sourceCell * scale
                context.clip(to: cellRect.intersection(CGRect(
                    x: center.x - mappedSide / 2,
                    y: center.y - mappedSide / 2,
                    width: mappedSide,
                    height: mappedSide
                )))
                // Center of this logical cell inside the scaled source, measured
                // from the source's bottom-left corner in drawing space.
                let sourceCenterX = (CGFloat(column) + 0.5) * sourceCell * scale
                let sourceCenterY = drawnSide - (CGFloat(row) + 0.5) * sourceCell * scale
                context.draw(source.image, in: CGRect(
                    x: center.x - sourceCenterX,
                    y: center.y - sourceCenterY,
                    width: drawnSide,
                    height: drawnSide
                ))
            }
            context.restoreGState()
        }
        guard let image = context.makeImage() else {
            throw SpeakerAvatarSheetNormalizerError.renderFailed
        }
        return image
    }

    static func pngData(_ image: CGImage) -> Data? {
        let data = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(data, UTType.png.identifier as CFString, 1, nil) else {
            return nil
        }
        CGImageDestinationAddImage(destination, image, nil)
        guard CGImageDestinationFinalize(destination) else { return nil }
        return data as Data
    }

    // MARK: Diagnostics

    /// Inspects a rendered production sheet. The sheet must be exactly 1,800
    /// pixels square; anything else is reported as a single unreadable result.
    static func diagnostics(of sheet: CGImage, kind: SpeakerAvatarPackKind) throws -> SpeakerAvatarSheetDiagnostics {
        guard sheet.width == sheetPixelSize, sheet.height == sheetPixelSize,
              let pixels = rgbaPixels(of: sheet) else {
            throw SpeakerAvatarSheetNormalizerError.renderFailed
        }
        let side = sheetPixelSize
        let threshold = SpeakerAvatarSheetPolicy.visibleAlphaThreshold
        let center = Double(tilePixelSize) / 2
        let radiusSquared = SpeakerAvatarSheetPolicy.safeRadius * SpeakerAvatarSheetPolicy.safeRadius
        var transparentPixels = 0
        var tiles: [SpeakerAvatarTileDiagnostic] = []
        tiles.reserveCapacity(gridDimension * gridDimension)

        for tile in SpeakerAvatarTileSelection.validTileRange {
            let zeroBased = tile - 1
            let column = zeroBased % gridDimension
            let row = zeroBased / gridDimension
            let originX = column * tilePixelSize
            let originY = row * tilePixelSize
            var minX = Int.max, minY = Int.max, maxX = -1, maxY = -1
            var touchesEdge = false
            var exceedsCircle = false
            for y in 0..<tilePixelSize {
                let rowOffset = (originY + y) * side * 4
                for x in 0..<tilePixelSize {
                    let alpha = pixels[rowOffset + (originX + x) * 4 + 3]
                    if alpha == 0 { transparentPixels += 1 }
                    guard alpha > threshold else { continue }
                    minX = min(minX, x); maxX = max(maxX, x)
                    minY = min(minY, y); maxY = max(maxY, y)
                    if x < 2 || y < 2 || x >= tilePixelSize - 2 || y >= tilePixelSize - 2 {
                        touchesEdge = true
                    }
                    if !exceedsCircle {
                        let dx = Double(x) + 0.5 - center
                        let dy = Double(y) + 0.5 - center
                        if dx * dx + dy * dy > radiusSquared { exceedsCircle = true }
                    }
                }
            }
            let populated = maxX >= 0
            tiles.append(SpeakerAvatarTileDiagnostic(
                tile: tile,
                isPopulated: populated,
                touchesCellEdge: populated && touchesEdge,
                exceedsSafeCircle: populated && exceedsCircle,
                subjectMinX: populated ? minX : 0,
                subjectMinY: populated ? minY : 0,
                subjectMaxX: populated ? maxX : -1,
                subjectMaxY: populated ? maxY : -1
            ))
        }
        return SpeakerAvatarSheetDiagnostics(
            kind: kind,
            tiles: tiles,
            hasTransparentBackground: transparentPixels > 0
        )
    }

    // MARK: Pixel helpers

    static func rgbaCopy(of image: CGImage) -> CGImage? {
        guard image.width > 0, image.height > 0,
              let context = CGContext(
                  data: nil,
                  width: image.width,
                  height: image.height,
                  bitsPerComponent: 8,
                  bytesPerRow: image.width * 4,
                  space: CGColorSpaceCreateDeviceRGB(),
                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue
              ) else { return nil }
        context.clear(CGRect(x: 0, y: 0, width: image.width, height: image.height))
        context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
        return context.makeImage()
    }

    static func rgbaPixels(of image: CGImage) -> [UInt8]? {
        let bytesPerRow = image.width * 4
        var pixels = [UInt8](repeating: 0, count: bytesPerRow * image.height)
        let rendered = pixels.withUnsafeMutableBytes { buffer -> Bool in
            guard let base = buffer.baseAddress,
                  let context = CGContext(
                      data: base,
                      width: image.width,
                      height: image.height,
                      bitsPerComponent: 8,
                      bytesPerRow: bytesPerRow,
                      space: CGColorSpaceCreateDeviceRGB(),
                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue
                  ) else { return false }
            context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
            return true
        }
        return rendered ? pixels : nil
    }
}
