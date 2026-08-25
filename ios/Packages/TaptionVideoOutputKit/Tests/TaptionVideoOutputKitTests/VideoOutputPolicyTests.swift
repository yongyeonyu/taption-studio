import CoreGraphics
import Testing
@testable import TaptionVideoOutputKit

struct VideoOutputPolicyTests {
    @Test func overlayUsesHalfOpenFramesAndStableZOrder() {
        let back = ExportOverlayLayerDescriptor(
            stableID: "back",
            payloadKind: .sticker,
            components: [],
            startFrame: 3,
            endFrameExclusive: 8,
            canvasFrame: CGRect(x: 0, y: 0, width: 100, height: 100),
            zIndex: 10,
            contentSignature: "b"
        )
        let front = ExportOverlayLayerDescriptor(
            stableID: "front",
            payloadKind: .subtitle,
            components: [.subtitleText, .subtitleText, .subtitleBackground],
            startFrame: 3,
            endFrameExclusive: 8,
            canvasFrame: CGRect(x: 10, y: 20, width: 80, height: 30),
            zIndex: 100,
            contentSignature: "f"
        )
        let plan = ExportOverlayCompositionPlan(
            canvasWidth: 1_920,
            canvasHeight: 1_080,
            fps: 29.97,
            layers: [front, back]
        )

        #expect(plan.activeLayers(at: 2).isEmpty)
        #expect(plan.activeLayers(at: 3).map(\.stableID) == ["back", "front"])
        #expect(plan.activeLayers(at: 8).isEmpty)
        #expect(front.components == [.subtitleBackground, .subtitleText])
    }

    @Test func appendPlanLocksDurationWithoutPerFrameBuffers() {
        let plan = SubtitleVideoExportFrameAppendPlan.plan(
            totalFrames: 100,
            cues: [
                .init(startFrame: 0, endFrameExclusive: 10, renderSignature: "a"),
                .init(startFrame: 20, endFrameExclusive: 30, renderSignature: "b")
            ]
        )

        #expect(plan.appendPoints.map(\.frame) == [0, 10, 20, 30])
        #expect(plan.finalLockFrame == 99)
        #expect(plan.totalAppends == 5)
    }

    @Test func hevcPolicyPreservesHdrProfileAndBounds() {
        let parameters = HEVCExportBitratePolicy.parameters(
            width: 3_840,
            height: 2_160,
            fps: 30,
            tier: .high,
            isHDR: true,
            hdrIsHLG: true
        )

        #expect(parameters.profile == .main10)
        #expect(parameters.colorSpace == .bt2020HLG)
        #expect(parameters.averageBitRateBitsPerSecond == 24_900_000)
        #expect(parameters.usesHVC1)
    }

    @Test func hardwarePipelineRemainsBoundedAndDeterministic() {
        #expect(HardwareVideoPipelinePolicy.maximumQueuedFrameCount == 6)
        #expect(HardwareVideoPipelinePolicy.maximumWriterIdleSpins() == 600_000)
        #expect(HardwareVideoPipelinePolicy.finalOutputPerformanceMode == .fastHardware)
        #expect(HardwareVideoPipelinePolicy.transparentAlphaPerformanceMode == .qualityPreserving)
    }
}
