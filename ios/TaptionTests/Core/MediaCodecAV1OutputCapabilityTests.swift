import Foundation
import Testing
@testable import Taption

struct MediaCodecAV1OutputCapabilityTests {
    @Test func encoderProbeUsesTheInjectedPublicSessionFact() {
        var calls = 0
        let capability = MediaCodecCapabilityProbe.currentAV1OutputCapability {
            calls += 1
            return true
        }

        #expect(calls == 1)
        #expect(capability.supportsPublicHardwareEncoder)
        #expect(!capability.supportsPermissiveWebMMuxer)
        #expect(!capability.isUsable)
        #expect(capability.reason.contains("muxer"))
    }

    @Test func unavailablePublicEncoderFailsClosedEvenBeforeMuxing() {
        let capability = MediaCodecCapabilityProbe.currentAV1OutputCapability {
            false
        }

        #expect(!capability.supportsPublicHardwareEncoder)
        #expect(!capability.supportsPermissiveWebMMuxer)
        #expect(!capability.isUsable)
        #expect(capability.reason.contains("unavailable"))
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
        #expect(source.contains("supportsPermissiveWebMMuxer: false"))
        #expect(!source.contains("AVVideoCodecTypeAV1"))
        #expect(!source.contains("Private"))
    }
}
