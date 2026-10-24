import CoreGraphics
import Testing
@testable import Taption

struct MediaCodecRouteOwnerTests {
    @Test func codecLabelMappingDetectsAV1VP8VP9HEVCAndH264() {
        #expect(MediaCodecVideoCodec.from(label: "AV1") == .av1)
        #expect(MediaCodecVideoCodec.from(label: "Main 10 av01") == .av1)
        #expect(MediaCodecVideoCodec.from(label: "VP80") == .vp8)
        #expect(MediaCodecVideoCodec.from(label: "Google VP9 / vp90") == .vp9)
        #expect(MediaCodecVideoCodec.from(label: "HEVC / H.265") == .hevc)
        #expect(MediaCodecVideoCodec.from(label: "H.264 / AVC") == .h264)
        #expect(MediaCodecVideoCodec.from(label: "Motion JPEG") == .unknown)
        #expect(MediaCodecVideoCodec.from(label: nil) == .unknown)
    }

    @Test func webMCodecsUseImplementedSoftwareRoutes() {
        let vp8 = MediaCodecRouteOwner.routeSelection(
            sourceCodecLabel: "VP80",
            hardwareSupport: .softwareOnly
        )
        let vp9 = MediaCodecRouteOwner.routeSelection(
            sourceCodecLabel: "VP90",
            hardwareSupport: .hevcEncodeHardwareOnly
        )

        #expect(vp8.route.sourceCodec == .vp8)
        #expect(vp8.support == .implemented)
        #expect(vp8.executionKind == .software)
        #expect(vp8.decodeBackend == .libvpxSoftwareDecode)
        #expect(vp8.encodeBackend == .appleVideoToolbox)
        #expect(vp9.route.sourceCodec == .vp9)
        #expect(vp9.support == .implemented)
        #expect(vp9.executionKind == .mixed)
        #expect(vp9.decodeBackend == .libvpxSoftwareDecode)
        #expect(vp9.encodeBackend == .appleVideoToolbox)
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
        #expect(selection.decodeBackend == .dav1dSoftwareDecode)
        #expect(selection.encodeBackend == .appleVideoToolbox)
    }

    @Test func av1ToHEVCUsesMixedRouteWhenOnlyHEVCEncodeHardwareExists() {
        let selection = MediaCodecRouteOwner.routeSelection(
            sourceCodecLabel: "av01",
            hardwareSupport: .hevcEncodeHardwareOnly
        )

        #expect(selection.support == .implemented)
        #expect(selection.executionKind == .mixed)
        #expect(selection.decodeBackend == .dav1dSoftwareDecode)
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
        #expect(selection.encodeBackend == .appleVideoToolbox)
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

    @Test func firstReleaseRouteTableRegistersEveryFirstLaneSource() {
        let definitions = MediaCodecRoutePlanner.firstReleaseRouteDefinitions

        #expect(definitions.map(\.id) == ["av1_to_hevc", "vp8_to_hevc", "vp9_to_hevc", "h264_to_hevc"])
        #expect(definitions.map(\.sourceCodec) == [.av1, .vp8, .vp9, .h264])
        #expect(definitions.map(\.outputCodec) == [.hevc, .hevc, .hevc, .hevc])
        #expect(definitions.first?.releaseLane == "software_codec_first_lane")
        // H.264 is the one lane whose decode side is platform-guaranteed, so it
        // is registered on the hardware lane instead of the software lane.
        #expect(definitions.last?.releaseLane == "hardware_codec_first_lane")
        #expect(definitions.filter { $0.sourceCodec != .h264 }.allSatisfy { $0.releaseLane == "software_codec_first_lane" })
        #expect(definitions.first?.route(outputContainer: .mp4)?.outputContainer == .mp4)
        #expect(definitions.first?.route(outputContainer: .mov)?.outputContainer == .mov)
    }

    @Test func h264SourceResolvesToHardwareHEVCEncodeWhenAvailable() {
        let selection = MediaCodecRoutePlanner.selectRoute(
            sourceCodec: .h264,
            hardwareSupport: .hevcEncodeHardwareOnly
        )

        #expect(selection.support == .implemented)
        #expect(selection.selectedMode == .hardware)
        #expect(selection.executionKind == .hardware)
        #expect(selection.decodeBackend == .appleAVAssetExport)
        #expect(selection.encodeBackend == .appleVideoToolbox)
    }

    @Test func h264SourceFallsBackToAppleWriterWhenHEVCEncodeIsUnavailable() {
        let selection = MediaCodecRoutePlanner.selectRoute(
            sourceCodec: .h264,
            hardwareSupport: .softwareOnly
        )

        #expect(selection.support == .implemented)
        #expect(selection.selectedMode == .software)
        #expect(selection.executionKind == .mixed)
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
        #expect(fields["decode_backend"] == "dav1d_software_decode")
        #expect(fields["encode_backend"] == "apple_videotoolbox")
        #expect(fields["execution_kind"] == "software")
        #expect(fields["supports_av1_hardware_decode"] == "false")
        #expect(fields["supports_hevc_hardware_encode"] == "false")
        #expect(fields["supports_dav1d_av1_decode"] == "true")
        #expect(fields["supports_libvpx_vp8_decode"] == "true")
        #expect(fields["supports_libvpx_vp9_decode"] == "true")
    }

    @Test func capabilityProbeBuildsHardwareSupportProfileFromInjectedProbes() {
        let profile = MediaCodecCapabilityProbe.currentHardwareSupport(
            av1HardwareDecodeProbe: { true },
            hevcHardwareEncodeProbe: { false },
            supportsDav1dAV1Decode: true,
            supportsLibvpxVP8Decode: false,
            supportsLibvpxVP9Decode: true
        )

        #expect(profile.supportsAV1HardwareDecode)
        #expect(!profile.supportsHEVCHardwareEncode)
        #expect(profile.supportsDav1dAV1Decode)
        #expect(!profile.supportsLibvpxVP8Decode)
        #expect(profile.supportsLibvpxVP9Decode)
    }

    @Test func capabilityProbeCurrentHardwareSupportIsSafeToCall() {
        let profile = MediaCodecCapabilityProbe.currentHardwareSupport()

        #expect(profile.supportsDav1dAV1Decode)
        #expect(profile.supportsLibvpxVP8Decode)
        #expect(profile.supportsLibvpxVP9Decode)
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
        #expect(fields["codec_route_decode_backend"] == .string("dav1d_software_decode"))
        #expect(fields["codec_route_encode_backend"] == .string("apple_videotoolbox"))
        #expect(fields["codec_route_execution_kind"] == .string("software"))
        #expect(fields["codec_route_supports_av1_hardware_decode"] == .string("false"))
    }
}
