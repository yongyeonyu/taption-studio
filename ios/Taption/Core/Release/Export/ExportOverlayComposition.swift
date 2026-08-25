import CoreGraphics
import TaptionVideoOutputKit

typealias ExportOverlayComponentKind = TaptionVideoOutputKit.ExportOverlayComponentKind
typealias ExportOverlayPayloadKind = TaptionVideoOutputKit.ExportOverlayPayloadKind
typealias ExportOverlayLayerDescriptor = TaptionVideoOutputKit.ExportOverlayLayerDescriptor
typealias ExportOverlayCompositionPlan = TaptionVideoOutputKit.ExportOverlayCompositionPlan

nonisolated enum SubtitleExportOverlayAdapter {
    static func layer(
        stableID: String,
        startFrame: Int,
        endFrameExclusive: Int,
        canvasFrame: CGRect,
        renderedCue: SubtitleVideoExportRenderedCue,
        includesBackground: Bool,
        zIndex: Int = 100
    ) -> ExportOverlayLayerDescriptor {
        var components: [ExportOverlayComponentKind] = [.subtitleText]
        if includesBackground { components.append(.subtitleBackground) }
        if renderedCue.avatarToken != nil || renderedCue.lines.contains(where: { $0.avatarToken != nil }) {
            components.append(.avatar)
        }
        return ExportOverlayLayerDescriptor(
            stableID: stableID,
            payloadKind: .subtitle,
            components: components,
            startFrame: startFrame,
            endFrameExclusive: endFrameExclusive,
            canvasFrame: canvasFrame,
            zIndex: zIndex,
            contentSignature: renderedCue.renderSignature
        )
    }
}
