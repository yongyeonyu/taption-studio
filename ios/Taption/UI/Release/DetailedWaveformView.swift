import SwiftUI
import os

struct DetailedWaveformView: View {
    private static let topInset: CGFloat = 0
    private static let bottomInset: CGFloat = 10

    let cache: WaveformLowResolutionCache
    let speechRanges: [WaveformSpeechRange]
    let visibleRange: ClosedRange<TimeInterval>
    let waveformDuration: TimeInterval
    var selectedClipRange: WaveformClipHighlightRange?
    var playheadClipRange: WaveformClipHighlightRange?
    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings
    @Environment(\.displayScale) private var displayScale
    @StateObject private var speechOverlayMergeCache = WaveformSpeechOverlayMergeCache()
    @StateObject private var columnRenderCache = WaveformColumnRenderCache()

    var body: some View {
        let mergedSpeechRanges = speechOverlayMergeCache.mergedRanges(
            speechRanges: speechRanges,
            fps: cache.descriptor.fps
        )
        GeometryReader { proxy in
            let rect = CGRect(origin: .zero, size: proxy.size)
            let drawingRect = TimelineCanvasPixelAlignmentPolicy.pixelAlignedRect(
                CGRect(
                    x: rect.minX,
                    y: rect.minY + Self.topInset,
                    width: rect.width,
                    height: max(1, rect.height - Self.topInset - Self.bottomInset)
                ),
                displayScale: displayScale
            )
            let layout = WaveformVisibleRegionLayout.resolve(
                visibleRange: visibleRange,
                waveformDuration: waveformDuration
            )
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
                max(1, Int(($0.width * CGFloat(editorInterfaceSettings.waveformColumnWidthMultiplier)).rounded(.up)))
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
                drawBaseline(in: drawingRect, context: context)
                guard let layout,
                      let waveformRect else {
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
                    visibleStart: layout.sampleStart,
                    visibleEnd: layout.sampleEnd,
                    selectedClipRange: selectedClipRange,
                    playheadClipRange: playheadClipRange,
                    in: waveformRect,
                    context: context
                )
            }
            .id(renderSignature)
        }
        .overlay {
            Rectangle()
                .fill(Color.clear)
        }
    }

    private func drawBaseline(in rect: CGRect, context: GraphicsContext) {
        let centerY = TimelineCanvasPixelAlignmentPolicy.pixelAlignedStrokeCenter(
            rect.midY,
            lineWidth: 1,
            displayScale: displayScale
        )
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: centerY))
        path.addLine(to: CGPoint(x: rect.maxX, y: centerY))
        context.stroke(path, with: .color(editorInterfaceSettings.palette.divider.opacity(0.64)), lineWidth: 1)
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

        let overlayColor = Color.red.opacity(0.20)
        let overlayStrokeColor = Color.red.opacity(0.55)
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
        visibleStart: TimeInterval,
        visibleEnd: TimeInterval,
        selectedClipRange: WaveformClipHighlightRange?,
        playheadClipRange: WaveformClipHighlightRange?,
        in rect: CGRect,
        context: GraphicsContext
    ) {
        guard !columns.isEmpty, rect.height > 0 else {
            return
        }

        let midY = rect.midY
        let columnWidth = max(1, rect.width / CGFloat(max(1, columns.count)))
        let visibleDuration = max(0.001, visibleEnd - visibleStart)

        for (index, column) in columns.enumerated() {
            let peak = CGFloat(editorInterfaceSettings.adjustedWaveformPeak(Double(column.peak)))
            let amplitude = editorInterfaceSettings.waveformAmplitude(forPeak: Double(column.peak), availableHeight: rect.height)
            guard amplitude > 0 else { continue }
            let x = rect.minX + CGFloat(index) * columnWidth
            let columnRect = TimelineCanvasPixelAlignmentPolicy.pixelAlignedRect(
                CGRect(
                    x: x,
                    y: midY - amplitude,
                    width: max(1, columnWidth),
                    height: max(1, amplitude * 2)
                ),
                displayScale: displayScale
            )
            let columnTime = visibleStart
                + visibleDuration * ((Double(index) + 0.5) / Double(max(1, columns.count)))
            let color = waveformColumnColor(
                peak: peak,
                isSelectedClip: selectedClipRange?.contains(columnTime) == true,
                isPlayheadClip: playheadClipRange?.contains(columnTime) == true
            )
            context.fill(Path(columnRect), with: .color(color))
        }
    }

    private func waveformColumnColor(
        peak: CGFloat,
        isSelectedClip: Bool,
        isPlayheadClip: Bool
    ) -> Color {
        if isSelectedClip {
            return NLEClipStripVisualStyle.selectedFill.opacity(
                editorInterfaceSettings.whiteModeEnabled
                    ? (0.54 + 0.24 * Double(peak))
                    : (0.58 + 0.34 * Double(peak))
            )
        }
        if isPlayheadClip {
            return NLEClipStripVisualStyle.playheadFill.opacity(
                editorInterfaceSettings.whiteModeEnabled
                    ? (0.50 + 0.24 * Double(peak))
                    : (0.54 + 0.32 * Double(peak))
            )
        }
        return editorInterfaceSettings.palette.accentPrimary.opacity(
            editorInterfaceSettings.whiteModeEnabled
                ? (0.42 + 0.26 * Double(peak))
                : (0.38 + 0.48 * Double(peak))
        )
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
