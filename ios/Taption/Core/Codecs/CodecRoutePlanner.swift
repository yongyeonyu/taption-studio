import Foundation

nonisolated enum MediaCodecRoutePlanner {
    static let firstReleaseOutputCodec: MediaCodecVideoCodec = .hevc

    static func selectRoute(
        sourceCodec: MediaCodecVideoCodec,
        outputContainer: MediaCodecContainer = .mp4,
        requestedMode: MediaCodecRouteMode = .automatic,
        hardwareSupport: MediaCodecHardwareSupportProfile = .softwareOnly
    ) -> MediaCodecRouteSelection {
        let route = MediaCodecRoute(
            sourceCodec: sourceCodec,
            outputCodec: firstReleaseOutputCodec,
            outputContainer: outputContainer
        )

        guard sourceCodec == .av1 else {
            return unsupportedSelection(
                route: route,
                requestedMode: requestedMode,
                hardwareSupport: hardwareSupport,
                reason: "Only the AV1 to H.265 route is enabled in the first codec lane."
            )
        }

        return selectAV1ToHEVC(
            route: route,
            requestedMode: requestedMode,
            hardwareSupport: hardwareSupport
        )
    }

    static func selectRoute(
        sourceCodecLabel: String?,
        outputContainer: MediaCodecContainer = .mp4,
        requestedMode: MediaCodecRouteMode = .automatic,
        hardwareSupport: MediaCodecHardwareSupportProfile = .softwareOnly
    ) -> MediaCodecRouteSelection {
        selectRoute(
            sourceCodec: MediaCodecVideoCodec.from(label: sourceCodecLabel),
            outputContainer: outputContainer,
            requestedMode: requestedMode,
            hardwareSupport: hardwareSupport
        )
    }

    private static func selectAV1ToHEVC(
        route: MediaCodecRoute,
        requestedMode: MediaCodecRouteMode,
        hardwareSupport: MediaCodecHardwareSupportProfile
    ) -> MediaCodecRouteSelection {
        let canHardwareDecode = hardwareSupport.supportsAV1HardwareDecode
        let canHardwareEncode = hardwareSupport.supportsHEVCHardwareEncode

        if requestedMode == .hardware, canHardwareDecode, canHardwareEncode {
            return hardwareSelection(
                route: route,
                requestedMode: requestedMode,
                hardwareSupport: hardwareSupport
            )
        }

        if requestedMode == .hardware {
            return fallbackSelection(
                route: route,
                requestedMode: requestedMode,
                hardwareSupport: hardwareSupport,
                reasonPrefix: "Hardware AV1 to H.265 was requested, but the required hardware path is incomplete."
            )
        }

        if requestedMode == .software {
            return softwareSelection(
                route: route,
                requestedMode: requestedMode,
                hardwareSupport: hardwareSupport,
                reason: "Software AV1 decode and software H.265 encode were requested."
            )
        }

        if canHardwareDecode, canHardwareEncode {
            return hardwareSelection(
                route: route,
                requestedMode: requestedMode,
                hardwareSupport: hardwareSupport
            )
        }

        return fallbackSelection(
            route: route,
            requestedMode: requestedMode,
            hardwareSupport: hardwareSupport,
            reasonPrefix: "Automatic route selected the compatible fallback path."
        )
    }

    private static func hardwareSelection(
        route: MediaCodecRoute,
        requestedMode: MediaCodecRouteMode,
        hardwareSupport: MediaCodecHardwareSupportProfile
    ) -> MediaCodecRouteSelection {
        MediaCodecRouteSelection(
            route: route,
            requestedMode: requestedMode,
            selectedMode: .hardware,
            decodeBackend: .appleAVAssetExport,
            encodeBackend: .appleVideoToolbox,
            executionKind: .hardware,
            support: .implemented,
            hardwareSupport: hardwareSupport,
            reason: "Hardware AV1 decode and hardware H.265 encode are available."
        )
    }

    private static func fallbackSelection(
        route: MediaCodecRoute,
        requestedMode: MediaCodecRouteMode,
        hardwareSupport: MediaCodecHardwareSupportProfile,
        reasonPrefix: String
    ) -> MediaCodecRouteSelection {
        if hardwareSupport.supportsHEVCHardwareEncode,
           hardwareSupport.supportsSoftwareAV1Decode {
            return MediaCodecRouteSelection(
                route: route,
                requestedMode: requestedMode,
                selectedMode: .software,
                decodeBackend: .av1SoftwareDecode,
                encodeBackend: .appleVideoToolbox,
                executionKind: .mixed,
                support: .implemented,
                hardwareSupport: hardwareSupport,
                reason: "\(reasonPrefix) Software AV1 decode feeds hardware H.265 encode."
            )
        }

        if hardwareSupport.supportsAV1HardwareDecode,
           hardwareSupport.supportsSoftwareHEVCEncode {
            return MediaCodecRouteSelection(
                route: route,
                requestedMode: requestedMode,
                selectedMode: .software,
                decodeBackend: .appleAVAssetExport,
                encodeBackend: .softwareHEVCEncode,
                executionKind: .mixed,
                support: .implemented,
                hardwareSupport: hardwareSupport,
                reason: "\(reasonPrefix) Hardware AV1 decode feeds software H.265 encode."
            )
        }

        return softwareSelection(
            route: route,
            requestedMode: requestedMode,
            hardwareSupport: hardwareSupport,
            reason: "\(reasonPrefix) Software AV1 decode and software H.265 encode will be used."
        )
    }

    private static func softwareSelection(
        route: MediaCodecRoute,
        requestedMode: MediaCodecRouteMode,
        hardwareSupport: MediaCodecHardwareSupportProfile,
        reason: String
    ) -> MediaCodecRouteSelection {
        guard hardwareSupport.supportsSoftwareAV1Decode,
              hardwareSupport.supportsSoftwareHEVCEncode else {
            return unsupportedSelection(
                route: route,
                requestedMode: requestedMode,
                hardwareSupport: hardwareSupport,
                reason: "Required software AV1 decode or software H.265 encode backend is unavailable."
            )
        }

        return MediaCodecRouteSelection(
            route: route,
            requestedMode: requestedMode,
            selectedMode: .software,
            decodeBackend: .av1SoftwareDecode,
            encodeBackend: .softwareHEVCEncode,
            executionKind: .software,
            support: .implemented,
            hardwareSupport: hardwareSupport,
            reason: reason
        )
    }

    private static func unsupportedSelection(
        route: MediaCodecRoute,
        requestedMode: MediaCodecRouteMode,
        hardwareSupport: MediaCodecHardwareSupportProfile,
        reason: String
    ) -> MediaCodecRouteSelection {
        MediaCodecRouteSelection(
            route: route,
            requestedMode: requestedMode,
            selectedMode: .automatic,
            decodeBackend: nil,
            encodeBackend: nil,
            executionKind: .unsupported,
            support: .unsupported,
            hardwareSupport: hardwareSupport,
            reason: reason
        )
    }
}
