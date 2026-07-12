import Foundation
import SwiftVLC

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
    }

    static func inspect(url: URL) async throws -> MediaCompatibilityInspection {
        let media = try Media(url: url)
        _ = try await media.parse(timeout: .seconds(15))
        let tracks = media.tracks()
        guard let video = tracks.first(where: { $0.type == .video }) else {
            throw InspectionError.videoTrackMissing
        }
        let audio = tracks.first(where: { $0.type == .audio })
        let durationComponents = media.duration?.components
        let durationSeconds = durationComponents.map {
            Double($0.seconds) + Double($0.attoseconds) / 1_000_000_000_000_000_000
        } ?? 0

        return MediaCompatibilityInspection(
            codec: codec(fromFourCC: video.codec),
            codecFourCC: preferredFourCCString(for: video.codec),
            durationSeconds: durationSeconds,
            width: video.width ?? 0,
            height: video.height ?? 0,
            framesPerSecond: video.frameRate ?? 0,
            hasAudio: audio != nil,
            audioChannels: audio?.channels,
            audioSampleRate: audio?.sampleRate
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
