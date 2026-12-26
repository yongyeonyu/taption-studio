import CoreGraphics
import FinalierDecorKit
import Foundation
import ImageIO

/// TXTDCR1205: decoded pictures for sticker items, shared by the preview and
/// the export so both draw the same image. Bundled packs come from the app
/// bundle; a project's own pictures come from its working directory.
nonisolated final class DecorImageProvider: @unchecked Sendable {
    static let shared = DecorImageProvider()
    static let bundledDirectoryName = "DecorPacks"
    static let projectDirectoryName = "decor"

    private let lock = NSLock()
    private var frames: [String: (images: [CGImage], cost: Int)] = [:]
    private let decodedByteLimit: Int
    private var decodedBytes = 0
    private var directoryGeneration = 0
    private var order: [String] = []
    private var projectDirectory: URL?
    private let limit = 96

    init(decodedByteLimit: Int = 64 * 1_024 * 1_024) {
        self.decodedByteLimit = max(0, decodedByteLimit)
    }

    /// The working directory of the open project, or nil when none is open.
    func setProjectDirectory(_ url: URL?) {
        lock.lock()
        defer { lock.unlock() }
        guard projectDirectory != url else { return }
        projectDirectory = url
        directoryGeneration &+= 1
        decodedBytes = 0
        frames.removeAll()
        order.removeAll()
    }

    static func bundledFileName(pack: String, asset: String) -> String {
        "decor_\(pack)_\(asset)"
    }

    static func projectFileName(sha256: String, typeIdentifier: String) -> String {
        let ext: String = switch typeIdentifier {
        case "com.compuserve.gif": "gif"
        case "public.jpeg": "jpg"
        case "public.heic": "heic"
        case "org.webmproject.webp": "webp"
        default: "png"
        }
        return "\(sha256).\(ext)"
    }

    func url(for source: DecorImageSticker.Source) -> URL? {
        switch source {
        case .bundled(let pack, let asset):
            let safe = { (text: String) in text.allSatisfy { $0.isLetter || $0.isNumber || $0 == "-" || $0 == "_" } }
            guard safe(pack), safe(asset) else { return nil }
            // The bundle may keep the pack folder or flatten it.
            let name = Self.bundledFileName(pack: pack, asset: asset)
            return Bundle.main.url(
                forResource: name, withExtension: "png", subdirectory: "\(Self.bundledDirectoryName)/\(pack)"
            ) ?? Bundle.main.url(forResource: name, withExtension: "png")
        case .blob(let sha256, _, let typeIdentifier):
            guard sha256.allSatisfy(\.isHexDigit) else { return nil }
            lock.lock()
            let directory = projectDirectory
            lock.unlock()
            return directory?
                .appendingPathComponent(Self.projectDirectoryName, isDirectory: true)
                .appendingPathComponent(Self.projectFileName(sha256: sha256, typeIdentifier: typeIdentifier))
        }
    }

    /// The picture for an item; `elapsedFrames` picks the frame of an animated
    /// one (it loops), given the project frame rate.
    func image(for source: DecorImageSticker.Source, elapsedFrames: Int, framesPerSecond: Double) -> CGImage? {
        lock.lock()
        let generation = directoryGeneration
        lock.unlock()
        guard let url = url(for: source) else { return nil }
        let key = url.path
        lock.lock()
        let cached = frames[key]?.images
        lock.unlock()
        let decoded = cached ?? Self.decode(url)
        // A project blob may still be arriving. Retry misses on the next request.
        guard !decoded.isEmpty else { return nil }
        if cached == nil {
            // Both dimensions and frame count are capped by decode(_:).
            let cost = decoded.reduce(0) { $0 + $1.bytesPerRow * $1.height }
            lock.lock()
            if directoryGeneration == generation, frames[key] == nil, cost <= decodedByteLimit {
                while order.count >= limit || decodedBytes > decodedByteLimit - cost {
                    if let removed = frames.removeValue(forKey: order.removeFirst()) {
                        decodedBytes -= removed.cost
                    }
                }
                frames[key] = (decoded, cost)
                decodedBytes += cost
                order.append(key)
            }
            lock.unlock()
        }
        guard decoded.count > 1 else { return decoded[0] }
        // Animated stickers are sampled at 10 pictures a second of project
        // time, a pure function of the frame, so preview and export agree.
        let step = max(1, Int((max(1, framesPerSecond) / 10).rounded()))
        return decoded[(max(0, elapsedFrames) / step) % decoded.count]
    }

    private static func decode(_ url: URL) -> [CGImage] {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return [] }
        // Bounded: a long GIF keeps its first frames, a huge photo is downsized.
        let count = min(CGImageSourceGetCount(source), 60)
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: count > 1 ? 512 : 2_048,
        ]
        return (0..<count).compactMap {
            CGImageSourceCreateThumbnailAtIndex(source, $0, options as CFDictionary)
        }
    }
}
