import Foundation

nonisolated enum MediaCodecRoutePlanner {
    static let firstReleaseOutputCodec: MediaCodecVideoCodec = .hevc
    static let firstReleaseRouteDefinitions: [MediaCodecRouteDefinition] = [
        MediaCodecRouteDefinition(
            id: "av1_to_hevc",
            sourceCodec: .av1,
            outputCodec: firstReleaseOutputCodec,
            supportedOutputContainers: [.mp4, .mov],
            releaseLane: "software_codec_first_lane"
        ),
        MediaCodecRouteDefinition(
            id: "vp8_to_hevc",
            sourceCodec: .vp8,
            outputCodec: firstReleaseOutputCodec,
            supportedOutputContainers: [.mp4, .mov],
            releaseLane: "software_codec_first_lane"
        ),
        MediaCodecRouteDefinition(
            id: "vp9_to_hevc",
            sourceCodec: .vp9,
            outputCodec: firstReleaseOutputCodec,
            supportedOutputContainers: [.mp4, .mov],
            releaseLane: "software_codec_first_lane"
        ),
        // Decision (2026-10-24, Q2 = A): H.264 sources were the only common
        // input with no registered route, so every H.264 project reported
        // `codec_route_support = unsupported` even on hardware whose H.265
        // encoder is present. H.264 decode is platform-guaranteed on iOS, so
        // this lane only depends on `supportsHEVCHardwareEncode`.
        MediaCodecRouteDefinition(
            id: "h264_to_hevc",
            sourceCodec: .h264,
            outputCodec: firstReleaseOutputCodec,
            supportedOutputContainers: [.mp4, .mov],
            releaseLane: "hardware_codec_first_lane"
        )
    ]

    static func selectRoute(
        sourceCodec: MediaCodecVideoCodec,
        outputContainer: MediaCodecContainer = .mp4,
        requestedMode: MediaCodecRouteMode = .automatic,
        hardwareSupport: MediaCodecHardwareSupportProfile = .softwareOnly
    ) -> MediaCodecRouteSelection {
        let requestedRoute = MediaCodecRoute(
            sourceCodec: sourceCodec,
            outputCodec: firstReleaseOutputCodec,
            outputContainer: outputContainer
        )

        guard let routeDefinition = routeDefinition(
            sourceCodec: sourceCodec,
            outputCodec: firstReleaseOutputCodec
        ) else {
            return unsupportedSelection(
                route: requestedRoute,
                requestedMode: requestedMode,
                hardwareSupport: hardwareSupport,
                reason: "No first-release codec route is registered for \(requestedRoute.displayName)."
            )
        }

        guard let route = routeDefinition.route(outputContainer: outputContainer) else {
            return unsupportedSelection(
                route: requestedRoute,
                requestedMode: requestedMode,
                hardwareSupport: hardwareSupport,
                reason: "Route \(routeDefinition.id) is registered, but \(outputContainer.rawValue) output is not enabled."
            )
        }

        return selectRegisteredRoute(
            routeDefinition: routeDefinition,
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

    private static func routeDefinition(
        sourceCodec: MediaCodecVideoCodec,
        outputCodec: MediaCodecVideoCodec
    ) -> MediaCodecRouteDefinition? {
        firstReleaseRouteDefinitions.first {
            $0.sourceCodec == sourceCodec && $0.outputCodec == outputCodec
        }
    }

    private static func selectRegisteredRoute(
        routeDefinition: MediaCodecRouteDefinition,
        route: MediaCodecRoute,
        requestedMode: MediaCodecRouteMode,
        hardwareSupport: MediaCodecHardwareSupportProfile
    ) -> MediaCodecRouteSelection {
        switch (routeDefinition.sourceCodec, routeDefinition.outputCodec) {
        case (.av1, .hevc):
            return selectAV1ToHEVC(
                route: route,
                requestedMode: requestedMode,
                hardwareSupport: hardwareSupport
            )
        case (.vp8, .hevc), (.vp9, .hevc):
            return selectWebMToHEVC(
                route: route,
                requestedMode: requestedMode,
                hardwareSupport: hardwareSupport
            )
        case (.h264, .hevc):
            return selectH264ToHEVC(
                route: route,
                requestedMode: requestedMode,
                hardwareSupport: hardwareSupport
            )
        default:
            return unsupportedSelection(
                route: route,
                requestedMode: requestedMode,
                hardwareSupport: hardwareSupport,
                reason: "Route \(routeDefinition.id) is registered without a planner implementation."
            )
        }
    }

    private static func selectWebMToHEVC(
        route: MediaCodecRoute,
        requestedMode: MediaCodecRouteMode,
        hardwareSupport: MediaCodecHardwareSupportProfile
    ) -> MediaCodecRouteSelection {
        let canDecode: Bool
        switch route.sourceCodec {
        case .vp8:
            canDecode = hardwareSupport.supportsLibvpxVP8Decode
        case .vp9:
            canDecode = hardwareSupport.supportsLibvpxVP9Decode
        default:
            canDecode = false
        }
        guard canDecode else {
            return unsupportedSelection(
                route: route,
                requestedMode: requestedMode,
                hardwareSupport: hardwareSupport,
                reason: "The required permissive libvpx software decode backend is unavailable."
            )
        }

        return MediaCodecRouteSelection(
            route: route,
            requestedMode: requestedMode,
            selectedMode: .software,
            decodeBackend: .libvpxSoftwareDecode,
            encodeBackend: .appleVideoToolbox,
            executionKind: hardwareSupport.supportsHEVCHardwareEncode ? .mixed : .software,
            support: .implemented,
            hardwareSupport: hardwareSupport,
            reason: "WebM is demuxed with BSD libwebm, VP8/VP9 is decoded with BSD libvpx, and Apple frameworks write duration-normalized H.265/AAC media."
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

    /// H.264 sources. iOS provides hardware H.264 decode on every supported
    /// device through VideoToolbox, so the only capability that can be absent
    /// is the H.265 hardware encoder. That is why this lane gates on
    /// `supportsHEVCHardwareEncode` alone, unlike AV1 which also needs decode.
    private static func selectH264ToHEVC(
        route: MediaCodecRoute,
        requestedMode: MediaCodecRouteMode,
        hardwareSupport: MediaCodecHardwareSupportProfile
    ) -> MediaCodecRouteSelection {
        let canHardwareEncode = hardwareSupport.supportsHEVCHardwareEncode

        switch requestedMode {
        case .hardware:
            guard canHardwareEncode else {
                return h264Selection(
                    route: route,
                    requestedMode: requestedMode,
                    selectedMode: .software,
                    hardwareSupport: hardwareSupport,
                    reason: "Hardware H.264 to H.265 was requested, but H.265 hardware encode is unavailable; the Apple-managed H.265 writer is used instead."
                )
            }
            return h264Selection(
                route: route,
                requestedMode: requestedMode,
                selectedMode: .hardware,
                hardwareSupport: hardwareSupport,
                reason: "Hardware H.264 decode and hardware H.265 encode are available."
            )
        case .software:
            return h264Selection(
                route: route,
                requestedMode: requestedMode,
                selectedMode: .software,
                hardwareSupport: hardwareSupport,
                reason: "Software H.264 decode and software H.265 encode were requested."
            )
        case .automatic:
            guard canHardwareEncode else {
                return h264Selection(
                    route: route,
                    requestedMode: requestedMode,
                    selectedMode: .software,
                    hardwareSupport: hardwareSupport,
                    reason: "Automatic route: H.265 hardware encode is unavailable, so the Apple-managed H.265 writer is used."
                )
            }
            return h264Selection(
                route: route,
                requestedMode: requestedMode,
                selectedMode: .hardware,
                hardwareSupport: hardwareSupport,
                reason: "Automatic route: hardware H.264 decode and hardware H.265 encode are available."
            )
        }
    }

    private static func h264Selection(
        route: MediaCodecRoute,
        requestedMode: MediaCodecRouteMode,
        selectedMode: MediaCodecRouteMode,
        hardwareSupport: MediaCodecHardwareSupportProfile,
        reason: String
    ) -> MediaCodecRouteSelection {
        MediaCodecRouteSelection(
            route: route,
            requestedMode: requestedMode,
            selectedMode: selectedMode,
            decodeBackend: .appleAVAssetExport,
            encodeBackend: .appleVideoToolbox,
            executionKind: selectedMode == .hardware ? .hardware : .mixed,
            support: .implemented,
            hardwareSupport: hardwareSupport,
            reason: reason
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
        if hardwareSupport.supportsAV1HardwareDecode {
            return MediaCodecRouteSelection(
                route: route,
                requestedMode: requestedMode,
                selectedMode: .hardware,
                decodeBackend: .appleAVAssetExport,
                encodeBackend: .appleVideoToolbox,
                executionKind: .mixed,
                support: .implemented,
                hardwareSupport: hardwareSupport,
                reason: "\(reasonPrefix) Hardware AV1 decode feeds the Apple-managed H.265 writer."
            )
        }
        if hardwareSupport.supportsDav1dAV1Decode {
            return MediaCodecRouteSelection(
                route: route,
                requestedMode: requestedMode,
                selectedMode: .software,
                decodeBackend: .dav1dSoftwareDecode,
                encodeBackend: .appleVideoToolbox,
                executionKind: hardwareSupport.supportsHEVCHardwareEncode ? .mixed : .software,
                support: .implemented,
                hardwareSupport: hardwareSupport,
                reason: hardwareSupport.supportsHEVCHardwareEncode
                    ? "\(reasonPrefix) dav1d software AV1 decode feeds hardware H.265 encode."
                    : "\(reasonPrefix) dav1d software AV1 decode feeds the Apple-managed H.265 writer."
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
        guard hardwareSupport.supportsDav1dAV1Decode else {
            return unsupportedSelection(
                route: route,
                requestedMode: requestedMode,
                hardwareSupport: hardwareSupport,
                reason: "The required permissive dav1d AV1 decoder is unavailable."
            )
        }

        return MediaCodecRouteSelection(
            route: route,
            requestedMode: requestedMode,
            selectedMode: .software,
            decodeBackend: .dav1dSoftwareDecode,
            encodeBackend: .appleVideoToolbox,
            executionKind: hardwareSupport.supportsHEVCHardwareEncode ? .mixed : .software,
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
