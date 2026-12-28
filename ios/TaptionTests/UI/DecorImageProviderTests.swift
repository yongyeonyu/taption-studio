import CoreGraphics
import FinalierDecorKit
import Foundation
import ImageIO
import UIKit
import Testing
@testable import Taption

struct DecorImageProviderTests {
    @MainActor @Test func menuGlyphsAreBoundedWithoutReducingPlaybackResolution() throws {
        for key in Set(DecorEmojiPack.stickerCategories.map(\.glyphAsset) + DecorEmojiPack.characters) {
            let thumbnail = try #require(DecorEmojiGlyphCache.image(asset: key)?.cgImage)
            #expect(max(thumbnail.width, thumbnail.height) <= 144)
        }
        let original = try #require(DecorImageProvider.shared.image(
            for: .bundled(pack: "studio", asset: "lines_clean_00"), elapsedFrames: 0, framesPerSecond: 30))
        #expect(original.width == 512)
    }

    private func makeDirectory() throws -> URL {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(
            at: directory.appendingPathComponent(DecorImageProvider.projectDirectoryName),
            withIntermediateDirectories: true
        )
        return directory
    }

    private func writeImage(to url: URL) throws {
        let context = try #require(CGContext(
            data: nil, width: 16, height: 16, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ))
        let image = try #require(context.makeImage())
        let destination = try #require(CGImageDestinationCreateWithURL(url as CFURL, "public.png" as CFString, 1, nil))
        CGImageDestinationAddImage(destination, image, nil)
        #expect(CGImageDestinationFinalize(destination))
    }

    @Test func missingStickerCanArriveAfterFirstLookup() throws {
        let directory = try makeDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let provider = DecorImageProvider()
        provider.setProjectDirectory(directory)
        let source = DecorImageSticker.Source.blob(sha256: "aa", byteSize: 1, typeIdentifier: "public.png")
        #expect(provider.image(for: source, elapsedFrames: 0, framesPerSecond: 30) == nil)
        try writeImage(to: #require(provider.url(for: source)))
        #expect(provider.image(for: source, elapsedFrames: 1, framesPerSecond: 30) != nil)
    }

    @Test func decodedByteLimitEvictsOldestImageAndProjectSwitchClearsCache() throws {
        let directory = try makeDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let first = DecorImageSticker.Source.blob(sha256: "aa", byteSize: 1, typeIdentifier: "public.png")
        let second = DecorImageSticker.Source.blob(sha256: "bb", byteSize: 1, typeIdentifier: "public.png")
        let probe = DecorImageProvider()
        probe.setProjectDirectory(directory)
        let firstURL = try #require(probe.url(for: first))
        let secondURL = try #require(probe.url(for: second))
        try writeImage(to: firstURL)
        try writeImage(to: secondURL)
        let sample = try #require(probe.image(for: first, elapsedFrames: 0, framesPerSecond: 30))
        let provider = DecorImageProvider(decodedByteLimit: sample.bytesPerRow * sample.height)
        provider.setProjectDirectory(directory)
        #expect(provider.image(for: first, elapsedFrames: 0, framesPerSecond: 30) != nil)
        #expect(provider.image(for: second, elapsedFrames: 0, framesPerSecond: 30) != nil)
        try FileManager.default.removeItem(at: firstURL)
        try FileManager.default.removeItem(at: secondURL)
        #expect(provider.image(for: first, elapsedFrames: 1, framesPerSecond: 30) == nil)
        #expect(provider.image(for: second, elapsedFrames: 1, framesPerSecond: 30) != nil)
        provider.setProjectDirectory(nil)
        provider.setProjectDirectory(directory)
        #expect(provider.image(for: second, elapsedFrames: 2, framesPerSecond: 30) == nil)
    }
}
