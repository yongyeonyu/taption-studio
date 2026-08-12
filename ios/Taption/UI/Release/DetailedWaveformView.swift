import Combine
import SwiftUI
import os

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
