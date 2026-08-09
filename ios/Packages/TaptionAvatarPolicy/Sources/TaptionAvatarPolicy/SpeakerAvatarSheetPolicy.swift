public enum SpeakerAvatarSheetInspectionError: Error, Equatable, Sendable {
    case invalidDimensions(width: Int, height: Int)
    case invalidAlphaBuffer
    case missingRequiredTile(SpeakerAvatarPackKind, tile: Int)
    case artworkOutsideSafeArea(SpeakerAvatarPackKind, tile: Int)
}

public enum SpeakerAvatarSheetPolicy {
    public static let sheetPixelSize = 1_800
    public static let gridDimension = 5
    public static let tilePixelSize = 360
    public static let safeRadius = 174.0
    public static let visibleAlphaThreshold: UInt8 = 4

    /// Inspects alpha bytes from a decoded image without depending on an image
    /// framework. Blank cells remain valid; Talking tile 1 is the sole required
    /// cell so static and partial packs share the same contract.
    public static func occupiedTiles(
        alphaBytes: [UInt8],
        pixelWidth: Int,
        pixelHeight: Int,
        bytesPerRow: Int,
        kind: SpeakerAvatarPackKind
    ) throws -> [Int] {
        guard pixelWidth == sheetPixelSize,
              pixelHeight == sheetPixelSize else {
            throw SpeakerAvatarSheetInspectionError.invalidDimensions(
                width: pixelWidth,
                height: pixelHeight
            )
        }
        guard bytesPerRow >= pixelWidth,
              alphaBytes.count >= bytesPerRow * pixelHeight else {
            throw SpeakerAvatarSheetInspectionError.invalidAlphaBuffer
        }

        var occupiedTiles: [Int] = []
        for tileIndex in 0..<(gridDimension * gridDimension) {
            let column = tileIndex % gridDimension
            let row = tileIndex / gridDimension
            let originX = column * tilePixelSize
            let originY = row * tilePixelSize
            let center = Double(tilePixelSize) / 2.0
            var hasVisiblePixel = false
            var leavesSafeArea = false

            for y in 0..<tilePixelSize {
                let globalY = originY + y
                for x in 0..<tilePixelSize {
                    let alpha = alphaBytes[(globalY * bytesPerRow) + originX + x]
                    guard alpha > visibleAlphaThreshold else { continue }
                    hasVisiblePixel = true
                    let dx = Double(x) + 0.5 - center
                    let dy = Double(y) + 0.5 - center
                    if (dx * dx) + (dy * dy) > safeRadius * safeRadius {
                        leavesSafeArea = true
                        break
                    }
                }
                if leavesSafeArea { break }
            }

            guard hasVisiblePixel else { continue }
            occupiedTiles.append(tileIndex + 1)
            guard !leavesSafeArea else {
                throw SpeakerAvatarSheetInspectionError.artworkOutsideSafeArea(
                    kind,
                    tile: tileIndex + 1
                )
            }
        }

        if kind == .talking, !occupiedTiles.contains(1) {
            throw SpeakerAvatarSheetInspectionError.missingRequiredTile(.talking, tile: 1)
        }
        return occupiedTiles
    }
}
