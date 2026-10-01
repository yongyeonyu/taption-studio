import AVFoundation
import CoreMedia
import Foundation
import TaptionWebMCodecs

nonisolated struct MediaCompatibilityInspection: Equatable, Sendable {
    let codec: MediaCodecVideoCodec
    let codecFourCC: String
    let durationSeconds: Double
    let width: Int
    let height: Int
    let framesPerSecond: Double
    let hasAudio: Bool
    let audioChannels: Int?
    let audioSampleRate: Int?
}

nonisolated enum MediaCompatibilityInspector {
    enum InspectionError: Error {
        case videoTrackMissing
        case webMOpenFailed(String)
    }

    static func inspect(url: URL) async throws -> MediaCompatibilityInspection {
        if MediaContainerSniffer.isMatroska(at: url) {
            return try inspectWebM(url: url)
        }
        let asset = CameraProxyVideoAsset.make(url: url)
        guard let video = try await asset.loadTracks(withMediaType: .video).first else {
            throw InspectionError.videoTrackMissing
        }
        let formatDescription = try await video.load(.formatDescriptions).first
        let codecType = formatDescription.map(CMFormatDescriptionGetMediaSubType) ?? 0
        let dimensions = formatDescription.map(CMVideoFormatDescriptionGetDimensions)
        let duration = try await asset.load(.duration)
        let nominalFrameRate = try await video.load(.nominalFrameRate)
        let minimumFrameDuration = try await video.load(.minFrameDuration)
        let resolvedFPS = nominalFrameRate > 0
            ? FrameTimeQuantizer.normalizeFPS(Double(nominalFrameRate))
            : FrameTimeQuantizer.framesPerSecond(
                forFrameDuration: minimumFrameDuration,
                fallback: 0
            )

        let audio = try await asset.loadTracks(withMediaType: .audio).first
        let audioDescription = try await audio?.load(.formatDescriptions).first
        let audioStreamDescription = audioDescription.flatMap {
            CMAudioFormatDescriptionGetStreamBasicDescription($0)?.pointee
        }

        return MediaCompatibilityInspection(
            codec: codec(fromFourCC: Int(codecType)),
            codecFourCC: preferredFourCCString(for: Int(codecType)),
            durationSeconds: max(FrameTimeQuantizer.seconds(from: duration), 0),
            width: Int(dimensions?.width ?? 0),
            height: Int(dimensions?.height ?? 0),
            framesPerSecond: resolvedFPS,
            hasAudio: audio != nil,
            audioChannels: audioStreamDescription.map { Int($0.mChannelsPerFrame) },
            audioSampleRate: audioStreamDescription.map { Int($0.mSampleRate.rounded()) }
        )
    }

    private static func inspectWebM(url: URL) throws -> MediaCompatibilityInspection {
        var info = TaptionWebMMediaInfo()
        let decoder = url.path.withCString {
            taption_webm_decoder_open($0, &info)
        }
        guard let decoder else {
            throw InspectionError.webMOpenFailed(
                "\(url.lastPathComponent): \(String(cString: taption_webm_last_open_error()))"
            )
        }
        defer { taption_webm_decoder_close(decoder) }
        let codec: MediaCodecVideoCodec = switch info.videoCodec {
        case 1: .av1
        case 8: .vp8
        case 9: .vp9
        default: .unknown
        }
        let codecFourCC: String = switch codec {
        case .av1: "av01"
        case .vp8: "VP80"
        case .vp9: "VP90"
        default: ""
        }
        return MediaCompatibilityInspection(
            codec: codec,
            codecFourCC: codecFourCC,
            durationSeconds: max(Double(info.durationNanoseconds) / 1_000_000_000, 0),
            width: Int(info.width),
            height: Int(info.height),
            framesPerSecond: max(info.framesPerSecond, 0),
            hasAudio: info.audioCodec != 0,
            audioChannels: info.audioChannels > 0 ? Int(info.audioChannels) : nil,
            audioSampleRate: info.audioSampleRate > 0 ? Int(info.audioSampleRate) : nil
        )
    }

    static func codec(fromFourCC rawValue: Int) -> MediaCodecVideoCodec {
        for candidate in fourCCCandidates(for: rawValue) {
            let codec = MediaCodecVideoCodec.from(label: candidate)
            if codec != .unknown {
                return codec
            }
        }
        return .unknown
    }

    static func preferredFourCCString(for rawValue: Int) -> String {
        let candidates = fourCCCandidates(for: rawValue)
        if let recognized = candidates.first(where: {
            MediaCodecVideoCodec.from(label: $0) != .unknown
        }) {
            return recognized
        }
        return candidates.first ?? ""
    }

    private static func fourCCCandidates(for rawValue: Int) -> [String] {
        let value = UInt32(truncatingIfNeeded: rawValue)
        let littleEndianBytes = [0, 8, 16, 24].map {
            UInt8(truncatingIfNeeded: value >> UInt32($0))
        }
        let bigEndianBytes = [24, 16, 8, 0].map {
            UInt8(truncatingIfNeeded: value >> UInt32($0))
        }
        return [littleEndianBytes, bigEndianBytes]
            .compactMap { bytes in
                guard bytes.allSatisfy({ $0 >= 0x20 && $0 <= 0x7E }) else { return nil }
                return String(bytes: bytes, encoding: .ascii)?
                    .trimmingCharacters(in: .whitespacesAndNewlines)
            }
            .filter { !$0.isEmpty }
    }
}

nonisolated enum MediaContainerSniffer {
    private static let prefixByteCount = 12
    private static let matroskaSignature = Data([0x1A, 0x45, 0xDF, 0xA3])
    private static let isoBaseMediaBoxType = Data("ftyp".utf8)

    static func container(at url: URL) -> String {
        let extensionContainer = url.pathExtension
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
        guard let prefix = prefix(at: url) else { return extensionContainer }
        if prefix.starts(with: matroskaSignature) {
            return extensionContainer == "webm" ? "webm" : "mkv"
        }
        if prefix.count >= 8,
           prefix.subdata(in: 4..<8) == isoBaseMediaBoxType {
            return ["mov", "m4v"].contains(extensionContainer) ? extensionContainer : "mp4"
        }
        return extensionContainer
    }

    static func isMatroska(at url: URL) -> Bool {
        prefix(at: url)?.starts(with: matroskaSignature) == true
    }

    private static func prefix(at url: URL) -> Data? {
        guard url.isFileURL,
              let handle = try? FileHandle(forReadingFrom: url) else {
            return nil
        }
        defer { try? handle.close() }
        return try? handle.read(upToCount: prefixByteCount)
    }
}
