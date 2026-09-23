import Combine
import SwiftUI
import os
import UIKit

/// The existing Canvas remains the ordinary renderer. Clip Edit installs this
/// already-mounted opaque layer above it (and Metal), so an input can move
/// retained source paths before SwiftUI reconciles either underlying surface.
@MainActor
struct TimelineClipEditWaveformHostView: UIViewRepresentable {
    let renderClock: TimelineRenderClock
    let configuration: TimelineWaveformGPUSceneConfiguration
    let settings: EditorInterfaceSettings
    let frameInput: TimelineFrameInput
    let coordinator: SubtitleTimelineCommittedPresentationCoordinator?

    func makeUIView(context: Context) -> TimelineClipEditWaveformUIView {
        let view = TimelineClipEditWaveformUIView()
        view.configure(configuration, settings: settings)
        view.applyFrame(frameInput)
        view.bind(coordinator)
        renderClock.setContentTranslationConsumer(owner: view) { [weak view] _, input in
            view?.applyFrame(input)
        }
        view.onDismantle = { [renderClock, weak view] in
            guard let view else { return }
            view.bind(nil)
            renderClock.removeContentTranslationConsumer(owner: view)
        }
        return view
    }

    func updateUIView(_ view: TimelineClipEditWaveformUIView, context: Context) {
        view.configure(configuration, settings: settings)
        view.applyFrame(frameInput)
        view.bind(coordinator)
    }

    static func dismantleUIView(_ view: TimelineClipEditWaveformUIView, coordinator: ()) {
        view.onDismantle?()
    }
}

@MainActor
final class TimelineClipEditWaveformUIView: UIView, SubtitleTimelineCommittedPresentationConsumer {
    private struct Node {
        let source: Range<Int>
        let width: CGFloat
        let container: CALayer
        let waveform: CAShapeLayer
    }

    var onDismantle: (() -> Void)?
    private weak var coordinator: SubtitleTimelineCommittedPresentationCoordinator?
    private var configuration: TimelineWaveformGPUSceneConfiguration?
    private var settings: EditorInterfaceSettings?
    private var frameInput: TimelineFrameInput?
    private var frameMap: TimelineClipEditFrameMap?
    private var retainedWaveformCache: WaveformLowResolutionCache?
    private var retainedWaveformSourceID: String?
    private var retainedWaveformRevision: UInt64?
    private var retainedWaveformSpeechRanges: [WaveformSpeechRange]?
    private var nodes: [String: Node] = [:]
    private var generation: UInt64 = 0
    private let columnCache = WaveformColumnRenderCache()
    private let pathCache = WaveformColumnPathCache()
    private(set) var pathPreparationCount = 0

    override init(frame: CGRect) {
        super.init(frame: frame)
        isHidden = true
        isUserInteractionEnabled = false
        isAccessibilityElement = false
        clipsToBounds = true
        isOpaque = true
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    func bind(_ coordinator: SubtitleTimelineCommittedPresentationCoordinator?) {
        guard self.coordinator !== coordinator else { return }
        self.coordinator?.unregister(self)
        self.coordinator = coordinator
        coordinator?.register(self)
    }

    func configure(_ configuration: TimelineWaveformGPUSceneConfiguration,
                   settings: EditorInterfaceSettings) {
        // The source cache is immutable for a live permutation. A late cache
        // replacement must not be interpreted in the old source frame domain.
        guard frameMap == nil else { return }
        self.configuration = configuration
        self.settings = settings
        backgroundColor = configuration.backgroundColor
    }

    func applyFrame(_ input: TimelineFrameInput) {
        frameInput = input
        render()
    }

    func applyCommittedSubtitlePresentation(_ packet: SubtitleTimelineCommittedPresentationPacket)
        -> SubtitleTimelineCommittedPresentationReceipt {
        // Subtitle publication does not prove that replacement waveform peaks
        // are resident. The session's explicit cancellation/end packet owns
        // restoration; never expose stale underlying peaks on a text commit.
        .init(applied: true, revision: packet.revision,
              elapsedMilliseconds: 0, visibleNodeCount: nodes.count)
    }

    func applyLiveSubtitlePresentation(_ packet: SubtitleTimelineLivePresentationPacket)
        -> SubtitleTimelineLivePresentationReceipt {
        let start = ProcessInfo.processInfo.systemUptime
        var applied = packet.generation >= generation
        if applied, packet.phase == .cancelled {
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            isHidden = true
            for node in nodes.values { node.container.removeFromSuperlayer() }
            nodes.removeAll(keepingCapacity: true)
            frameMap = nil
            retainedWaveformCache = nil
            retainedWaveformSourceID = nil
            retainedWaveformRevision = nil
            retainedWaveformSpeechRanges = nil
            CATransaction.commit()
        } else if applied, let map = packet.clipEditFrameMap {
            if frameMap == nil {
                let previousCache = retainedWaveformCache
                let previousSourceID = retainedWaveformSourceID
                let previousRevision = retainedWaveformRevision
                let previousSpeechRanges = retainedWaveformSpeechRanges
                if let retainedWaveformCache = map.retainedWaveformCache {
                    self.retainedWaveformCache = retainedWaveformCache
                    retainedWaveformSourceID = map.sourceWaveformID
                    retainedWaveformRevision = map.sourceWaveformRevision
                    retainedWaveformSpeechRanges = map.retainedWaveformSpeechRanges
                }
                applied = prepare(map)
                if !applied {
                    retainedWaveformCache = previousCache
                    retainedWaveformSourceID = previousSourceID
                    retainedWaveformRevision = previousRevision
                    retainedWaveformSpeechRanges = previousSpeechRanges
                }
            }
            if applied {
                let sourceID = retainedWaveformSourceID
                    ?? configuration?.cache.descriptor.sourceID
                let sourceRevision = retainedWaveformRevision
                    ?? configuration?.waveformRevision
                applied = map.sourceWaveformID == sourceID
                    && map.sourceWaveformRevision == sourceRevision
                    && (frameMap == nil || frameMap?.sourceTotalFrames == map.sourceTotalFrames)
                    && map.spans.allSatisfy { nodes[$0.clipID]?.source == $0.source }
            }
            if applied {
                frameMap = map
                render()
            }
        }
        if applied { generation = packet.generation }
        return .init(applied: applied, generation: packet.generation,
                     elapsedMilliseconds: (ProcessInfo.processInfo.systemUptime - start) * 1_000,
                     visibleNodeCount: nodes.count)
    }

    private func prepare(_ map: TimelineClipEditFrameMap) -> Bool {
        guard let configuration, let settings, let input = frameInput else {
            return false
        }
        let cache = retainedWaveformCache ?? configuration.cache
        guard input.contentWidth.isFinite, input.contentWidth > 0,
              configuration.height.isFinite, configuration.height > 0,
              !cache.isEmpty,
              map.sourceWaveformID == (retainedWaveformSourceID
                ?? cache.descriptor.sourceID),
              map.sourceWaveformRevision == (retainedWaveformRevision
                ?? configuration.waveformRevision) else { return false }
        let fps = cache.descriptor.fps
        guard fps.isFinite, fps > 0,
              FrameClockSync.frame(for: cache.descriptor.duration, fps: fps)
                == map.sourceTotalFrames else { return false }
        for span in map.spans {
            let width = CGFloat(span.source.count) / CGFloat(map.totalFrames) * input.contentWidth
            let sampleCount = min(
                max(1, Int(ceil(Double(cache.descriptor.sourcePeakCount)
                    * Double(span.source.count) / Double(map.sourceTotalFrames)))),
                DetailedWaveformLayout.highResolutionColumnCount(width: width,
                                                                 displayScale: configuration.displayScale)
            )
            let start = FrameClockSync.time(for: span.source.lowerBound, fps: fps)
            let end = FrameClockSync.time(for: span.source.upperBound, fps: fps)
            let signature = WaveformColumnRenderSignature(cache: cache,
                width: sampleCount, visibleStart: start, visibleEnd: end, maxHeight: 14)
            let columns = columnCache.columns(cache: cache, width: sampleCount,
                visibleStart: start, visibleEnd: end, maxHeight: 14, signature: signature)
            let rect = DetailedWaveformLayout.drawingRect(
                in: CGRect(x: 0, y: 0, width: width, height: configuration.height))
            let container = CALayer()
            container.anchorPoint = .zero
            container.masksToBounds = true
            container.bounds = CGRect(x: 0, y: 0, width: width, height: configuration.height)
            let speech = CAShapeLayer()
            let speechPath = CGMutablePath()
            for slice in WaveformSpeechOverlayLayout.slices(
                speechRanges: retainedWaveformSpeechRanges ?? configuration.speechRanges,
                    visibleStart: start, visibleEnd: end) {
                speechPath.addRect(CGRect(x: rect.width * slice.leadingFraction,
                    y: rect.minY + 1, width: max(1, ceil(rect.width * slice.widthFraction)),
                    height: max(0, rect.height - 2)))
            }
            speech.path = speechPath
            speech.fillColor = configuration.speechFillColor.cgColor
            speech.strokeColor = configuration.speechStrokeColor.cgColor
            speech.lineWidth = 0.8
            container.addSublayer(speech)
            let waveform = CAShapeLayer()
            waveform.path = pathCache.path(columns: columns, renderSignature: signature, rect: rect,
                displayScale: configuration.displayScale, settings: settings).cgPath
            container.addSublayer(waveform)
            layer.addSublayer(container)
            nodes[span.clipID] = Node(source: span.source, width: width,
                                      container: container, waveform: waveform)
            pathPreparationCount += 1
        }
        return true
    }

    private func render() {
        guard let map = frameMap, let input = frameInput, let configuration else { return }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        for node in nodes.values { node.container.isHidden = true }
        for slice in map.visibleSlices(contentOffsetX: input.contentOffsetX,
                                       contentWidth: input.contentWidth,
                                       viewportWidth: input.viewportWidth) {
            guard let node = nodes[slice.clipID] else { continue }
            let x = slice.sourceContentOffsetX + CGFloat(slice.sourceClipFrames.lowerBound)
                / CGFloat(map.sourceTotalFrames) * slice.sourceContentWidth
            let width = CGFloat(slice.sourceClipFrames.count)
                / CGFloat(map.sourceTotalFrames) * slice.sourceContentWidth
            node.container.isHidden = false
            node.container.position = CGPoint(x: x, y: 0)
            node.container.setAffineTransform(CGAffineTransform(scaleX: width / node.width, y: 1))
            let active = configuration.followsPlayheadClipHighlightDuringPlayback
                && slice.destinationClipFrames.contains(input.playheadFrame)
            let color = active ? configuration.activeWaveformColor : configuration.inactiveWaveformColor
            node.waveform.fillColor = color.withAlphaComponent(
                TimelineWaveformVisualStylePolicy.opacity(isPlayheadClip: active,
                    whiteModeEnabled: configuration.whiteModeEnabled)).cgColor
        }
        isHidden = false
        CATransaction.commit()
    }
}

nonisolated enum DetailedWaveformLayout {
    static let verticalInsetRatio: CGFloat = 0.05

    /// The retained Canvas is the synchronous drag surface. Resolve its samples
    /// on the device-pixel grid, matching the Metal scene used when the gesture
    /// is idle, so switching owners never changes apparent resolution.
    static func highResolutionColumnCount(
        width: CGFloat,
        displayScale: CGFloat
    ) -> Int {
        guard width.isFinite, width > 0 else { return 0 }
        let scale = displayScale.isFinite ? max(1, displayScale) : 1
        return max(1, Int((width * scale).rounded(.up)))
    }

    static func drawingRect(in bounds: CGRect) -> CGRect {
        let inset = max(0, bounds.height) * verticalInsetRatio
        return CGRect(
            x: bounds.minX,
            y: bounds.minY + inset,
            width: bounds.width,
            height: max(1, bounds.height - inset * 2)
        )
    }

    static func symmetricColumnRect(
        x: CGFloat,
        width: CGFloat,
        amplitude: CGFloat,
        in bounds: CGRect,
        displayScale: CGFloat
    ) -> CGRect {
        let resolvedAmplitude = amplitude.isFinite ? max(0, amplitude) : 0
        let physicalPixel = 1 / max(displayScale, 1)
        let halfHeight = min(
            max(0, bounds.height) / 2,
            max(resolvedAmplitude, physicalPixel / 2)
        )
        return CGRect(
            x: x,
            y: bounds.midY - halfHeight,
            width: max(physicalPixel, width),
            height: halfHeight * 2
        )
    }
}

struct DetailedWaveformView: View {
    let cache: WaveformLowResolutionCache
    let speechRanges: [WaveformSpeechRange]
    let visibleRange: ClosedRange<TimeInterval>
    let waveformDuration: TimeInterval
    var playheadClipRange: WaveformClipHighlightRange?
    var usesResidentStaticSurface = false
    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings
    @Environment(\.displayScale) private var displayScale
    @StateObject private var speechOverlayMergeCache = WaveformSpeechOverlayMergeCache()
    @StateObject private var columnRenderCache = WaveformColumnRenderCache()
    @StateObject private var columnPathCache = WaveformColumnPathCache()

    var body: some View {
        let mergedSpeechRanges = speechOverlayMergeCache.mergedRanges(
            speechRanges: speechRanges,
            fps: cache.descriptor.fps
        )
        GeometryReader { proxy in
            let rect = CGRect(origin: .zero, size: proxy.size)
            let drawingRect = TimelineCanvasPixelAlignmentPolicy.pixelAlignedRect(
                DetailedWaveformLayout.drawingRect(in: rect),
                displayScale: displayScale
            )
            let frameCoverage = WaveformAbsoluteFrameCoverage(
                waveformDuration: waveformDuration,
                fps: cache.descriptor.fps
            )
            let layout = frameCoverage.visibleLayout(for: visibleRange)
            let waveformRect = layout.map { layout in
                TimelineCanvasPixelAlignmentPolicy.pixelAlignedRect(
                    CGRect(
                        x: drawingRect.minX + drawingRect.width * layout.leadingFraction,
                        y: drawingRect.minY,
                        width: max(1, drawingRect.width * layout.widthFraction),
                        height: drawingRect.height
                    ),
                    displayScale: displayScale
                )
            }
            let columnRenderMaxHeight = 14
            let waveformColumnWidth = waveformRect.map {
                DetailedWaveformLayout.highResolutionColumnCount(
                    width: $0.width,
                    displayScale: displayScale
                )
            }
            let renderSignature = layout.flatMap { layout -> WaveformColumnRenderSignature? in
                guard let waveformColumnWidth else { return nil }
                return WaveformColumnRenderSignature(
                    cache: cache,
                    width: waveformColumnWidth,
                    visibleStart: layout.sampleStart,
                    visibleEnd: layout.sampleEnd,
                    maxHeight: columnRenderMaxHeight
                )
            }
            let columns = layout.flatMap { layout -> [WaveformCacheColumn]? in
                guard let waveformColumnWidth,
                      let renderSignature else { return nil }
                return columnRenderCache.columns(
                    cache: cache,
                    width: waveformColumnWidth,
                    visibleStart: layout.sampleStart,
                    visibleEnd: layout.sampleEnd,
                    maxHeight: columnRenderMaxHeight,
                    signature: renderSignature
                )
            } ?? []
            Canvas(rendersAsynchronously: TimelineRenderPerformanceTuning.usesAsyncWaveformCanvas) { context, _ in
                let signpost = PerfSignpost.waveformSignposter.beginAnimationInterval(
                    PerfSignpost.WaveformPhase.canvasEncoding.signpostName
                )
                defer {
                    PerfSignpost.waveformSignposter.endInterval(
                        PerfSignpost.WaveformPhase.canvasEncoding.signpostName,
                        signpost
                    )
                }
                guard let layout,
                      let waveformRect,
                      let renderSignature else {
                    return
                }
                drawSpeechOverlayBands(
                    mergedSpeechRanges,
                    visibleStart: layout.sampleStart,
                    visibleEnd: layout.sampleEnd,
                    in: waveformRect,
                    context: context
                )
                drawWaveformColumns(
                    columns,
                    renderSignature: renderSignature,
                    visibleStart: layout.sampleStart,
                    visibleEnd: layout.sampleEnd,
                    playheadClipRange: playheadClipRange,
                    in: waveformRect,
                    context: context
                )
            }
            .id(renderSignature)
            .timelineResidentStaticDrawingGroupIfNeeded(
                usesResidentStaticSurface
                    && TimelineRenderPerformanceTuning.usesTimelineWaveformDrawingGroup
            )
        }
        .overlay {
            Rectangle()
                .fill(Color.clear)
        }
    }

    private func drawSpeechOverlayBands(
        _ mergedSpeechRanges: [WaveformSpeechRange],
        visibleStart: TimeInterval,
        visibleEnd: TimeInterval,
        in rect: CGRect,
        context: GraphicsContext
    ) {
        guard rect.width > 0, rect.height > 0 else {
            return
        }

        let slices = WaveformSpeechOverlayLayout.slices(
            speechRanges: mergedSpeechRanges,
            visibleStart: visibleStart,
            visibleEnd: visibleEnd
        )
        guard !slices.isEmpty else {
            return
        }

        let overlayColor = editorInterfaceSettings.palette.destructiveAccent.opacity(0.20)
        let overlayStrokeColor = editorInterfaceSettings.palette.destructiveAccent.opacity(0.55)
        for slice in slices {
            let x = rect.minX + rect.width * CGFloat(slice.leadingFraction)
            let width = max(1, ceil(rect.width * CGFloat(slice.widthFraction)))
            let overlayRect = TimelineCanvasPixelAlignmentPolicy.pixelAlignedRect(
                CGRect(
                    x: x,
                    y: rect.minY,
                    width: width,
                    height: rect.height
                ),
                displayScale: displayScale
            )
            let visibleOverlayRect = TimelineCanvasPixelAlignmentPolicy.pixelAlignedRect(
                overlayRect.insetBy(dx: 0, dy: 1),
                displayScale: displayScale
            )
            context.fill(Path(visibleOverlayRect), with: .color(overlayColor))
            context.stroke(Path(visibleOverlayRect), with: .color(overlayStrokeColor), lineWidth: 0.8)
        }
    }

    private func drawWaveformColumns(
        _ columns: [WaveformCacheColumn],
        renderSignature: WaveformColumnRenderSignature,
        visibleStart: TimeInterval,
        visibleEnd: TimeInterval,
        playheadClipRange: WaveformClipHighlightRange?,
        in rect: CGRect,
        context: GraphicsContext
    ) {
        guard !columns.isEmpty, rect.height > 0 else {
            return
        }

        let columnCellWidth = rect.width / CGFloat(max(1, columns.count))
        let visibleDuration = max(0.001, visibleEnd - visibleStart)
        let waveformPath = columnPathCache.path(
            columns: columns,
            renderSignature: renderSignature,
            rect: rect,
            displayScale: displayScale,
            settings: editorInterfaceSettings
        )

        // One fill per visual role keeps the same device-pixel column geometry
        // without asking SwiftUI to resolve the palette and encode thousands
        // of individual draw commands on every live playhead frame.
        let inactiveOpacity = TimelineWaveformVisualStylePolicy.opacity(
            isPlayheadClip: false,
            whiteModeEnabled: editorInterfaceSettings.whiteModeEnabled
        )
        guard let activeColumnRange = activeColumnRange(
            playheadClipRange: playheadClipRange,
            visibleStart: visibleStart,
            visibleDuration: visibleDuration,
            columnCount: columns.count
        ) else {
            context.fill(
                waveformPath,
                with: .color(
                    editorInterfaceSettings.palette.inactiveWaveformAccent
                        .opacity(inactiveOpacity)
                )
            )
            return
        }

        let activeMinX = rect.minX + CGFloat(activeColumnRange.lowerBound) * columnCellWidth
        let activeMaxX = rect.minX + CGFloat(activeColumnRange.upperBound) * columnCellWidth
        if activeMinX > rect.minX {
            var leadingContext = context
            leadingContext.clip(to: Path(CGRect(
                x: rect.minX,
                y: rect.minY,
                width: activeMinX - rect.minX,
                height: rect.height
            )))
            leadingContext.fill(
                waveformPath,
                with: .color(
                    editorInterfaceSettings.palette.inactiveWaveformAccent
                        .opacity(inactiveOpacity)
                )
            )
        }
        if activeMaxX < rect.maxX {
            var trailingContext = context
            trailingContext.clip(to: Path(CGRect(
                x: activeMaxX,
                y: rect.minY,
                width: rect.maxX - activeMaxX,
                height: rect.height
            )))
            trailingContext.fill(
                waveformPath,
                with: .color(
                    editorInterfaceSettings.palette.inactiveWaveformAccent
                        .opacity(inactiveOpacity)
                )
            )
        }
        var activeContext = context
        activeContext.clip(to: Path(CGRect(
            x: activeMinX,
            y: rect.minY,
            width: max(0, activeMaxX - activeMinX),
            height: rect.height
        )))
        let activeOpacity = TimelineWaveformVisualStylePolicy.opacity(
            isPlayheadClip: true,
            whiteModeEnabled: editorInterfaceSettings.whiteModeEnabled
        )
        activeContext.fill(
            waveformPath,
            with: .color(
                editorInterfaceSettings.palette.waveformAccent
                    .opacity(activeOpacity)
            )
        )
    }

    private func activeColumnRange(
        playheadClipRange: WaveformClipHighlightRange?,
        visibleStart: TimeInterval,
        visibleDuration: TimeInterval,
        columnCount: Int
    ) -> Range<Int>? {
        guard let playheadClipRange,
              columnCount > 0 else { return nil }
        let startFraction = (playheadClipRange.start - visibleStart) / visibleDuration
        let endFraction = (playheadClipRange.end - visibleStart) / visibleDuration
        let first = max(
            0,
            min(columnCount, Int(ceil(Double(columnCount) * startFraction - 0.5)))
        )
        let end = max(
            first,
            min(columnCount, Int(ceil(Double(columnCount) * endFraction - 0.5)))
        )
        guard first < end else { return nil }
        return first..<end
    }
}

@MainActor
private final class WaveformColumnPathCache: ObservableObject {
    private struct Signature: Equatable {
        let render: WaveformColumnRenderSignature
        let rect: CGRect
        let displayScale: CGFloat
        let columnWidthMultiplier: Double
        let waveformFloor: Double
        let waveformHeightScale: Double
    }

    private var signature: Signature?
    private var cachedPath = Path()

    func path(
        columns: [WaveformCacheColumn],
        renderSignature: WaveformColumnRenderSignature,
        rect: CGRect,
        displayScale: CGFloat,
        settings: EditorInterfaceSettings
    ) -> Path {
        let nextSignature = Signature(
            render: renderSignature,
            rect: rect,
            displayScale: displayScale,
            columnWidthMultiplier: settings.waveformColumnWidthMultiplier,
            waveformFloor: settings.waveformFloor,
            waveformHeightScale: settings.waveformHeightScale
        )
        if nextSignature == signature {
            return cachedPath
        }

        let columnCellWidth = rect.width / CGFloat(max(1, columns.count))
        let physicalPixel = 1 / max(displayScale, 1)
        let columnWidth = max(
            physicalPixel,
            columnCellWidth * CGFloat(settings.waveformColumnWidthMultiplier)
        )
        var path = Path()
        for (index, column) in columns.enumerated() {
            let amplitude = settings.waveformAmplitude(
                forPeak: Double(column.peak),
                availableHeight: rect.height
            )
            let symmetricColumnRect = DetailedWaveformLayout.symmetricColumnRect(
                x: rect.minX + (CGFloat(index) + 0.5) * columnCellWidth
                    - columnWidth * 0.5,
                width: columnWidth,
                amplitude: amplitude,
                in: rect,
                displayScale: displayScale
            )
            path.addRect(
                TimelineCanvasPixelAlignmentPolicy.pixelAlignedRect(
                    symmetricColumnRect,
                    displayScale: displayScale
                )
            )
        }
        signature = nextSignature
        cachedPath = path
        return path
    }
}

nonisolated struct WaveformClipHighlightRange: Equatable, Sendable {
    let start: TimeInterval
    let end: TimeInterval

    nonisolated init(start: TimeInterval, end: TimeInterval) {
        self.start = min(start, end)
        self.end = max(start, end)
    }

    nonisolated func contains(_ time: TimeInterval) -> Bool {
        time >= start && time < end
    }
}

nonisolated struct WaveformSpeechOverlaySlice: Equatable, Sendable {
    let leadingFraction: Double
    let widthFraction: Double
}

nonisolated enum WaveformSpeechOverlayLayout {
    nonisolated static func slices(
        speechRanges: [WaveformSpeechRange],
        visibleStart: TimeInterval,
        visibleEnd: TimeInterval
    ) -> [WaveformSpeechOverlaySlice] {
        let clampedStart = min(visibleStart, visibleEnd)
        let clampedEnd = max(visibleStart, visibleEnd)
        let visibleDuration = clampedEnd - clampedStart
        guard visibleDuration > 0 else {
            return []
        }

        return speechRanges.compactMap { range in
            let start = max(clampedStart, range.start)
            let end = min(clampedEnd, range.end)
            guard end > start else {
                return nil
            }

            return WaveformSpeechOverlaySlice(
                leadingFraction: (start - clampedStart) / visibleDuration,
                widthFraction: (end - start) / visibleDuration
            )
        }
    }
}
