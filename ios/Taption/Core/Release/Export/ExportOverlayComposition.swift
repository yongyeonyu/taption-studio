import CoreGraphics
import Foundation

/// Semantic components contributed by the first export-overlay adapter.
///
/// These are intentionally independent from the raster implementation. Future
/// sticker, free-text and video adapters can add payload kinds while the ordered
/// timeline and canvas coordinator remain unchanged.
nonisolated enum ExportOverlayComponentKind: String, CaseIterable, Codable, Hashable, Sendable {
    case subtitleBackground = "subtitle_background"
    case subtitleText = "subtitle_text"
    case avatar
}

nonisolated enum ExportOverlayPayloadKind: String, Codable, Sendable {
    case subtitle
    case sticker
    case freeText = "free_text"
    case video
}

nonisolated struct ExportOverlayLayerDescriptor: Equatable, Sendable {
    let stableID: String
    let payloadKind: ExportOverlayPayloadKind
    let components: [ExportOverlayComponentKind]
    let startFrame: Int
    let endFrameExclusive: Int
    let canvasFrame: CGRect
    let opacity: Double
    let zIndex: Int
    let contentSignature: String

    init(
        stableID: String,
        payloadKind: ExportOverlayPayloadKind,
        components: [ExportOverlayComponentKind],
        startFrame: Int,
        endFrameExclusive: Int,
        canvasFrame: CGRect,
        opacity: Double = 1,
        zIndex: Int,
        contentSignature: String
    ) {
        self.stableID = stableID
        self.payloadKind = payloadKind
        self.components = Array(Set(components)).sorted { $0.rawValue < $1.rawValue }
        self.startFrame = max(0, startFrame)
        self.endFrameExclusive = max(max(0, startFrame), endFrameExclusive)
        self.canvasFrame = canvasFrame.standardized
        self.opacity = min(1, max(0, opacity.isFinite ? opacity : 1))
        self.zIndex = zIndex
        self.contentSignature = contentSignature
    }

    func isActive(at frame: Int) -> Bool {
        frame >= startFrame && frame < endFrameExclusive && opacity > 0
    }
}

nonisolated struct ExportOverlayCompositionPlan: Equatable, Sendable {
    let canvasWidth: Int
    let canvasHeight: Int
    let fps: Double
    let layers: [ExportOverlayLayerDescriptor]
    private let layersByStartFrame: [ExportOverlayLayerDescriptor]
    private let intervalTreeLeafCount: Int
    private let intervalMaxEndTree: [Int]

    init(
        canvasWidth: Int,
        canvasHeight: Int,
        fps: Double,
        layers: [ExportOverlayLayerDescriptor]
    ) {
        self.canvasWidth = max(1, canvasWidth)
        self.canvasHeight = max(1, canvasHeight)
        self.fps = FrameClockSync.normalizeFPS(fps)
        let orderedLayers = layers.sorted(by: Self.layerOrder)
        let startOrderedLayers = layers.sorted(by: Self.startFrameOrder)
        var leafCount = 1
        while leafCount < startOrderedLayers.count {
            leafCount *= 2
        }
        var maxEndTree = Array(repeating: Int.min, count: leafCount * 2)
        for (index, layer) in startOrderedLayers.enumerated() {
            maxEndTree[leafCount + index] = layer.endFrameExclusive
        }
        if leafCount > 1 {
            for index in stride(from: leafCount - 1, through: 1, by: -1) {
                maxEndTree[index] = max(maxEndTree[index * 2], maxEndTree[index * 2 + 1])
            }
        }
        self.layers = orderedLayers
        self.layersByStartFrame = startOrderedLayers
        self.intervalTreeLeafCount = leafCount
        self.intervalMaxEndTree = maxEndTree
    }

    var canvasRect: CGRect {
        CGRect(x: 0, y: 0, width: canvasWidth, height: canvasHeight)
    }

    func activeLayers(at frame: Int) -> [ExportOverlayLayerDescriptor] {
        guard frame >= 0, !layersByStartFrame.isEmpty else { return [] }
        var low = 0
        var high = layersByStartFrame.count
        while low < high {
            let midpoint = (low + high) / 2
            if layersByStartFrame[midpoint].startFrame <= frame {
                low = midpoint + 1
            } else {
                high = midpoint
            }
        }
        let startedLayerCount = low
        guard startedLayerCount > 0 else { return [] }
        var active: [ExportOverlayLayerDescriptor] = []
        collectActiveLayers(
            node: 1,
            lowerBound: 0,
            upperBound: intervalTreeLeafCount,
            startedLayerCount: startedLayerCount,
            frame: frame,
            into: &active
        )
        return active.sorted(by: Self.layerOrder)
    }

    /// Interval-tree lookup keeps long subtitle tracks from scanning every
    /// descriptor on every output frame. Nodes whose latest end is already at
    /// or before `frame` are discarded before visiting their leaves.
    private func collectActiveLayers(
        node: Int,
        lowerBound: Int,
        upperBound: Int,
        startedLayerCount: Int,
        frame: Int,
        into active: inout [ExportOverlayLayerDescriptor]
    ) {
        guard lowerBound < startedLayerCount,
              intervalMaxEndTree[node] > frame else {
            return
        }
        if upperBound - lowerBound == 1 {
            guard lowerBound < layersByStartFrame.count else { return }
            let layer = layersByStartFrame[lowerBound]
            if layer.isActive(at: frame) { active.append(layer) }
            return
        }
        let midpoint = (lowerBound + upperBound) / 2
        collectActiveLayers(
            node: node * 2,
            lowerBound: lowerBound,
            upperBound: midpoint,
            startedLayerCount: startedLayerCount,
            frame: frame,
            into: &active
        )
        collectActiveLayers(
            node: node * 2 + 1,
            lowerBound: midpoint,
            upperBound: upperBound,
            startedLayerCount: startedLayerCount,
            frame: frame,
            into: &active
        )
    }

    private static func layerOrder(
        _ lhs: ExportOverlayLayerDescriptor,
        _ rhs: ExportOverlayLayerDescriptor
    ) -> Bool {
        if lhs.zIndex != rhs.zIndex { return lhs.zIndex < rhs.zIndex }
        if lhs.startFrame != rhs.startFrame { return lhs.startFrame < rhs.startFrame }
        return lhs.stableID < rhs.stableID
    }

    private static func startFrameOrder(
        _ lhs: ExportOverlayLayerDescriptor,
        _ rhs: ExportOverlayLayerDescriptor
    ) -> Bool {
        if lhs.startFrame != rhs.startFrame { return lhs.startFrame < rhs.startFrame }
        if lhs.zIndex != rhs.zIndex { return lhs.zIndex < rhs.zIndex }
        return lhs.stableID < rhs.stableID
    }
}

nonisolated enum SubtitleExportOverlayAdapter {
    /// Adapts one existing subtitle raster into the generic layer boundary. Text,
    /// background and avatar remain one atomic subtitle visual so their shared
    /// geometry cannot tear, while the declared components keep their semantics
    /// visible to validation and future adapter routing.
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
