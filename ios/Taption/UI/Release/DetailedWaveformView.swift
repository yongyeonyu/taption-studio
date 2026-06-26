import SwiftUI

struct DetailedWaveformView: View {
    private static let topInset: CGFloat = 0
    private static let bottomInset: CGFloat = 10

    let cache: WaveformLowResolutionCache
    let speechRanges: [WaveformSpeechRange]
    let visibleRange: ClosedRange<TimeInterval>
    let waveformDuration: TimeInterval
    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings
    @Environment(\.displayScale) private var displayScale

    var body: some View {
        Canvas(rendersAsynchronously: TimelineRenderPerformanceTuning.usesAsyncWaveformCanvas) { context, size in
            let rect = CGRect(origin: .zero, size: size)
            let drawingRect = TimelineCanvasPixelAlignmentPolicy.pixelAlignedRect(
                CGRect(
                    x: rect.minX,
                    y: rect.minY + Self.topInset,
                    width: rect.width,
                    height: max(1, rect.height - Self.topInset - Self.bottomInset)
                ),
                displayScale: displayScale
            )
            drawBaseline(in: drawingRect, context: context)
            guard let layout = WaveformVisibleRegionLayout.resolve(
                visibleRange: visibleRange,
                waveformDuration: waveformDuration
            ) else {
                return
            }
            let waveformRect = TimelineCanvasPixelAlignmentPolicy.pixelAlignedRect(
                CGRect(
                    x: drawingRect.minX + drawingRect.width * layout.leadingFraction,
                    y: drawingRect.minY,
                    width: max(1, drawingRect.width * layout.widthFraction),
                    height: drawingRect.height
                ),
                displayScale: displayScale
            )
            drawSpeechOverlayBands(
                speechRanges,
                visibleStart: layout.sampleStart,
                visibleEnd: layout.sampleEnd,
                in: waveformRect,
                context: context
            )
            let columns = cache.columns(
                width: max(1, Int((waveformRect.width * CGFloat(editorInterfaceSettings.waveformColumnWidthMultiplier)).rounded(.up))),
                visibleStart: layout.sampleStart,
                visibleEnd: layout.sampleEnd,
                maxHeight: 14
            )
            drawWaveformColumns(columns, in: waveformRect, context: context)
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
        _ speechRanges: [WaveformSpeechRange],
        visibleStart: TimeInterval,
        visibleEnd: TimeInterval,
        in rect: CGRect,
        context: GraphicsContext
    ) {
        guard rect.width > 0, rect.height > 0 else {
            return
        }

        let fps = FrameClockSync.normalizeFPS(cache.descriptor.fps)
        let snapped = speechRanges.map { range -> WaveformSpeechRange in
            let startFrame = FrameClockSync.frame(for: range.start, fps: fps, mode: .nearest)
            let endFrame = max(startFrame + 1, FrameClockSync.frame(for: range.end, fps: fps, mode: .nearest))
            return WaveformSpeechRange(
                start: FrameClockSync.time(for: startFrame, fps: fps),
                end: FrameClockSync.time(for: endFrame, fps: fps)
            )
        }

        let sorted = snapped.sorted { $0.start < $1.start }
        var merged: [WaveformSpeechRange] = []
        if var current = sorted.first {
            for range in sorted.dropFirst() {
                if range.start <= current.end {
                    current = WaveformSpeechRange(start: current.start, end: max(current.end, range.end))
                } else {
                    merged.append(current)
                    current = range
                }
            }
            merged.append(current)
        }

        let slices = WaveformSpeechOverlayLayout.slices(
            speechRanges: merged,
            visibleStart: visibleStart,
            visibleEnd: visibleEnd
        )
        guard !slices.isEmpty else {
            return
        }

        let overlayColor = Color.red.opacity(0.32)
        let overlayStrokeColor = Color.red.opacity(0.72)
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
        in rect: CGRect,
        context: GraphicsContext
    ) {
        guard !columns.isEmpty, rect.height > 0 else {
            return
        }

        let midY = rect.midY
        let columnWidth = max(1, rect.width / CGFloat(max(1, columns.count)))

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
            let color = editorInterfaceSettings.palette.accentPrimary.opacity(
                editorInterfaceSettings.whiteModeEnabled
                    ? (0.42 + 0.26 * Double(peak))
                    : (0.38 + 0.48 * Double(peak))
            )
            context.fill(Path(columnRect), with: .color(color))
        }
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
