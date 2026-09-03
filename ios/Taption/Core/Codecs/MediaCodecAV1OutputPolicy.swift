import Foundation

nonisolated enum MediaCodecAV1OutputPreset: String, CaseIterable, Equatable, Sendable {
    case fast
    case balanced
    case highQuality = "high_quality"
}

nonisolated enum MediaCodecAV1OutputProfile: String, CaseIterable, Codable, Equatable, Hashable, Sendable {
    case main8Bit420SDR = "main_8bit_420_sdr"
    case main10Bit420SDR = "main_10bit_420_sdr"
    case main10Bit420HLG = "main_10bit_420_hlg"
    case main10Bit420PQ = "main_10bit_420_pq"
    case professional12Bit420 = "professional_12bit_420"

    var bitDepth: Int {
        switch self {
        case .main8Bit420SDR:
            8
        case .main10Bit420SDR, .main10Bit420HLG, .main10Bit420PQ:
            10
        case .professional12Bit420:
            12
        }
    }

    var colorMetadata: MediaCodecAV1ColorMetadata {
        switch self {
        case .main8Bit420SDR, .main10Bit420SDR:
            MediaCodecAV1ColorMetadata(
                primaries: 1,
                transferCharacteristics: 1,
                matrixCoefficients: 1,
                colorRange: 0
            )
        case .main10Bit420HLG:
            MediaCodecAV1ColorMetadata(
                primaries: 9,
                transferCharacteristics: 18,
                matrixCoefficients: 9,
                colorRange: 0
            )
        case .main10Bit420PQ:
            MediaCodecAV1ColorMetadata(
                primaries: 9,
                transferCharacteristics: 16,
                matrixCoefficients: 9,
                colorRange: 0
            )
        case .professional12Bit420:
            MediaCodecAV1ColorMetadata(
                primaries: 9,
                transferCharacteristics: 15,
                matrixCoefficients: 9,
                colorRange: 0
            )
        }
    }
}

nonisolated struct MediaCodecAV1ColorMetadata: Equatable, Sendable {
    let primaries: Int32
    let transferCharacteristics: Int32
    let matrixCoefficients: Int32
    let colorRange: Int32
}

nonisolated enum MediaCodecAV1RateControl: Equatable, Sendable {
    case bitrate(bitsPerSecond: Int)
    case constantRateFactor(Int)

    var isValid: Bool {
        switch self {
        case let .bitrate(bitsPerSecond):
            return bitsPerSecond > 0
        case let .constantRateFactor(value):
            return (0...63).contains(value)
        }
    }
}

nonisolated struct MediaCodecAV1OutputRequest: Equatable, Sendable {
    let preset: MediaCodecAV1OutputPreset
    let profile: MediaCodecAV1OutputProfile
    let rateControl: MediaCodecAV1RateControl
    let requestsAlpha: Bool
}

nonisolated enum MediaCodecAV1EncoderBackend: String, Equatable, Sendable {
    case publicVideoToolbox = "public_videotoolbox"
    case approvedLibaom = "approved_libaom"
}

nonisolated struct MediaCodecAV1OutputAvailability: Equatable, Sendable {
    let publicVideoToolboxProfiles: Set<MediaCodecAV1OutputProfile>
    let approvedLibaomProfiles: Set<MediaCodecAV1OutputProfile>
    let supportsApprovedWebMMuxer: Bool

    static let unavailable = MediaCodecAV1OutputAvailability(
        publicVideoToolboxProfiles: [],
        approvedLibaomProfiles: [],
        supportsApprovedWebMMuxer: false
    )
}

nonisolated enum MediaCodecAV1OutputFailure: String, Equatable, Sendable {
    case alphaUnsupported = "alpha_unsupported"
    case invalidRateControl = "invalid_rate_control"
    case webMMuxerUnavailable = "webm_muxer_unavailable"
    case encoderUnavailable = "encoder_unavailable"
    case profileUnsupported = "profile_unsupported"
}

nonisolated enum MediaCodecAV1ExplicitAlternative: String, Equatable, Sendable {
    case hevc
    case hevcWithAlpha = "hevc_with_alpha"
}

nonisolated struct MediaCodecAV1OutputPlan: Equatable, Sendable {
    let request: MediaCodecAV1OutputRequest
    let container: MediaCodecContainer
    let backend: MediaCodecAV1EncoderBackend?
    let failure: MediaCodecAV1OutputFailure?
    let explicitAlternative: MediaCodecAV1ExplicitAlternative?

    var isSupported: Bool {
        backend != nil && failure == nil
    }
}

nonisolated enum MediaCodecAV1OutputPolicy {
    static func plan(
        request: MediaCodecAV1OutputRequest,
        availability: MediaCodecAV1OutputAvailability
    ) -> MediaCodecAV1OutputPlan {
        guard !request.requestsAlpha else {
            return failure(
                .alphaUnsupported,
                request: request,
                alternative: .hevcWithAlpha
            )
        }
        guard request.rateControl.isValid else {
            return failure(
                .invalidRateControl,
                request: request,
                alternative: .hevc
            )
        }
        guard availability.supportsApprovedWebMMuxer else {
            return failure(
                .webMMuxerUnavailable,
                request: request,
                alternative: .hevc
            )
        }
        if availability.publicVideoToolboxProfiles.contains(request.profile) {
            return supported(request: request, backend: .publicVideoToolbox)
        }
        if availability.approvedLibaomProfiles.contains(request.profile) {
            return supported(request: request, backend: .approvedLibaom)
        }
        let hasAnyEncoder = !availability.publicVideoToolboxProfiles.isEmpty
            || !availability.approvedLibaomProfiles.isEmpty
        return failure(
            hasAnyEncoder ? .profileUnsupported : .encoderUnavailable,
            request: request,
            alternative: .hevc
        )
    }

    private static func supported(
        request: MediaCodecAV1OutputRequest,
        backend: MediaCodecAV1EncoderBackend
    ) -> MediaCodecAV1OutputPlan {
        MediaCodecAV1OutputPlan(
            request: request,
            container: .webm,
            backend: backend,
            failure: nil,
            explicitAlternative: nil
        )
    }

    private static func failure(
        _ failure: MediaCodecAV1OutputFailure,
        request: MediaCodecAV1OutputRequest,
        alternative: MediaCodecAV1ExplicitAlternative
    ) -> MediaCodecAV1OutputPlan {
        MediaCodecAV1OutputPlan(
            request: request,
            container: .webm,
            backend: nil,
            failure: failure,
            explicitAlternative: alternative
        )
    }
}
