import Foundation

nonisolated enum MediaCodecVideoCodec: String, Equatable, Sendable {
    case av1
    case vp8
    case vp9
    case hevc
    case h264
    case unknown

    var displayName: String {
        switch self {
        case .av1:
            return "AV1"
        case .vp8:
            return "VP8"
        case .vp9:
            return "VP9"
        case .hevc:
            return "H.265 / HEVC"
        case .h264:
            return "H.264 / AVC"
        case .unknown:
            return "Unknown"
        }
    }

    static func from(label: String?) -> MediaCodecVideoCodec {
        guard let label else { return .unknown }
        let lowered = label.lowercased()
        if lowered.contains("av1") || lowered.contains("av01") {
            return .av1
        }
        if lowered.contains("vp8") || lowered.contains("vp80") {
            return .vp8
        }
        if lowered.contains("vp9") || lowered.contains("vp90") {
            return .vp9
        }
        if lowered.contains("hevc") || lowered.contains("h.265") || lowered.contains("h265")
            || lowered.contains("hvc1") || lowered.contains("hev1") {
            return .hevc
        }
        if lowered.contains("avc") || lowered.contains("h.264") || lowered.contains("h264") {
            return .h264
        }
        return .unknown
    }
}

nonisolated enum MediaCodecContainer: String, Equatable, Sendable {
    case mp4
    case mov

    var fileExtension: String { rawValue }
}

nonisolated enum MediaCodecRouteMode: String, Equatable, Sendable {
    case automatic
    case hardware
    case software
}

nonisolated enum MediaCodecBackend: String, Equatable, Sendable {
    case appleAVAssetExport = "apple_avasset_export"
    case appleVideoToolbox = "apple_videotoolbox"
    case av1SoftwareDecode = "av1_software_decode"
    case libVLCSoftwareDecode = "libvlc_software_decode"
    case softwareHEVCEncode = "software_hevc_encode"
}

nonisolated enum MediaCodecRouteExecutionKind: String, Equatable, Sendable {
    case hardware
    case software
    case mixed
    case unsupported
}

nonisolated enum MediaCodecRouteSupport: String, Equatable, Sendable {
    case implemented
    case planned
    case unsupported
}

nonisolated struct MediaCodecRoute: Equatable, Sendable {
    let sourceCodec: MediaCodecVideoCodec
    let outputCodec: MediaCodecVideoCodec
    let outputContainer: MediaCodecContainer

    var displayName: String {
        "\(sourceCodec.displayName) to \(outputCodec.displayName)"
    }
}

nonisolated struct MediaCodecRouteDefinition: Equatable, Sendable {
    let id: String
    let sourceCodec: MediaCodecVideoCodec
    let outputCodec: MediaCodecVideoCodec
    let supportedOutputContainers: [MediaCodecContainer]
    let releaseLane: String

    func route(outputContainer: MediaCodecContainer) -> MediaCodecRoute? {
        guard supportedOutputContainers.contains(outputContainer) else { return nil }
        return MediaCodecRoute(
            sourceCodec: sourceCodec,
            outputCodec: outputCodec,
            outputContainer: outputContainer
        )
    }
}

nonisolated struct MediaCodecHardwareSupportProfile: Equatable, Sendable {
    let supportsAV1HardwareDecode: Bool
    let supportsHEVCHardwareEncode: Bool
    let supportsSoftwareAV1Decode: Bool
    let supportsSoftwareVP8Decode: Bool
    let supportsSoftwareVP9Decode: Bool
    let supportsSoftwareHEVCEncode: Bool

    static let softwareOnly = MediaCodecHardwareSupportProfile(
        supportsAV1HardwareDecode: false,
        supportsHEVCHardwareEncode: false,
        supportsSoftwareAV1Decode: true,
        supportsSoftwareVP8Decode: true,
        supportsSoftwareVP9Decode: true,
        supportsSoftwareHEVCEncode: true
    )

    static let hevcEncodeHardwareOnly = MediaCodecHardwareSupportProfile(
        supportsAV1HardwareDecode: false,
        supportsHEVCHardwareEncode: true,
        supportsSoftwareAV1Decode: true,
        supportsSoftwareVP8Decode: true,
        supportsSoftwareVP9Decode: true,
        supportsSoftwareHEVCEncode: true
    )

    static let av1DecodeAndHEVCEncodeHardware = MediaCodecHardwareSupportProfile(
        supportsAV1HardwareDecode: true,
        supportsHEVCHardwareEncode: true,
        supportsSoftwareAV1Decode: true,
        supportsSoftwareVP8Decode: true,
        supportsSoftwareVP9Decode: true,
        supportsSoftwareHEVCEncode: true
    )

    static let av1DecodeHardwareOnly = MediaCodecHardwareSupportProfile(
        supportsAV1HardwareDecode: true,
        supportsHEVCHardwareEncode: false,
        supportsSoftwareAV1Decode: true,
        supportsSoftwareVP8Decode: true,
        supportsSoftwareVP9Decode: true,
        supportsSoftwareHEVCEncode: true
    )
}

nonisolated struct MediaCodecRouteSelection: Equatable, Sendable {
    let route: MediaCodecRoute
    let requestedMode: MediaCodecRouteMode
    let selectedMode: MediaCodecRouteMode
    let decodeBackend: MediaCodecBackend?
    let encodeBackend: MediaCodecBackend?
    let executionKind: MediaCodecRouteExecutionKind
    let support: MediaCodecRouteSupport
    let hardwareSupport: MediaCodecHardwareSupportProfile
    let reason: String

    var outputCodec: MediaCodecVideoCodec {
        route.outputCodec
    }

    var outputContainer: MediaCodecContainer {
        route.outputContainer
    }
}
