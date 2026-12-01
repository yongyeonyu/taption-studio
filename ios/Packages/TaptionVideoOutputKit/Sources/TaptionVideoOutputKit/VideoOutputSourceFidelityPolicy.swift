import AVFoundation
import Foundation

public nonisolated struct TaptionVideoOutputSourceProfile: Equatable, Sendable {
    public let codec: String?
    public let bitrate: Int?
    public let colorPrimaries: String?
    public let transferFunction: String?
    public let hdrSummary: String?
    public let bitDepth: Int?
    public let chromaSubsampling: String?
    public let pixelFormat: String?
    public let resolutionWidth: Int
    public let resolutionHeight: Int
    public let fps: Double

    public init(
        codec: String?,
        bitrate: Int?,
        colorPrimaries: String?,
        transferFunction: String?,
        hdrSummary: String?,
        bitDepth: Int?,
        chromaSubsampling: String?,
        pixelFormat: String?,
        resolutionWidth: Int,
        resolutionHeight: Int,
        fps: Double
    ) {
        self.codec = codec
        self.bitrate = bitrate
        self.colorPrimaries = colorPrimaries
        self.transferFunction = transferFunction
        self.hdrSummary = hdrSummary
        self.bitDepth = bitDepth
        self.chromaSubsampling = chromaSubsampling
        self.pixelFormat = pixelFormat
        self.resolutionWidth = resolutionWidth
        self.resolutionHeight = resolutionHeight
        self.fps = fps
    }

    public var isAV1: Bool {
        guard let codec else { return false }
        let lowered = codec.lowercased()
        return lowered.contains("av1") || lowered.contains("av01")
    }

    public var isHDR: Bool {
        let summary = (hdrSummary ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
        let transfer = (transferFunction ?? "").lowercased()
        return summary.contains("hdr")
            || summary.contains("hlg")
            || summary.contains("pq")
            || summary.contains("dolby vision")
            || transfer.contains("hlg")
            || transfer.contains("pq")
            || transfer.contains("2084")
    }

    public var usesHLGTransfer: Bool {
        (transferFunction ?? "").localizedCaseInsensitiveContains("hlg")
            || (hdrSummary ?? "").localizedCaseInsensitiveContains("hlg")
    }

    public var prefersHEVCPipeline: Bool {
        if isAV1 { return true }
        if let codec, codec.localizedCaseInsensitiveContains("HEVC") { return true }
        if isHDR { return true }
        guard let transferFunction else { return false }
        let lowered = transferFunction.lowercased()
        return lowered.contains("hlg") || lowered.contains("pq")
    }

    public var requiresCompatibilityProxy: Bool { false }
}

public nonisolated enum TaptionVideoOutputCodec: String, Equatable, Sendable {
    case h264
    case hevc

    public var codecType: CMVideoCodecType {
        switch self {
        case .h264: kCMVideoCodecType_H264
        case .hevc: kCMVideoCodecType_HEVC
        }
    }
}

public nonisolated struct TaptionVideoOutputQuality: Equatable, Sendable {
    public let codec: TaptionVideoOutputCodec
    public let profileLevel: String
    public let bitDepth: Int
    public let colorSpace: HEVCEncodeParameters.ColorSpace
    public let averageBitRate: Int
    public let highestFidelitySourceIndex: Int
    public let inspectedSourceCount: Int

    public init(
        codec: TaptionVideoOutputCodec,
        profileLevel: String,
        bitDepth: Int,
        colorSpace: HEVCEncodeParameters.ColorSpace,
        averageBitRate: Int,
        highestFidelitySourceIndex: Int,
        inspectedSourceCount: Int
    ) {
        self.codec = codec
        self.profileLevel = profileLevel
        self.bitDepth = bitDepth
        self.colorSpace = colorSpace
        self.averageBitRate = averageBitRate
        self.highestFidelitySourceIndex = highestFidelitySourceIndex
        self.inspectedSourceCount = inspectedSourceCount
    }

    public var isHDR: Bool { colorSpace != .bt709 }

    public var pixelFormat: OSType {
        bitDepth > 8
            ? kCVPixelFormatType_420YpCbCr10BiPlanarVideoRange
            : kCVPixelFormatType_32BGRA
    }
}

public nonisolated enum TaptionVideoOutputQualityResolver {
    public static func resolve(
        sourceProfiles: [TaptionVideoOutputSourceProfile],
        renderWidth: Int,
        renderHeight: Int,
        fps: Double,
        outputCodecOverride: TaptionVideoOutputCodec? = nil
    ) -> TaptionVideoOutputQuality {
        let profiles = sourceProfiles.isEmpty
            ? [TaptionVideoOutputSourceProfile(
                codec: nil,
                bitrate: nil,
                colorPrimaries: nil,
                transferFunction: nil,
                hdrSummary: nil,
                bitDepth: nil,
                chromaSubsampling: nil,
                pixelFormat: nil,
                resolutionWidth: renderWidth,
                resolutionHeight: renderHeight,
                fps: fps
            )]
            : sourceProfiles
        let selected = profiles.enumerated().max { lhs, rhs in
            fidelityRank(lhs.element) < fidelityRank(rhs.element)
        } ?? (0, profiles[0])
        let winner = selected.element
        let isHDR = profiles.contains(where: \.isHDR)
        let hdrIsHLG = winner.isHDR && winner.usesHLGTransfer
        let bitDepth = max(
            profiles.compactMap(\.bitDepth).max() ?? (isHDR ? 10 : 8),
            isHDR ? 10 : 8
        )
        let derivedCodec: TaptionVideoOutputCodec = (
            profiles.contains(where: \.prefersHEVCPipeline) || bitDepth > 8
        ) ? .hevc : .h264
        let codec = outputCodecOverride ?? derivedCodec
        let base = HEVCExportBitratePolicy.parameters(
            width: renderWidth,
            height: renderHeight,
            fps: fps,
            tier: .high,
            isHDR: isHDR,
            hdrIsHLG: hdrIsHLG
        )
        let outputPixels = max(renderWidth * renderHeight, 1)
        let scaledSourceBitrate = profiles.compactMap { profile -> Int? in
            guard let bitrate = profile.bitrate else { return nil }
            let sourcePixels = max(profile.resolutionWidth * profile.resolutionHeight, 1)
            let scale = min(1, Double(outputPixels) / Double(sourcePixels))
            return Int((Double(max(bitrate, 1)) * scale).rounded(.up))
        }.max() ?? 0
        // CANVENC1201: HEVC output takes the BOKKI Encoder writer bitrate as
        // its base; the source-scaled floor still keeps a high-bitrate source
        // from being encoded below its own rate. H.264 keeps the policy base.
        let baseBitRate = codec == .hevc
            ? BokkiHEVCWriterEngine.targetBitrate(
                width: renderWidth,
                height: renderHeight,
                frameRate: fps
            )
            : base.averageBitRateBitsPerSecond
        let averageBitRate = min(
            120_000_000,
            max(baseBitRate, scaledSourceBitrate)
        )
        let profileLevel: String
        switch codec {
        case .h264:
            profileLevel = AVVideoProfileLevelH264HighAutoLevel
        case .hevc:
            profileLevel = HEVCExportSettingsBuilder.profileLevel(bitDepth > 8 ? .main10 : .main)
        }
        return TaptionVideoOutputQuality(
            codec: codec,
            profileLevel: profileLevel,
            bitDepth: bitDepth,
            colorSpace: isHDR ? (hdrIsHLG ? .bt2020HLG : .bt2020PQ) : .bt709,
            averageBitRate: averageBitRate,
            highestFidelitySourceIndex: selected.offset,
            inspectedSourceCount: sourceProfiles.count
        )
    }

    private static func fidelityRank(
        _ profile: TaptionVideoOutputSourceProfile
    ) -> (Int, Int, Int, Int, Int) {
        (
            profile.isHDR ? 1 : 0,
            profile.bitDepth ?? 8,
            max(profile.resolutionWidth, 0) * max(profile.resolutionHeight, 0),
            profile.bitrate ?? 0,
            profile.prefersHEVCPipeline ? 1 : 0
        )
    }
}
