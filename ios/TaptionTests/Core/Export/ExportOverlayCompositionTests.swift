import CoreGraphics
import TaptionVideoOutputKit
import Testing
@testable import Taption

struct ExportOverlayCompositionTests {
    @Test func activeLayersUseHalfOpenTimingAndStableZOrder() {
        let back = ExportOverlayLayerDescriptor(
            stableID: "background",
            payloadKind: .sticker,
            components: [],
            startFrame: 3,
            endFrameExclusive: 8,
            canvasFrame: CGRect(x: 0, y: 0, width: 100, height: 100),
            zIndex: 10,
            contentSignature: "back"
        )
        let front = ExportOverlayLayerDescriptor(
            stableID: "caption",
            payloadKind: .subtitle,
            components: [.subtitleText, .subtitleBackground, .subtitleText],
            startFrame: 3,
            endFrameExclusive: 8,
            canvasFrame: CGRect(x: 10, y: 20, width: 80, height: 30),
            zIndex: 100,
            contentSignature: "front"
        )
        let plan = ExportOverlayCompositionPlan(
            canvasWidth: 1920,
            canvasHeight: 1080,
            fps: 29.97,
            layers: [front, back]
        )

        #expect(plan.activeLayers(at: 2).isEmpty)
        #expect(plan.activeLayers(at: 3).map(\.stableID) == ["background", "caption"])
        #expect(plan.activeLayers(at: 7).count == 2)
        #expect(plan.activeLayers(at: 8).isEmpty)
        #expect(front.components == [.subtitleBackground, .subtitleText])
    }

    @Test func sparseLongTimelineFindsOnlyTheActiveInterval() {
        let layers = (0..<1_000).map { index in
            ExportOverlayLayerDescriptor(
                stableID: "layer-\(index)",
                payloadKind: .freeText,
                components: [],
                startFrame: index * 10,
                endFrameExclusive: index * 10 + 2,
                canvasFrame: CGRect(x: 0, y: 0, width: 100, height: 50),
                zIndex: index,
                contentSignature: "\(index)"
            )
        }
        let plan = ExportOverlayCompositionPlan(
            canvasWidth: 1920,
            canvasHeight: 1080,
            fps: 30,
            layers: layers
        )

        #expect(plan.activeLayers(at: 9_991).map(\.stableID) == ["layer-999"])
        #expect(plan.activeLayers(at: 9_992).isEmpty)
    }
}
