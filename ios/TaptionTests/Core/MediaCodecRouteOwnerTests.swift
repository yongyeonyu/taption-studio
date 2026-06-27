import CoreGraphics
import Testing
@testable import Taption

struct MediaCodecRouteOwnerTests {
    @Test func codecLabelMappingDetectsAV1HEVCAndH264() {
        #expect(MediaCodecVideoCodec.from(label: "AV1") == .av1)
        #expect(MediaCodecVideoCodec.from(label: "Main 10 av01") == .av1)
        #expect(MediaCodecVideoCodec.from(label: "HEVC / H.265") == .hevc)
        #expect(MediaCodecVideoCodec.from(label: "H.264 / AVC") == .h264)
        #expect(MediaCodecVideoCodec.from(label: nil) == .unknown)
    }

    @Test func av1ToHEVCUsesSoftwareWhenNoHardwareIsAvailable() {
        let selection = MediaCodecRouteOwner.routeSelection(
            sourceCodecLabel: "AV1",
            hardwareSupport: .softwareOnly
        )

        #expect(selection.support == .implemented)
        #expect(selection.route.sourceCodec == .av1)
        #expect(selection.outputCodec == .hevc)
        #expect(selection.outputContainer == .mp4)
        #expect(selection.executionKind == .software)
        #expect(selection.decodeBackend == .av1SoftwareDecode)
        #expect(selection.encodeBackend == .softwareHEVCEncode)
    }

    @Test func av1ToHEVCUsesMixedRouteWhenOnlyHEVCEncodeHardwareExists() {
        let selection = MediaCodecRouteOwner.routeSelection(
            sourceCodecLabel: "av01",
            hardwareSupport: .hevcEncodeHardwareOnly
        )

        #expect(selection.support == .implemented)
        #expect(selection.executionKind == .mixed)
        #expect(selection.decodeBackend == .av1SoftwareDecode)
        #expect(selection.encodeBackend == .appleVideoToolbox)
    }

    @Test func av1ToHEVCUsesHardwareWhenAV1DecodeAndHEVCEncodeHardwareExist() {
        let selection = MediaCodecRouteOwner.routeSelection(
            sourceCodecLabel: "AV1",
            hardwareSupport: .av1DecodeAndHEVCEncodeHardware
        )

        #expect(selection.support == .implemented)
        #expect(selection.executionKind == .hardware)
        #expect(selection.selectedMode == .hardware)
        #expect(selection.decodeBackend == .appleAVAssetExport)
        #expect(selection.encodeBackend == .appleVideoToolbox)
    }

    @Test func av1ToHEVCUsesMixedRouteWhenOnlyAV1DecodeHardwareExists() {
        let selection = MediaCodecRouteOwner.routeSelection(
            sourceCodecLabel: "AV1",
            hardwareSupport: .av1DecodeHardwareOnly
        )

        #expect(selection.support == .implemented)
        #expect(selection.executionKind == .mixed)
        #expect(selection.decodeBackend == .appleAVAssetExport)
        #expect(selection.encodeBackend == .softwareHEVCEncode)
    }

    @Test func unknownCodecIsUnsupportedInFirstLane() {
        let selection = MediaCodecRouteOwner.routeSelection(
            sourceCodecLabel: "Theora",
            hardwareSupport: .softwareOnly
        )

        #expect(selection.support == .unsupported)
        #expect(selection.executionKind == .unsupported)
        #expect(selection.outputCodec == .hevc)
        #expect(selection.reason.contains("No first-release codec route is registered"))
    }

    @Test func firstReleaseRouteTableRegistersAV1ToHEVCForBothContainers() {
        let definitions = MediaCodecRoutePlanner.firstReleaseRouteDefinitions

        #expect(definitions.map(\.id) == ["av1_to_hevc"])
        #expect(definitions.map(\.sourceCodec) == [.av1])
        #expect(definitions.map(\.outputCodec) == [.hevc])
        #expect(definitions.first?.releaseLane == "software_codec_first_lane")
        #expect(definitions.first?.route(outputContainer: .mp4)?.outputContainer == .mp4)
        #expect(definitions.first?.route(outputContainer: .mov)?.outputContainer == .mov)
    }

    @Test func diagnosticFieldsExposeRouteEvidence() {
        let selection = MediaCodecRouteOwner.routeSelection(
            sourceCodecLabel: "AV1",
            outputContainer: .mov,
            requestedMode: .software,
            hardwareSupport: .softwareOnly
        )
        let fields = MediaCodecRouteOwner.diagnosticFields(for: selection)

        #expect(fields["source_codec"] == "av1")
        #expect(fields["output_codec"] == "hevc")
        #expect(fields["output_container"] == "mov")
        #expect(fields["decode_backend"] == "av1_software_decode")
        #expect(fields["encode_backend"] == "software_hevc_encode")
        #expect(fields["execution_kind"] == "software")
        #expect(fields["supports_av1_hardware_decode"] == "false")
        #expect(fields["supports_hevc_hardware_encode"] == "false")
        #expect(fields["supports_software_av1_decode"] == "true")
        #expect(fields["supports_software_hevc_encode"] == "true")
    }

    @Test func capabilityProbeBuildsHardwareSupportProfileFromInjectedProbes() {
        let profile = MediaCodecCapabilityProbe.currentHardwareSupport(
            av1HardwareDecodeProbe: { true },
            hevcHardwareEncodeProbe: { false },
            supportsSoftwareAV1Decode: true,
            supportsSoftwareHEVCEncode: false
        )

        #expect(profile.supportsAV1HardwareDecode)
        #expect(!profile.supportsHEVCHardwareEncode)
        #expect(profile.supportsSoftwareAV1Decode)
        #expect(!profile.supportsSoftwareHEVCEncode)
    }

    @Test func capabilityProbeCurrentHardwareSupportIsSafeToCall() {
        let profile = MediaCodecCapabilityProbe.currentHardwareSupport()

        #expect(profile.supportsSoftwareAV1Decode)
        #expect(profile.supportsSoftwareHEVCEncode)
    }

    @Test func metadataRouteSelectionUsesCodecMetadataNotExtension() {
        let metadata = VideoFileMetadata(
            duration: 10,
            fps: 30,
            resolution: CGSize(width: 1920, height: 1080),
            details: VideoFileExtendedMetadata(codec: "Main 10 av01"),
            sourceTimecode: nil
        )

        let selection = MediaCodecRouteOwner.routeSelection(
            for: metadata,
            hardwareSupport: .softwareOnly
        )

        #expect(selection.route.sourceCodec == MediaCodecVideoCodec.av1)
        #expect(selection.outputCodec == MediaCodecVideoCodec.hevc)
    }

    @Test func automationFieldsUseCodecRoutePrefixWithoutReplacingExistingFields() {
        let fields = ContentViewModel.appendingCodecRouteAutomationFields(
            to: [
                "source_codec": .string("Main 10 av01")
            ],
            sourceCodecLabel: "Main 10 av01",
            outputContainer: .mov,
            hardwareSupport: .softwareOnly
        )

        #expect(fields["source_codec"] == .string("Main 10 av01"))
        #expect(fields["codec_route_source_codec"] == .string("av1"))
        #expect(fields["codec_route_output_codec"] == .string("hevc"))
        #expect(fields["codec_route_output_container"] == .string("mov"))
        #expect(fields["codec_route_decode_backend"] == .string("av1_software_decode"))
        #expect(fields["codec_route_encode_backend"] == .string("software_hevc_encode"))
        #expect(fields["codec_route_execution_kind"] == .string("software"))
        #expect(fields["codec_route_supports_av1_hardware_decode"] == .string("false"))
    }
}
