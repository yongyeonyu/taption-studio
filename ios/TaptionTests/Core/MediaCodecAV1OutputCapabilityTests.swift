import Foundation
import Testing
@testable import Taption

struct MediaCodecAV1OutputCapabilityTests {
    @Test func encoderProbeUsesTheInjectedPublicSessionFact() {
        var calls = 0
        let capability = MediaCodecCapabilityProbe.currentAV1OutputCapability(
            av1HardwareEncodeProbe: {
                calls += 1
                return true
            }
        )

        #expect(calls == 1)
        #expect(capability.supportsPublicHardwareEncoder)
        #expect(capability.supportsPermissiveWebMMuxer)
        #expect(capability.isUsable)
        #expect(capability.reason.contains("available"))
    }

    @Test func unavailablePublicEncoderFailsClosedEvenBeforeMuxing() {
        let capability = MediaCodecCapabilityProbe.currentAV1OutputCapability(
            av1HardwareEncodeProbe: { false },
            approvedLibaomEncoderProbe: { false },
            permissiveWebMMuxerProbe: { true }
        )

        #expect(!capability.supportsPublicHardwareEncoder)
        #expect(capability.supportsPermissiveWebMMuxer)
        #expect(!capability.isUsable)
        #expect(capability.reason.contains("No approved AV1 encoder"))
    }

    @Test func admittedLibaomCanProvideOutputWhenPublicEncoderIsAbsent() {
        let capability = MediaCodecCapabilityProbe.currentAV1OutputCapability(
            av1HardwareEncodeProbe: { false },
            approvedLibaomEncoderProbe: { true },
            permissiveWebMMuxerProbe: { true }
        )

        #expect(!capability.supportsPublicHardwareEncoder)
        #expect(capability.supportsApprovedLibaomEncoder)
        #expect(capability.supportsPermissiveWebMMuxer)
        #expect(capability.isUsable)
        #expect(capability.reason.contains("libaom"))
    }

    @Test func availabilityAdvertisesAllImplementedProfiles() {
        let availability = MediaCodecCapabilityProbe.currentAV1OutputAvailability(
            av1HardwareEncodeProbe: { false },
            approvedLibaomEncoderProbe: { true },
            permissiveWebMMuxerProbe: { true }
        )

        #expect(availability.publicVideoToolboxProfiles.isEmpty)
        #expect(availability.approvedLibaomProfiles == Set(MediaCodecAV1OutputProfile.allCases))
        #expect(availability.supportsApprovedWebMMuxer)
    }

    @Test func directEncoderProbeForwardsTheInjectedResult() {
        #expect(
            MediaCodecCapabilityProbe.supportsPublicHardwareAV1Encoder {
                true
            }
        )
        #expect(
            !MediaCodecCapabilityProbe.supportsPublicHardwareAV1Encoder {
                false
            }
        )
    }

    @Test func sourceKeepsAV1CapabilityOnPublicVideoToolboxOnly() throws {
        let source = try String(
            contentsOf: URL(
                fileURLWithPath: #filePath
            )
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("ios/Taption/Core/Codecs/MediaCodecCapabilityProbe.swift"),
            encoding: .utf8
        )

        #expect(source.contains("VTCompressionSessionCreate"))
        #expect(source.contains("kCMVideoCodecType_AV1"))
        #expect(source.contains("supportsPermissiveWebMMuxer: supportsMuxer"))
        #expect(!source.contains("AVVideoCodecTypeAV1"))
        #expect(!source.contains("Private"))
    }
}
