import CoreGraphics
import Foundation
import ImageIO
import Testing
@testable import Taption

/// FEAT-022 item 1 (`AVTPCK1104`): arbitrary-square import and normalization.
@Suite(.serialized)
struct SpeakerAvatarSheetNormalizerTests {
    private typealias Sheets = SpeakerAvatarTestSheets

    @Test func anArbitrarySquareSheetBecomesAStrictValidatedSheetWithTheSameTiles() throws {
        for side in [500, 1_024, 1_800, 2_048, 3_000] {
            let image = try Sheets.squareSheet(side: side, tiles: [1, 7, 13, 25])
            let source = try SpeakerAvatarSheetNormalizer.loadSource(data: Sheets.pngData(image))
            #expect(source.pixelSide == min(side, 1_800), "side \(side)")
            #expect(source.wasDownsampled == (side > 1_800))
            let rendered = try SpeakerAvatarSheetNormalizer.render(source: source, adjustment: .identity)
            #expect(rendered.width == 1_800 && rendered.height == 1_800)
            let diagnostics = try SpeakerAvatarSheetNormalizer.diagnostics(of: rendered, kind: .talking)
            #expect(diagnostics.populatedTiles == [1, 7, 13, 25], "side \(side)")
            #expect(diagnostics.issueTiles.isEmpty)
            #expect(diagnostics.hasTransparentBackground)
            #expect(diagnostics.passesContract)
            let png = try #require(SpeakerAvatarSheetNormalizer.pngData(rendered))
            let validated = try SpeakerAvatarPackValidator.validate(data: png, kind: .talking)
            #expect(validated.occupiedTiles == [1, 7, 13, 25])
        }
    }

    @Test func orientationMetadataIsAppliedBeforeTheLogicalSplit() throws {
        // Only tile 1 (top-left) is drawn; rotated 90 degrees clockwise by the
        // orientation tag (`.right`) it must land in the top-right tile 5.
        let image = try Sheets.squareSheet(side: 1_000, tiles: [1])
        let source = try SpeakerAvatarSheetNormalizer.loadSource(data: Sheets.pngData(image, orientation: .right))
        #expect(source.orientation == .right)
        let rendered = try SpeakerAvatarSheetNormalizer.render(source: source, adjustment: .identity)
        let diagnostics = try SpeakerAvatarSheetNormalizer.diagnostics(of: rendered, kind: .expression)
        #expect(diagnostics.populatedTiles == [5])
    }

    @Test func scaleAndOffsetMoveEveryTileAndResetRestoresTheSource() throws {
        let image = try Sheets.squareSheet(side: 1_200, tiles: [1, 25], radiusFraction: 0.2)
        let source = try SpeakerAvatarSheetNormalizer.loadSource(data: Sheets.pngData(image))
        let identity = try SpeakerAvatarSheetNormalizer.render(source: source, adjustment: .identity)
        let base = try SpeakerAvatarSheetNormalizer.diagnostics(of: identity, kind: .talking).tiles[0]
        #expect(abs(base.subjectWidth - 144) <= 4, "radius 0.2 of a 360 cell is 72 px: \(base.subjectWidth)")

        let moved = try SpeakerAvatarSheetNormalizer.render(
            source: source,
            adjustment: SpeakerAvatarSheetAdjustment(scale: 1.5, offsetX: 40, offsetY: -30)
        )
        let movedDiagnostics = try SpeakerAvatarSheetNormalizer.diagnostics(of: moved, kind: .talking)
        let tile1 = movedDiagnostics.tiles[0]
        let tile25 = movedDiagnostics.tiles[24]
        #expect(abs(tile1.subjectWidth - 216) <= 4, "1.5x of 144: \(tile1.subjectWidth)")
        #expect(abs((tile1.subjectMinX + tile1.subjectMaxX) / 2 - 220) <= 3, "center x 180 + 40")
        #expect(abs((tile1.subjectMinY + tile1.subjectMaxY) / 2 - 150) <= 3, "center y 180 - 30")
        #expect(abs((tile25.subjectMinX + tile25.subjectMaxX) / 2 - 220) <= 3, "every tile moves together")
        #expect(movedDiagnostics.populatedTiles == [1, 25], "a shifted cell never bleeds into its neighbor")

        let reset = try SpeakerAvatarSheetNormalizer.render(source: source, adjustment: .identity)
        #expect(try SpeakerAvatarSheetNormalizer.diagnostics(of: reset, kind: .talking).tiles[0] == base)
        #expect(SpeakerAvatarSheetAdjustment(scale: 9, offsetX: -999, offsetY: .nan).clamped
            == SpeakerAvatarSheetAdjustment(scale: 2, offsetX: -180, offsetY: 0))
    }

    @Test func aTileReplacementFillsOnlyItsCellAndIgnoresTheSheetAdjustment() throws {
        let sheet = try Sheets.squareSheet(side: 900, tiles: [1, 2])
        let source = try SpeakerAvatarSheetNormalizer.loadSource(data: Sheets.pngData(sheet))
        // A wide replacement: aspect-fitted, so it spans the cell width and is
        // vertically centered without touching the cell edge.
        let replacement = try SpeakerAvatarSheetNormalizer.loadTileReplacement(
            data: Sheets.pngData(try Sheets.squareSheet(side: 400, tiles: Set(1...25), radiusFraction: 0.5))
        )
        let rendered = try SpeakerAvatarSheetNormalizer.render(
            source: source,
            adjustment: SpeakerAvatarSheetAdjustment(scale: 0.5, offsetX: 100, offsetY: 0),
            replacements: [2: replacement]
        )
        let diagnostics = try SpeakerAvatarSheetNormalizer.diagnostics(of: rendered, kind: .talking)
        #expect(diagnostics.populatedTiles == [1, 2])
        let tile1 = diagnostics.tiles[0]
        let tile2 = diagnostics.tiles[1]
        #expect(abs((tile1.subjectMinX + tile1.subjectMaxX) / 2 - 280) <= 3, "sheet tile follows the offset")
        #expect(abs((tile2.subjectMinX + tile2.subjectMaxX) / 2 - 180) <= 3, "replacement stays centered")
        #expect(tile2.subjectWidth > 300, "replacement is fitted to the cell: \(tile2.subjectWidth)")
        #expect(tile2.touchesCellEdge, "the full-cell replacement reaches the cell edge")
        #expect(diagnostics.issueTiles == [2])
    }

    @Test func diagnosticsNameCroppedTilesSafeCircleBreachesAndOpaqueBackgrounds() throws {
        // Tile 3 is pushed against its right edge; tile 9 is large enough to
        // leave the safe circle but not the cell.
        let edge = try Sheets.squareSheet(side: 1_800, tiles: [3], radiusFraction: 0.2, offsetFraction: (0.298, 0))
        let large = try Sheets.squareSheet(side: 1_800, tiles: [9], radiusFraction: 0.49)
        let combined = try SpeakerAvatarSheetNormalizer.render(
            source: try SpeakerAvatarSheetNormalizer.loadSource(data: Sheets.pngData(edge)),
            adjustment: .identity,
            replacements: [9: large.cropping(to: CGRect(x: 1_080, y: 360, width: 360, height: 360))!]
        )
        let diagnostics = try SpeakerAvatarSheetNormalizer.diagnostics(of: combined, kind: .expression)
        #expect(diagnostics.populatedTiles == [3, 9])
        #expect(diagnostics.tiles[2].touchesCellEdge)
        #expect(diagnostics.tiles[8].exceedsSafeCircle)
        #expect(!diagnostics.tiles[8].touchesCellEdge)
        #expect(diagnostics.issueTiles == [3, 9])
        #expect(!diagnostics.passesContract)

        let opaque = try Sheets.squareSheet(side: 600, tiles: [1], background: CGColor(gray: 1, alpha: 1))
        let jpegSource = try SpeakerAvatarSheetNormalizer.loadSource(data: Sheets.jpegData(opaque))
        let opaqueDiagnostics = try SpeakerAvatarSheetNormalizer.diagnostics(
            of: try SpeakerAvatarSheetNormalizer.render(source: jpegSource, adjustment: .identity),
            kind: .talking
        )
        #expect(!opaqueDiagnostics.hasTransparentBackground)
        #expect(!opaqueDiagnostics.passesContract)

        let emptyTalking = try Sheets.squareSheet(side: 600, tiles: [2])
        let emptyDiagnostics = try SpeakerAvatarSheetNormalizer.diagnostics(
            of: try SpeakerAvatarSheetNormalizer.render(
                source: try SpeakerAvatarSheetNormalizer.loadSource(data: Sheets.pngData(emptyTalking)),
                adjustment: .identity
            ),
            kind: .talking
        )
        #expect(!emptyDiagnostics.isTalkingTileOnePopulated)
        #expect(!emptyDiagnostics.passesContract)
    }

    @Test func untrustedSourcesAreBoundedBeforeDecoding() throws {
        let image = try Sheets.squareSheet(side: 300, tiles: [1])
        var oversized = try Sheets.pngData(image)
        oversized.append(Data(count: SpeakerAvatarSheetNormalizer.maximumEncodedByteCount))
        #expect(throws: SpeakerAvatarSheetNormalizerError.fileTooLarge(byteCount: oversized.count)) {
            try SpeakerAvatarSheetNormalizer.loadSource(data: oversized)
        }
        #expect(throws: SpeakerAvatarSheetNormalizerError.fileTooLarge(byteCount: oversized.count)) {
            try SpeakerAvatarSheetNormalizer.loadTileReplacement(data: oversized)
        }

        // A declared 8,200-pixel side is refused from the metadata alone (a
        // decompression bomb never reaches the RGBA decode).
        let bomb = try Self.pngDeclaring(width: 8_200, height: 8_200)
        #expect(throws: SpeakerAvatarSheetNormalizerError.pixelDimensionsTooLarge(width: 8_200, height: 8_200)) {
            try SpeakerAvatarSheetNormalizer.loadSource(data: bomb)
        }
        #expect(throws: SpeakerAvatarSheetNormalizerError.pixelDimensionsTooLarge(width: 8_200, height: 8_200)) {
            try SpeakerAvatarSheetNormalizer.loadTileReplacement(data: bomb)
        }

        #expect(throws: SpeakerAvatarSheetNormalizerError.unreadable) {
            try SpeakerAvatarSheetNormalizer.loadSource(data: Data("not an image".utf8))
        }
        #expect(throws: SpeakerAvatarSheetNormalizerError.notSquare(width: 900, height: 600)) {
            try SpeakerAvatarSheetNormalizer.loadSource(data: Sheets.pngData(try Self.rectangle(width: 900, height: 600)))
        }
        #expect(throws: SpeakerAvatarSheetNormalizerError.pixelDimensionsTooSmall(width: 60, height: 60)) {
            try SpeakerAvatarSheetNormalizer.loadSource(data: Sheets.pngData(try Sheets.squareSheet(side: 60, tiles: [1])))
        }
        // Within 2 percent of square: center-cropped instead of refused.
        let nearlySquare = try SpeakerAvatarSheetNormalizer.loadSource(
            data: Sheets.pngData(try Self.rectangle(width: 1_000, height: 990))
        )
        #expect(nearlySquare.wasCropped)
        #expect(nearlySquare.pixelSide == 990)

        // A 4,000-pixel source is decoded no larger than the production sheet.
        let big = try SpeakerAvatarSheetNormalizer.loadSource(
            data: Sheets.pngData(try Sheets.squareSheet(side: 4_000, tiles: [1]))
        )
        #expect(big.pixelSide == 1_800)
        #expect(big.wasDownsampled)
        #expect(big.declaredPixelWidth == 4_000)

        // A directory or a missing file is refused through the URL path too.
        let directory = Sheets.temporaryDirectory(prefix: "avatar-normalizer-dir")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        #expect(throws: SpeakerAvatarSheetNormalizerError.unreadable) {
            try SpeakerAvatarSheetNormalizer.loadSource(url: directory)
        }
        #expect(throws: SpeakerAvatarSheetNormalizerError.unreadable) {
            try SpeakerAvatarSheetNormalizer.loadSource(url: directory.appendingPathComponent("missing.png"))
        }
    }

    /// Compatibility: the strict 1,800 path is untouched, and a strict built-in
    /// sheet pushed through the normalizer at identity keeps every tile.
    @Test func strictBuiltInSheetsStillValidateIdenticallyAndPassThroughTheNormalizer() throws {
        for descriptor in SpeakerAvatarBuiltInPacks.all {
            for kind in SpeakerAvatarPackKind.allCases {
                let data = try Data(contentsOf: Sheets.builtInSheetURL(kind, descriptor: descriptor))
                let strict = try SpeakerAvatarPackValidator.validate(data: data, kind: kind)
                #expect(strict.occupiedTiles == Array(1...25))
                let source = try SpeakerAvatarSheetNormalizer.loadSource(data: data)
                #expect(!source.wasDownsampled && !source.wasCropped && source.orientation == .up)
                let rendered = try SpeakerAvatarSheetNormalizer.render(source: source, adjustment: .identity)
                let diagnostics = try SpeakerAvatarSheetNormalizer.diagnostics(of: rendered, kind: kind)
                #expect(diagnostics.populatedTiles == Array(1...25), "\(descriptor.displayName) \(kind)")
                #expect(diagnostics.passesContract, "\(descriptor.displayName) \(kind): \(diagnostics.issueTiles)")
            }
        }
        // A sheet of the wrong size is still rejected by the strict validator.
        #expect(throws: SpeakerAvatarPackValidationError.invalidDimensions(.talking, width: 1_000, height: 1_000)) {
            try SpeakerAvatarPackValidator.validate(
                data: Sheets.pngData(try Sheets.squareSheet(side: 1_000, tiles: [1])),
                kind: .talking
            )
        }
    }

    /// End to end: a normalized arbitrary square imports through the existing
    /// image-sheet route and gets the usual content-fingerprint identity.
    @Test func normalizedSheetImportsThroughTheImageSheetStoreWithAFingerprintVersion() throws {
        let root = Sheets.temporaryDirectory(prefix: "avatar-normalizer-import")
        defer { try? FileManager.default.removeItem(at: root) }
        let packStore = SpeakerAvatarPackStore(baseDirectoryURL: root.appendingPathComponent("packs"))
        let sheetStore = Sheets.makeImageSheetStore(root: root.appendingPathComponent("Avatars"), packStore: packStore)
        let source = try SpeakerAvatarSheetNormalizer.loadSource(
            data: Sheets.pngData(try Sheets.squareSheet(side: 1_234, tiles: Set(1...25)))
        )
        let rendered = try SpeakerAvatarSheetNormalizer.render(source: source, adjustment: .identity)
        let png = try #require(SpeakerAvatarSheetNormalizer.pngData(rendered))
        let talkingURL = try Sheets.write(png, named: "talking.png", in: root.appendingPathComponent("draft"))
        let manifest = try sheetStore.importPack(talkingURL: talkingURL, displayName: "Square Friend")
        #expect(manifest.character.isImported)
        #expect(manifest.character.characterID.hasPrefix("image-sheet-"))
        #expect(manifest.character.versionID == manifest.sourceFingerprint)
        #expect(manifest.talkingTiles == Array(1...25))
        #expect(manifest.expressionTiles.isEmpty)
        #expect(packStore.hasPack(for: manifest.character))
    }

    // MARK: Helpers

    private static func rectangle(width: Int, height: Int) throws -> CGImage {
        let context = try #require(CGContext(
            data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue
        ))
        context.clear(CGRect(x: 0, y: 0, width: width, height: height))
        context.setFillColor(CGColor(red: 0.2, green: 0.6, blue: 0.9, alpha: 1))
        context.fillEllipse(in: CGRect(x: 20, y: 20, width: 60, height: 60))
        return try #require(context.makeImage())
    }

    /// A genuine 8,200-pixel gray PNG (one byte per pixel while encoding, a few
    /// kilobytes on disk): its declared dimensions alone must refuse it before
    /// any RGBA decode. ImageIO itself reports no dimensions for a PNG or JPEG
    /// whose header disagrees with its data, so a header-only forgery is
    /// already unreadable.
    private static func pngDeclaring(width: Int, height: Int) throws -> Data {
        let context = try #require(CGContext(
            data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width,
            space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue
        ))
        context.setFillColor(CGColor(gray: 1, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        return try Sheets.pngData(try #require(context.makeImage()))
    }
}
