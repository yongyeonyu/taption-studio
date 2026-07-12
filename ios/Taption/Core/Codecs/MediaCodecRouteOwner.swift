import Foundation

nonisolated enum MediaCodecRouteOwner {
    static func routeSelection(
        for metadata: VideoFileMetadata,
        outputContainer: MediaCodecContainer = .mp4,
        requestedMode: MediaCodecRouteMode = .automatic,
        hardwareSupport: MediaCodecHardwareSupportProfile = .softwareOnly
    ) -> MediaCodecRouteSelection {
        MediaCodecRoutePlanner.selectRoute(
            sourceCodecLabel: metadata.details.codec,
            outputContainer: outputContainer,
            requestedMode: requestedMode,
            hardwareSupport: hardwareSupport
        )
    }

    static func routeSelection(
        sourceCodecLabel: String?,
        outputContainer: MediaCodecContainer = .mp4,
        requestedMode: MediaCodecRouteMode = .automatic,
        hardwareSupport: MediaCodecHardwareSupportProfile = .softwareOnly
    ) -> MediaCodecRouteSelection {
        MediaCodecRoutePlanner.selectRoute(
            sourceCodecLabel: sourceCodecLabel,
            outputContainer: outputContainer,
            requestedMode: requestedMode,
            hardwareSupport: hardwareSupport
        )
    }

    static func diagnosticFields(for selection: MediaCodecRouteSelection) -> [String: String] {
        [
            "source_codec": selection.route.sourceCodec.rawValue,
            "output_codec": selection.route.outputCodec.rawValue,
            "output_container": selection.route.outputContainer.rawValue,
            "requested_mode": selection.requestedMode.rawValue,
            "selected_mode": selection.selectedMode.rawValue,
            "decode_backend": selection.decodeBackend?.rawValue ?? "none",
            "encode_backend": selection.encodeBackend?.rawValue ?? "none",
            "execution_kind": selection.executionKind.rawValue,
            "support": selection.support.rawValue,
            "supports_av1_hardware_decode": String(selection.hardwareSupport.supportsAV1HardwareDecode),
            "supports_hevc_hardware_encode": String(selection.hardwareSupport.supportsHEVCHardwareEncode),
            "supports_software_av1_decode": String(selection.hardwareSupport.supportsSoftwareAV1Decode),
            "supports_software_vp8_decode": String(selection.hardwareSupport.supportsSoftwareVP8Decode),
            "supports_software_vp9_decode": String(selection.hardwareSupport.supportsSoftwareVP9Decode),
            "supports_software_hevc_encode": String(selection.hardwareSupport.supportsSoftwareHEVCEncode),
            "reason": selection.reason
        ]
    }
}
