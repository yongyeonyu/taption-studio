import AVFoundation
import CoreMedia
import Foundation

/// One human-readable name per video/audio codec four-character code.
///
/// Shared on purpose: the 영상 정보 popup (`VideoFileMetadata`) and the media
/// ingest probe (`MediaIngestCodecPolicy`) must never disagree about what a
/// source is called. Unknown codes fall back to the format-description name and
/// finally to the raw four-character code, so a row is never blank.
nonisolated enum MediaVideoCodecNaming {
    static func displayName(fourCC: String, formatName: String? = nil) -> String {
        let normalized = fourCC.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let base = knownDisplayName(fourCC: normalized)
            ?? nonEmpty(formatName)
            ?? fallbackName(fourCC: fourCC)

        guard let formatName = nonEmpty(formatName),
              formatName.caseInsensitiveCompare(base) != .orderedSame else {
            return base
        }
        return "\(base) | \(formatName)"
    }

    /// The name alone, with no format-description suffix. Used by log rows and
    /// by the ingest probe, which record a stable machine-comparable value.
    static func canonicalName(fourCC: String) -> String {
        let normalized = fourCC.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return knownDisplayName(fourCC: normalized) ?? fallbackName(fourCC: fourCC)
    }

    private static func knownDisplayName(fourCC: String) -> String? {
        switch fourCC {
        case "avc1", "avc3":
            return "H.264 / AVC"
        case "hvc1", "hev1":
            return "HEVC / H.265"
        case "dvh1", "dvhe":
            return "Dolby Vision"
        case "av01", "av1":
            return "AV1"
        case "vp09", "vp9":
            return "VP9"
        case "vp08", "vp80", "vp8":
            return "VP8"
        case "mp4v":
            return "MPEG-4 Visual"
        case "jpeg":
            return "Motion JPEG"
        case "apch", "apcn", "apcs", "apco", "ap4h", "ap4x":
            return "Apple ProRes"
        case "aac ", "aac", "mp4a":
            return "AAC"
        case "ac-3":
            return "AC-3"
        case "ec-3":
            return "E-AC-3"
        case "lpcm":
            return "Linear PCM"
        case "opus":
            return "Opus"
        default:
            return nil
        }
    }

    private static func fallbackName(fourCC: String) -> String {
        let trimmed = fourCC.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? AppUIStrings.videoInfoUnknownValue : trimmed.uppercased()
    }

    private static func nonEmpty(_ value: String?) -> String? {
        guard let trimmed = value?.trimmingCharacters(in: .whitespacesAndNewlines),
              !trimmed.isEmpty else {
            return nil
        }
        return trimmed
    }
}

/// What an opened media file is allowed to do at ingest.
nonisolated enum MediaIngestPath: String, Equatable, Sendable {
    /// Editable exactly like H.264: the platform can demux and decode it.
    case directEdit = "direct_edit"
    /// A permissive software route exists; the owner is asked to convert first.
    case conversionPrompt = "conversion_prompt"
    /// Nothing in the app can present this source. Surface a message instead of
    /// a silent black preview.
    case rejected
}

/// The measured facts an ingest decision is made from. Every field is observed
/// (container from a bounded file signature, codec/tracks from the format description,
/// `isPlayable` from AVFoundation, decode support from VideoToolbox) — never
/// assumed from a static codec allowlist.
nonisolated struct MediaIngestCodecProbe: Equatable, Sendable {
    let container: String
    let videoCodec: MediaCodecVideoCodec
    let codecFourCC: String
    let isPlayable: Bool
    let hasVideoTrack: Bool
    let hardwareDecodeSupported: Bool

    init(
        container: String,
        videoCodec: MediaCodecVideoCodec,
        codecFourCC: String = "",
        isPlayable: Bool,
        hasVideoTrack: Bool,
        hardwareDecodeSupported: Bool
    ) {
        self.container = container.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        self.videoCodec = videoCodec
        self.codecFourCC = codecFourCC
        self.isPlayable = isPlayable
        self.hasVideoTrack = hasVideoTrack
        self.hardwareDecodeSupported = hardwareDecodeSupported
    }
}

nonisolated struct MediaIngestAssetProbeResult: Equatable, Sendable {
    let isPlayable: Bool
    let hasVideoTrack: Bool
    let codecFourCC: String

    static let unreadable = MediaIngestAssetProbeResult(
        isPlayable: false,
        hasVideoTrack: false,
        codecFourCC: ""
    )
}

/// Reads the three AVFoundation facts an ingest decision needs, without
/// interpreting them. Fail-closed: an asset that cannot answer is reported as
/// unplayable with no video track.
nonisolated enum MediaIngestAssetProbe {
    static func loadWithAV1(from asset: AVAsset) async -> (Bool, MediaIngestAssetProbeResult) {
        async let playable = try? asset.load(.isPlayable)
        guard let tracks = try? await asset.load(.tracks) else {
            return (false, await load(from: asset))
        }
        let video = tracks.filter { $0.mediaType == .video }
        var codec = ""
        var av1 = false
        for (index, track) in video.enumerated() {
            guard let formats = try? await track.load(.formatDescriptions) else { continue }
            if index == 0, let first = formats.first {
                codec = MediaCompatibilityInspector.preferredFourCCString(
                    for: Int(CMFormatDescriptionGetMediaSubType(first))
                )
            }
            av1 = formats.contains {
                let code = AV1HEVCTranscodingService.fourCharacterCode(CMFormatDescriptionGetMediaSubType($0))
                return code == "av01" || code == "av1"
            }
            if av1 { break }
        }
        return (av1, MediaIngestAssetProbeResult(
            isPlayable: (await playable) ?? false, hasVideoTrack: !video.isEmpty, codecFourCC: codec
        ))
    }

    static func load(from asset: AVAsset) async -> MediaIngestAssetProbeResult {
        let isPlayable = (try? await asset.load(.isPlayable)) ?? false
        let videoTracks = (try? await asset.loadTracks(withMediaType: .video)) ?? []
        var codecFourCC = ""
        if let track = videoTracks.first,
           let formatDescription = try? await track.load(.formatDescriptions).first {
            codecFourCC = MediaCompatibilityInspector.preferredFourCCString(
                for: Int(CMFormatDescriptionGetMediaSubType(formatDescription))
            )
        }
        return MediaIngestAssetProbeResult(
            isPlayable: isPlayable,
            hasVideoTrack: !videoTracks.isEmpty,
            codecFourCC: codecFourCC
        )
    }
}

/// Names the video codec inside a WebM/Matroska prefix when the primary
/// libwebm inspection path cannot open the source. Matroska stores `CodecID` as
/// a plain ASCII string in the Tracks element near the head of the file.
nonisolated enum MatroskaCodecIDSniffer {
    static let maximumPrefixByteCount = 256 * 1024

    private static let knownCodecIDs: [(marker: String, codec: MediaCodecVideoCodec, fourCC: String)] = [
        ("V_AV1", .av1, "av01"),
        ("V_VP9", .vp9, "vp09"),
        ("V_VP8", .vp8, "vp08"),
        ("V_MPEGH/ISO/HEVC", .hevc, "hvc1"),
        ("V_MPEG4/ISO/AVC", .h264, "avc1")
    ]

    static func codec(inPrefix prefix: Data) -> (codec: MediaCodecVideoCodec, fourCC: String)? {
        guard let text = String(data: prefix, encoding: .isoLatin1) else { return nil }
        for entry in knownCodecIDs where text.contains(entry.marker) {
            return (entry.codec, entry.fourCC)
        }
        return nil
    }

    static func codec(at url: URL) -> (codec: MediaCodecVideoCodec, fourCC: String)? {
        guard let handle = try? FileHandle(forReadingFrom: url) else { return nil }
        defer { try? handle.close() }
        guard let prefix = try? handle.read(upToCount: maximumPrefixByteCount) else {
            return nil
        }
        return codec(inPrefix: prefix)
    }
}

/// A refused source, ready for the 4-owner localization pipeline: the catalog
/// template stays intact and the measured values ride along as replacements.
nonisolated struct UnsupportedMediaFormatPrompt: Equatable, Sendable {
    let codec: String
    let container: String

    var template: String { AppUIStrings.unsupportedMediaFormatTemplate }

    var replacements: [String: String] {
        ["codec": codec, "container": container]
    }

    /// Already-substituted English text for the status log and automation rows.
    var resolvedSourceText: String {
        AppUIStrings.unsupportedMediaFormat(codec: codec, container: container)
    }
}

/// Capability-first ingest gate.
///
/// KPD (owner, build 37, iPhone): "그냥 편집할 때는 변환 없이 안되냐?" — an AV1
/// source used to raise the H.265 conversion prompt from a static codec
/// allowlist, even on hardware that decodes `av01` natively. The gate now asks
/// the device: an `av01` track inside a container AVFoundation demuxes, on
/// hardware that reports AV1 decode support, opens straight into the editor.
///
/// Only genuinely undecodable combinations still convert or are refused:
/// AVFoundation never demuxes WebM/Matroska whatever the codec, and AV1 has no
/// software VideoToolbox decoder, so pre-A17/M-series hardware still needs the
/// dav1d → H.265 compatibility output.
nonisolated enum MediaIngestCodecPolicy {
    /// Containers AVFoundation cannot demux at any codec. Everything else is
    /// judged by the measured `isPlayable` / decode-support facts.
    static let unsupportedContainers: Set<String> = ["webm", "mkv", "mka", "mks"]

    /// Codecs with a permissive in-app software decode route in containers
    /// handled by AVFoundation. VP8/VP9 software decode is Matroska-only.
    static let nativeContainerConvertibleCodecs: Set<MediaCodecVideoCodec> = [.av1]

    static func isUnsupportedContainer(_ container: String) -> Bool {
        unsupportedContainers.contains(
            container.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        )
    }

    static func path(for probe: MediaIngestCodecProbe) -> MediaIngestPath {
        if isUnsupportedContainer(probe.container) {
            // The single libwebm bridge demuxes AV1 to the existing dav1d
            // decoder and VP8/VP9 to libvpx. These routes remain an explicit
            // compatibility action; AVPlayer never receives the source.
            return probe.videoCodec == .av1 || probe.videoCodec == .vp8 || probe.videoCodec == .vp9
                ? .conversionPrompt
                : .rejected
        }

        guard probe.hasVideoTrack, probe.isPlayable else {
            return nativeContainerConvertibleCodecs.contains(probe.videoCodec)
                ? .conversionPrompt
                : .rejected
        }

        switch probe.videoCodec {
        case .av1:
            // AV1 has no VideoToolbox software decoder: hardware support is the
            // whole capability question.
            return probe.hardwareDecodeSupported ? .directEdit : .conversionPrompt
        case .vp8, .vp9:
            return .directEdit
        case .hevc, .h264, .unknown:
            return .directEdit
        }
    }

    /// Bounded diagnostic row. One line per opened source names the container,
    /// the codec, what the device can actually do with it and which path was
    /// taken, so an owner-device report needs no guesswork.
    static func automationFields(
        for probe: MediaIngestCodecProbe,
        path: MediaIngestPath,
        source: String,
        filename: String
    ) -> [String: AutomationLogValue] {
        [
            "source": .string(source),
            "filename": .string(filename),
            "container": .string(probe.container.isEmpty ? "unknown" : probe.container),
            "video_codec": .string(probe.videoCodec.rawValue),
            "codec_fourcc": .string(probe.codecFourCC),
            "codec_name": .string(MediaVideoCodecNaming.canonicalName(fourCC: probe.codecFourCC)),
            "is_playable": .bool(probe.isPlayable),
            "has_video_track": .bool(probe.hasVideoTrack),
            "hw_decode_supported": .bool(probe.hardwareDecodeSupported),
            "chosen_path": .string(path.rawValue)
        ]
    }
}
