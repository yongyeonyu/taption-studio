import CoreGraphics
import Foundation

/// Read-only adapter from a LumaFusion project into Taption's frame-based edit
/// model. Plain `.lfarchive` files restore timeline/caption data; store-ZIP
/// `.lfpackage` files additionally materialize their bundled media into a
/// private temporary directory so playback can attach without touching the
/// selected source package.
nonisolated enum LumaFusionProjectImport {
    enum ImportError: LocalizedError {
        case unsupportedType
        case invalidArchive
        case unsupportedPackageCompression
        case missingProjectArchive

        var errorDescription: String? {
            switch self {
            case .unsupportedType:
                return "Unsupported LumaFusion project type."
            case .invalidArchive:
                return "The LumaFusion project is invalid or unreadable."
            case .unsupportedPackageCompression:
                return "This compressed LumaFusion package is not supported yet."
            case .missingProjectArchive:
                return "The LumaFusion package does not contain a project archive."
            }
        }
    }

    struct Project: Equatable, Sendable {
        let title: String
        let fps: Double
        let resolution: CGSize
        let clips: [AISSProjectMappedClip]
        let subtitles: [SubtitleSegment]
    }

    private typealias JSONObject = [String: Any]

    static func load(from url: URL) throws -> Project {
        let payload: JSONObject
        let mediaURLsByFilename: [String: URL]
        switch url.pathExtension.lowercased() {
        case "lfarchive":
            payload = try decodeArchive(Data(contentsOf: url))
            mediaURLsByFilename = [:]
        case "lfpackage":
            let extracted = try extractStorePackage(at: url)
            payload = try decodeArchive(extracted.archiveData)
            mediaURLsByFilename = extracted.mediaURLsByFilename
        default:
            throw ImportError.unsupportedType
        }
        return reconstruct(payload, mediaURLsByFilename: mediaURLsByFilename)
    }

    private static func reconstruct(
        _ payload: JSONObject,
        mediaURLsByFilename: [String: URL] = [:]
    ) -> Project {
        let tracks = payload["tracks"] as? [JSONObject] ?? []
        let videoTrack = tracks.first {
            number($0["trackType"]) == 0 && number($0["trackOffset"]) == 0
        }
        let fps = resolvedFPS(payload: payload, videoTrack: videoTrack)
        let resolution = size(payload["resolution"]) ?? .zero
        let rawVideoClips = (videoTrack?["clips"] as? [JSONObject] ?? [])
            .sorted { time($0["trackStart"]) < time($1["trackStart"]) }

        let clips = rawVideoClips.enumerated().map { index, clip -> AISSProjectMappedClip in
            let timelineStart = max(0, time(clip["trackStart"]))
            let duration = max(1 / fps, time(clip["trackDuration"]))
            let sourceStart = max(0, sourceRangeStart(in: clip))
            let sourceDuration = max(duration, sourceRangeDuration(in: clip) ?? duration)
            let filename = mediaFilename(in: clip) ?? "LumaFusion Clip (index + 1)"
            let sourceURL = resolvedSourceURL(
                in: clip,
                filename: filename,
                mediaURLsByFilename: mediaURLsByFilename
            )
            let timelineStartFrame = FrameClockSync.frame(for: timelineStart, fps: fps, mode: .nearest)
            let durationFrames = max(1, FrameClockSync.frame(for: duration, fps: fps, mode: .nearest))
            let sourceStartFrame = FrameClockSync.frame(for: sourceStart, fps: fps, mode: .nearest)
            let clipSize = size((clip["attributes"] as? JSONObject)?["naturalSize"]) ?? resolution
            let assetIdentity = ((clip["attributes"] as? JSONObject)?["assetID"] as? String)
                ?? filename
            return AISSProjectMappedClip(
                id: "luma_clip_\(index)",
                order: index,
                kind: .video,
                sourceURL: sourceURL,
                displayName: nonEmpty(clip["title"] as? String) ?? filename,
                timelineStartFrame: timelineStartFrame,
                timelineEndFrame: timelineStartFrame + durationFrames,
                timelineStart: timelineStart,
                timelineEnd: timelineStart + duration,
                sourceFrameCount: durationFrames,
                sourceDuration: sourceDuration,
                sourceStartFrame: sourceStartFrame,
                sourceEndFrame: sourceStartFrame + durationFrames,
                sourceStart: sourceStart,
                sourceEnd: sourceStart + duration,
                fps: fps,
                sourceSize: clipSize == .zero ? nil : clipSize,
                sourceInstanceID: "luma:\(assetIdentity)"
            )
        }

        let subtitleClips = tracks
            .filter { number($0["trackType"]) == 0 && (number($0["trackOffset"]) ?? 0) > 0 }
            .flatMap { $0["clips"] as? [JSONObject] ?? [] }
            .filter { number($0["assetType"]) == 4 || $0["runtimeTitle"] != nil }
            .sorted { time($0["trackStart"]) < time($1["trackStart"]) }
        let subtitles = subtitleClips.enumerated().compactMap { index, clip -> SubtitleSegment? in
            guard let text = runtimeTitleText(in: clip)?.trimmingCharacters(in: .whitespacesAndNewlines),
                  !text.isEmpty else { return nil }
            let start = max(0, time(clip["trackStart"]))
            let duration = max(1 / fps, time(clip["trackDuration"]))
            return SubtitleSegment(index: index + 1, start: start, end: start + duration, text: text)
        }

        return Project(
            title: nonEmpty(payload["title"] as? String) ?? "LumaFusion Project",
            fps: fps,
            resolution: resolution,
            clips: clips,
            subtitles: subtitles
        )
    }

    private static func decodeArchive(_ data: Data) throws -> JSONObject {
        guard let payload = try JSONSerialization.jsonObject(with: data) as? JSONObject else {
            throw ImportError.invalidArchive
        }
        return payload
    }

    private static func resolvedFPS(payload: JSONObject, videoTrack: JSONObject?) -> Double {
        let interval = time(videoTrack?["stepTime"] ?? payload["stepTime"])
        return FrameClockSync.normalizeFPS(interval > 0 ? 1 / interval : 30)
    }

    private static func runtimeTitleText(in clip: JSONObject) -> String? {
        guard let runtimeTitle = clip["runtimeTitle"] as? JSONObject,
              let layers = runtimeTitle["layers"] as? [JSONObject] else {
            return nil
        }
        return layers.compactMap { layer -> String? in
            guard let text = layer["text"] as? JSONObject,
                  let string = text["string"] as? String,
                  !string.isEmpty,
                  string != "shape" else { return nil }
            return string
        }.last
    }

    private static func mediaFilename(in clip: JSONObject) -> String? {
        if let title = (clip["attributes"] as? JSONObject)?["title"] as? String,
           !title.isEmpty {
            return title
        }
        guard let assetURL = clip["assetURL"] as? String else { return nil }
        return assetURL.split(separator: "/").last
            .map(String.init)?
            .removingPercentEncoding
    }

    private static func resolvedSourceURL(
        in clip: JSONObject,
        filename: String,
        mediaURLsByFilename: [String: URL]
    ) -> URL? {
        if let bundled = mediaURLsByFilename[filename] {
            return bundled
        }
        let attributes = clip["attributes"] as? JSONObject
        let candidates = [
            attributes?["sourceRealPath"] as? String,
            clip["assetURL"] as? String
        ].compactMap(nonEmpty)
        for candidate in candidates {
            let url = candidate.hasPrefix("file://")
                ? URL(string: candidate)
                : URL(fileURLWithPath: candidate)
            if let url, url.isFileURL, FileManager.default.fileExists(atPath: url.path) {
                return url
            }
        }
        return nil
    }

    private static func sourceRangeStart(in clip: JSONObject) -> TimeInterval {
        guard let streams = clip["streams"] as? [JSONObject],
              let stream = streams.first(where: { number($0["mediaType"]) == 0 }),
              let range = stream["sourceRange"] as? JSONObject else { return 0 }
        return time(range["start"])
    }

    private static func sourceRangeDuration(in clip: JSONObject) -> TimeInterval? {
        guard let streams = clip["streams"] as? [JSONObject],
              let stream = streams.first(where: { number($0["mediaType"]) == 0 }),
              let range = stream["sourceRange"] as? JSONObject else { return nil }
        return time(range["duration"])
    }

    private static func time(_ value: Any?) -> TimeInterval {
        guard let object = value as? JSONObject,
              let rawValue = number(object["value"]),
              let timescale = number(object["timescale"]),
              timescale > 0 else { return 0 }
        return Double(rawValue) / Double(timescale)
    }

    private static func size(_ value: Any?) -> CGSize? {
        guard let values = value as? [Any], values.count >= 2,
              let width = number(values[0]), let height = number(values[1]) else { return nil }
        return CGSize(width: CGFloat(width), height: CGFloat(height))
    }

    private static func number(_ value: Any?) -> Int? {
        (value as? NSNumber)?.intValue ?? (value as? Int)
    }

    private static func nonEmpty(_ value: String?) -> String? {
        guard let value, !value.isEmpty else { return nil }
        return value
    }

    private struct ExtractedPackage {
        let archiveData: Data
        let mediaURLsByFilename: [String: URL]
    }

    /// Luma packages emitted by Taption and current LumaFusion exports use ZIP
    /// store entries. Stream media to disk so a long project never loads its
    /// video bytes into app memory during import.
    private static func extractStorePackage(at packageURL: URL) throws -> ExtractedPackage {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("TaptionLumaImports", isDirectory: true)
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let input = try FileHandle(forReadingFrom: packageURL)
        defer { try? input.close() }

        var archiveData: Data?
        var media: [String: URL] = [:]
        var succeeded = false
        // A malformed archive must not strand already-extracted media in tmp.
        defer { if !succeeded { try? FileManager.default.removeItem(at: root) } }
        while true {
            let signatureData = try input.read(upToCount: 4) ?? Data()
            guard signatureData.count == 4 else { break }
            let signature = uint32(signatureData, at: 0)
            if signature == 0x02014B50 || signature == 0x06054B50 { break }
            guard signature == 0x04034B50 else { throw ImportError.invalidArchive }
            let header = try input.read(upToCount: 26) ?? Data()
            guard header.count == 26 else { throw ImportError.invalidArchive }
            let flags = uint16(header, at: 2)
            let method = uint16(header, at: 4)
            let compressedSize = Int(uint32(header, at: 14))
            let filenameLength = Int(uint16(header, at: 22))
            let extraLength = Int(uint16(header, at: 24))
            guard flags & 0x0008 == 0, method == 0 else {
                throw ImportError.unsupportedPackageCompression
            }
            let nameData = try input.read(upToCount: filenameLength) ?? Data()
            guard nameData.count == filenameLength,
                  let rawName = String(data: nameData, encoding: .utf8) else {
                throw ImportError.invalidArchive
            }
            if extraLength > 0 { try input.seek(toOffset: input.offsetInFile + UInt64(extraLength)) }
            let filename = URL(fileURLWithPath: rawName).lastPathComponent
            guard !filename.isEmpty else {
                try input.seek(toOffset: input.offsetInFile + UInt64(compressedSize))
                continue
            }
            if filename.lowercased().hasSuffix(".lfarchive") {
                let data = try input.read(upToCount: compressedSize) ?? Data()
                guard data.count == compressedSize else { throw ImportError.invalidArchive }
                archiveData = data
            } else if !rawName.hasSuffix("/") {
                let outputURL = uniqueOutputURL(for: filename, in: root)
                FileManager.default.createFile(atPath: outputURL.path, contents: nil)
                let output = try FileHandle(forWritingTo: outputURL)
                defer { try? output.close() }
                var remaining = compressedSize
                while remaining > 0 {
                    let chunk = try input.read(upToCount: min(1_048_576, remaining)) ?? Data()
                    guard !chunk.isEmpty else { throw ImportError.invalidArchive }
                    try output.write(contentsOf: chunk)
                    remaining -= chunk.count
                }
                media[filename] = outputURL
            } else {
                try input.seek(toOffset: input.offsetInFile + UInt64(compressedSize))
            }
        }
        guard let archiveData else { throw ImportError.missingProjectArchive }
        succeeded = true
        return ExtractedPackage(archiveData: archiveData, mediaURLsByFilename: media)
    }

    private static func uniqueOutputURL(for filename: String, in directory: URL) -> URL {
        let proposed = directory.appendingPathComponent(filename)
        guard FileManager.default.fileExists(atPath: proposed.path) else { return proposed }
        return directory.appendingPathComponent("\(UUID().uuidString)-\(filename)")
    }

    private static func uint16(_ data: Data, at offset: Int) -> UInt16 {
        UInt16(data[offset]) | (UInt16(data[offset + 1]) << 8)
    }

    private static func uint32(_ data: Data, at offset: Int) -> UInt32 {
        UInt32(data[offset])
            | (UInt32(data[offset + 1]) << 8)
            | (UInt32(data[offset + 2]) << 16)
            | (UInt32(data[offset + 3]) << 24)
    }
}
