import CoreGraphics
import Foundation
import ImageIO
import Testing
import UIKit
import UniformTypeIdentifiers
@testable import Taption

/// Shared fixtures for the FEAT-022 avatar tests (`AVTPCK1104`): synthetic
/// square sheets of any side, orientation-tagged PNGs and the built-in packs.
enum SpeakerAvatarTestSheets {
    static func temporaryDirectory(prefix: String) -> URL {
        FileManager.default.temporaryDirectory.appendingPathComponent(
            "\(prefix)-\(UUID().uuidString)",
            isDirectory: true
        )
    }

    static func builtInAvatarDirectoryURL() -> URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("Taption/Resources/BuiltInAvatars/png", isDirectory: true)
    }

    static func builtInSheetURL(
        _ kind: SpeakerAvatarPackKind,
        descriptor: SpeakerAvatarPackDescriptor = SpeakerAvatarBuiltInPacks.tapti
    ) -> URL {
        let filename = (kind == .talking
            ? descriptor.talkingResourceName
            : descriptor.expressionResourceName) + ".png"
        return builtInAvatarDirectoryURL().appendingPathComponent(filename)
    }

    static func makeImageSheetStore(root: URL, packStore: SpeakerAvatarPackStore) -> SpeakerAvatarImageSheetStore {
        let builtInDirectory = builtInAvatarDirectoryURL()
        return SpeakerAvatarImageSheetStore(
            rootDirectoryURL: root,
            packStore: packStore,
            legacyRootDirectoryURL: nil,
            bundledSheetURL: { descriptor, kind in
                let resourceName = kind == .talking
                    ? descriptor.talkingResourceName
                    : descriptor.expressionResourceName
                return builtInDirectory.appendingPathComponent(resourceName + ".png")
            }
        )
    }

    /// A square sheet of any side with one filled circle per listed tile,
    /// centered in each logical cell with `radiusFraction` of the cell side.
    /// `background` nil keeps the sheet transparent.
    static func squareSheet(
        side: Int,
        tiles: Set<Int> = Set(1...25),
        radiusFraction: Double = 0.2,
        offsetFraction: (x: Double, y: Double) = (0, 0),
        background: CGColor? = nil,
        color: CGColor = CGColor(red: 0.9, green: 0.2, blue: 0.4, alpha: 1)
    ) throws -> CGImage {
        let context = try #require(CGContext(
            data: nil,
            width: side,
            height: side,
            bitsPerComponent: 8,
            bytesPerRow: side * 4,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue
        ))
        context.clear(CGRect(x: 0, y: 0, width: side, height: side))
        if let background {
            context.setFillColor(background)
            context.fill(CGRect(x: 0, y: 0, width: side, height: side))
        }
        context.setFillColor(color)
        let grid = SpeakerAvatarPackManifest.gridDimension
        let cell = Double(side) / Double(grid)
        for tile in tiles where SpeakerAvatarTileSelection.validTileRange.contains(tile) {
            let column = (tile - 1) % grid
            let row = (tile - 1) / grid
            let quartzRow = grid - 1 - row
            let radius = cell * radiusFraction
            let centerX = (Double(column) + 0.5 + offsetFraction.x) * cell
            let centerY = (Double(quartzRow) + 0.5 - offsetFraction.y) * cell
            context.fillEllipse(in: CGRect(
                x: centerX - radius, y: centerY - radius, width: radius * 2, height: radius * 2
            ))
        }
        return try #require(context.makeImage())
    }

    static func pngData(_ image: CGImage, orientation: CGImagePropertyOrientation? = nil) throws -> Data {
        let data = NSMutableData()
        let destination = try #require(CGImageDestinationCreateWithData(data, UTType.png.identifier as CFString, 1, nil))
        var properties: [CFString: Any] = [:]
        if let orientation { properties[kCGImagePropertyOrientation] = orientation.rawValue }
        CGImageDestinationAddImage(destination, image, properties as CFDictionary)
        #expect(CGImageDestinationFinalize(destination))
        return data as Data
    }

    static func jpegData(_ image: CGImage) throws -> Data {
        try #require(UIImage(cgImage: image).jpegData(compressionQuality: 0.9))
    }

    static func write(_ data: Data, named name: String, in directory: URL) throws -> URL {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let url = directory.appendingPathComponent(name)
        try data.write(to: url, options: .atomic)
        return url
    }

    /// Alpha at a production-sheet pixel (top-left origin).
    static func alpha(of image: CGImage, x: Int, y: Int) throws -> UInt8 {
        let pixels = try #require(SpeakerAvatarSheetNormalizer.rgbaPixels(of: image))
        return pixels[(y * image.width + x) * 4 + 3]
    }

    static func decodePNG(_ data: Data) throws -> CGImage {
        let source = try #require(CGImageSourceCreateWithData(data as CFData, nil))
        return try #require(CGImageSourceCreateImageAtIndex(source, 0, nil))
    }
}
