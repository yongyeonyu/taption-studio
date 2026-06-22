import Foundation
import SwiftUI

struct DetailedWaveformView: View {
    let cache: WaveformLowResolutionCache
    let speechRanges: [WaveformSpeechRange]
    let visibleRange: ClosedRange<TimeInterval>
    let waveformDuration: TimeInterval
    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings
    @State private var speechRangeMemo = WaveformSpeechRangeRenderMemo()
    @State private var columnMemo = DetailedWaveformColumnMemo()

    var body: some View {
        let renderSpeechRanges = speechRangeMemo.snappedAndMergedSpeechRanges(
            speechRanges,
            sourceID: cache.descriptor.sourceID,
            fps: cache.descriptor.fps
        )
        let renderBackend = TimelineRenderSurfaceView.resolvedBackend(
            TimelineRenderPerformanceTuning.timelineRenderBackend
        )
        Group {
            if renderBackend == .swiftui {
                Canvas(rendersAsynchronously: true) { context, size in
                    let drawingRect = WaveformRenderPrimitiveFactory.drawingRect(size: size)
                    drawBaseline(in: drawingRect, context: context)
                    guard let layout = WaveformVisibleRegionLayout.resolve(
                        visibleRange: visibleRange,
                        waveformDuration: waveformDuration
                    ) else {
                        return
                    }
                    let waveformRect = WaveformRenderPrimitiveFactory.waveformRect(
                        drawingRect: drawingRect,
                        layout: layout
                    )
                    drawSpeechOverlayBands(
                        renderSpeechRanges,
                        visibleStart: layout.sampleStart,
                        visibleEnd: layout.sampleEnd,
                        in: waveformRect,
                        context: context
                    )
                    let columns = waveformColumns(
                        waveformRect: waveformRect,
                        visibleStart: layout.sampleStart,
                        visibleEnd: layout.sampleEnd,
                        renderSpeechRanges: renderSpeechRanges
                    )
                    drawWaveformColumns(columns, in: waveformRect, context: context)
                }
            } else {
                GeometryReader { proxy in
                    TimelineRenderSurfaceView(
                        packet: waveformRenderPacket(
                            size: proxy.size,
                            backend: renderBackend,
                            renderSpeechRanges: renderSpeechRanges
                        )
                    )
                }
            }
        }
        .overlay {
            Rectangle()
                .fill(Color.clear)
        }
    }

    private func drawBaseline(in rect: CGRect, context: GraphicsContext) {
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.midY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.midY))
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

        let slices = WaveformSpeechOverlayLayout.slices(
            speechRanges: speechRanges,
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
            let overlayRect = CGRect(
                x: floor(x),
                y: rect.minY,
                width: width,
                height: rect.height
            )
            let visibleOverlayRect = overlayRect.insetBy(dx: 0, dy: 1)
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
            let columnRect = CGRect(
                x: floor(x),
                y: midY - amplitude,
                width: max(1, ceil(columnWidth)),
                height: max(1, amplitude * 2)
            )
            let color = editorInterfaceSettings.palette.accentPrimary.opacity(
                editorInterfaceSettings.whiteModeEnabled
                    ? (0.42 + 0.26 * Double(peak))
                    : (0.38 + 0.48 * Double(peak))
            )
            context.fill(Path(columnRect), with: .color(color))
        }
    }

    private func waveformColumns(
        waveformRect: CGRect,
        visibleStart: TimeInterval,
        visibleEnd: TimeInterval,
        renderSpeechRanges: [WaveformSpeechRange]
    ) -> [WaveformCacheColumn] {
        columnMemo.columns(
            cache: cache,
            width: WaveformRenderPrimitiveFactory.columnSampleWidth(
                waveformRect: waveformRect,
                editorInterfaceSettings: editorInterfaceSettings
            ),
            visibleStart: visibleStart,
            visibleEnd: visibleEnd,
            maxHeight: 14,
            speechRanges: renderSpeechRanges
        )
    }

    private func waveformRenderPacket(
        size: CGSize,
        backend: TimelineRenderBackend,
        renderSpeechRanges: [WaveformSpeechRange]
    ) -> TimelineRenderPacket {
        let layout = TimelineViewportLayout(
            viewportWidth: max(1, size.width),
            contentWidth: max(1, size.width),
            contentOffsetX: 0,
            playheadContentX: 0,
            playheadScreenX: 0,
            isPlayheadVisible: false
        )
        let drawingRect = WaveformRenderPrimitiveFactory.drawingRect(size: size)
        let rectPrimitives: [TimelineRenderRectPrimitive]
        if let visibleLayout = WaveformVisibleRegionLayout.resolve(
            visibleRange: visibleRange,
            waveformDuration: waveformDuration
        ) {
            let waveformRect = WaveformRenderPrimitiveFactory.waveformRect(
                drawingRect: drawingRect,
                layout: visibleLayout
            )
            let columns = waveformColumns(
                waveformRect: waveformRect,
                visibleStart: visibleLayout.sampleStart,
                visibleEnd: visibleLayout.sampleEnd,
                renderSpeechRanges: renderSpeechRanges
            )
            rectPrimitives = WaveformRenderPrimitiveFactory.rectPrimitives(
                drawingRect: drawingRect,
                waveformRect: waveformRect,
                columns: columns,
                speechRanges: renderSpeechRanges,
                visibleStart: visibleLayout.sampleStart,
                visibleEnd: visibleLayout.sampleEnd,
                editorInterfaceSettings: editorInterfaceSettings
            )
        } else {
            rectPrimitives = WaveformRenderPrimitiveFactory.baselinePrimitives(
                drawingRect: drawingRect,
                palette: editorInterfaceSettings.palette
            )
        }

        return TimelineRenderPacket.make(
            backend: backend,
            interactionMode: .normal,
            layout: layout,
            surfaceHeight: max(1, size.height),
            rectPrimitives: rectPrimitives,
            totalFrames: 1,
            currentFrame: 0,
            fps: cache.descriptor.fps,
            renderBlocks: [],
            activeSubtitleID: nil,
            selectedSubtitleID: nil,
            editingSubtitleID: nil,
            restoredLastEditedSubtitleID: nil,
            overlappingSubtitleIDs: [],
            boundaryDragAdjustedSegmentIDs: [],
            longPressSelectedSegmentIDs: [],
            mergePreviewCandidateSegmentIDs: [],
            palette: editorInterfaceSettings.palette,
            displayHz: PlaybackRefreshClock.supportedDisplayFPS()
        )
    }
}

@MainActor
enum WaveformRenderPrimitiveFactory {
    static let topInset: CGFloat = 0
    static let bottomInset: CGFloat = 10

    static func drawingRect(size: CGSize) -> CGRect {
        CGRect(
            x: 0,
            y: topInset,
            width: size.width,
            height: max(1, size.height - topInset - bottomInset)
        )
    }

    static func waveformRect(
        drawingRect: CGRect,
        layout: WaveformVisibleRegionLayout
    ) -> CGRect {
        CGRect(
            x: drawingRect.minX + drawingRect.width * layout.leadingFraction,
            y: drawingRect.minY,
            width: max(1, drawingRect.width * layout.widthFraction),
            height: drawingRect.height
        )
    }

    static func columnSampleWidth(
        waveformRect: CGRect,
        editorInterfaceSettings: EditorInterfaceSettings
    ) -> Int {
        max(
            1,
            Int((waveformRect.width * CGFloat(editorInterfaceSettings.waveformColumnWidthMultiplier)).rounded(.up))
        )
    }

    static func rectPrimitives(
        drawingRect: CGRect,
        waveformRect: CGRect,
        columns: [WaveformCacheColumn],
        speechRanges: [WaveformSpeechRange],
        visibleStart: TimeInterval,
        visibleEnd: TimeInterval,
        editorInterfaceSettings: EditorInterfaceSettings
    ) -> [TimelineRenderRectPrimitive] {
        var primitives = baselinePrimitives(
            drawingRect: drawingRect,
            palette: editorInterfaceSettings.palette
        )
        primitives.append(contentsOf: speechOverlayPrimitives(
            speechRanges: speechRanges,
            visibleStart: visibleStart,
            visibleEnd: visibleEnd,
            waveformRect: waveformRect
        ))
        primitives.append(contentsOf: waveformColumnPrimitives(
            columns: columns,
            waveformRect: waveformRect,
            editorInterfaceSettings: editorInterfaceSettings
        ))
        return primitives
    }

    static func baselinePrimitives(
        drawingRect: CGRect,
        palette: EditorChromePalette
    ) -> [TimelineRenderRectPrimitive] {
        [
            TimelineRenderRectPrimitive(
                role: .waveformBaseline,
                rect: CGRect(
                    x: drawingRect.minX,
                    y: drawingRect.midY - 0.5,
                    width: drawingRect.width,
                    height: 1
                ),
                fill: TimelineRenderColor(palette.divider.opacity(0.64))
            )
        ]
    }

    private static func speechOverlayPrimitives(
        speechRanges: [WaveformSpeechRange],
        visibleStart: TimeInterval,
        visibleEnd: TimeInterval,
        waveformRect: CGRect
    ) -> [TimelineRenderRectPrimitive] {
        guard waveformRect.width > 0, waveformRect.height > 0 else { return [] }
        let slices = WaveformSpeechOverlayLayout.slices(
            speechRanges: speechRanges,
            visibleStart: visibleStart,
            visibleEnd: visibleEnd
        )
        let silenceSlices = WaveformSpeechOverlayLayout.silenceSlices(
            speechRanges: speechRanges,
            visibleStart: visibleStart,
            visibleEnd: visibleEnd
        )
        guard !slices.isEmpty || !silenceSlices.isEmpty else { return [] }

        var primitives: [TimelineRenderRectPrimitive] = []
        primitives.reserveCapacity(silenceSlices.count + slices.count * 5)
        let silenceFillColor = TimelineRenderColor(Color.black.opacity(0.10))
        let fillColor = TimelineRenderColor(Color.red.opacity(0.32))
        let strokeColor = TimelineRenderColor(Color.red.opacity(0.72))
        for slice in silenceSlices {
            let x = waveformRect.minX + waveformRect.width * CGFloat(slice.leadingFraction)
            let width = max(1, ceil(waveformRect.width * CGFloat(slice.widthFraction)))
            let overlayRect = CGRect(
                x: floor(x),
                y: waveformRect.minY,
                width: width,
                height: waveformRect.height
            ).insetBy(dx: 0, dy: 1)
            primitives.append(
                TimelineRenderRectPrimitive(
                    role: .vadSilenceFill,
                    rect: overlayRect,
                    fill: silenceFillColor
                )
            )
        }
        for slice in slices {
            let x = waveformRect.minX + waveformRect.width * CGFloat(slice.leadingFraction)
            let width = max(1, ceil(waveformRect.width * CGFloat(slice.widthFraction)))
            let overlayRect = CGRect(
                x: floor(x),
                y: waveformRect.minY,
                width: width,
                height: waveformRect.height
            ).insetBy(dx: 0, dy: 1)
            primitives.append(
                TimelineRenderRectPrimitive(
                    role: .vadSpeechFill,
                    rect: overlayRect,
                    fill: fillColor
                )
            )
            primitives.append(contentsOf: strokePrimitives(
                role: .vadSpeechStroke,
                rect: overlayRect,
                color: strokeColor,
                lineWidth: 0.8
            ))
        }
        return primitives
    }

    private static func waveformColumnPrimitives(
        columns: [WaveformCacheColumn],
        waveformRect: CGRect,
        editorInterfaceSettings: EditorInterfaceSettings
    ) -> [TimelineRenderRectPrimitive] {
        guard !columns.isEmpty, waveformRect.height > 0 else { return [] }
        let midY = waveformRect.midY
        let columnWidth = max(1, waveformRect.width / CGFloat(max(1, columns.count)))
        var primitives: [TimelineRenderRectPrimitive] = []
        primitives.reserveCapacity(columns.count)

        for (index, column) in columns.enumerated() {
            let peak = CGFloat(editorInterfaceSettings.adjustedWaveformPeak(Double(column.peak)))
            let amplitude = editorInterfaceSettings.waveformAmplitude(
                forPeak: Double(column.peak),
                availableHeight: waveformRect.height
            )
            guard amplitude > 0 else { continue }
            let x = waveformRect.minX + CGFloat(index) * columnWidth
            let columnRect = CGRect(
                x: floor(x),
                y: midY - amplitude,
                width: max(1, ceil(columnWidth)),
                height: max(1, amplitude * 2)
            )
            let color = editorInterfaceSettings.palette.accentPrimary.opacity(
                editorInterfaceSettings.whiteModeEnabled
                    ? (0.42 + 0.26 * Double(peak))
                    : (0.38 + 0.48 * Double(peak))
            )
            primitives.append(
                TimelineRenderRectPrimitive(
                    role: .waveformColumn,
                    rect: columnRect,
                    fill: TimelineRenderColor(color)
                )
            )
        }
        return primitives
    }

    private static func strokePrimitives(
        role: TimelineRenderPrimitiveRole,
        rect: CGRect,
        color: TimelineRenderColor,
        lineWidth: CGFloat
    ) -> [TimelineRenderRectPrimitive] {
        let resolvedLineWidth = max(0.5, lineWidth)
        return [
            TimelineRenderRectPrimitive(
                role: role,
                rect: CGRect(x: rect.minX, y: rect.minY, width: rect.width, height: resolvedLineWidth),
                fill: color
            ),
            TimelineRenderRectPrimitive(
                role: role,
                rect: CGRect(x: rect.minX, y: rect.maxY - resolvedLineWidth, width: rect.width, height: resolvedLineWidth),
                fill: color
            ),
            TimelineRenderRectPrimitive(
                role: role,
                rect: CGRect(x: rect.minX, y: rect.minY, width: resolvedLineWidth, height: rect.height),
                fill: color
            ),
            TimelineRenderRectPrimitive(
                role: role,
                rect: CGRect(x: rect.maxX - resolvedLineWidth, y: rect.minY, width: resolvedLineWidth, height: rect.height),
                fill: color
            )
        ]
    }
}

nonisolated final class WaveformSpeechRangeRenderMemo {
    private struct Key: Equatable {
        let sourceID: String
        let fpsMilliframe: Int
        let speechRanges: [SpeechRangeKey]
    }

    private struct SpeechRangeKey: Equatable {
        let startMicroseconds: Int64
        let endMicroseconds: Int64

        init(_ range: WaveformSpeechRange) {
            startMicroseconds = Self.microseconds(range.start)
            endMicroseconds = Self.microseconds(range.end)
        }

        private static func microseconds(_ value: TimeInterval) -> Int64 {
            guard value.isFinite else { return 0 }
            return Int64((value * 1_000_000).rounded())
        }
    }

    private let lock = NSLock()
    private var lastKey: Key?
    private var lastRanges: [WaveformSpeechRange] = []
    private var computationCount = 0

    var debugComputationCount: Int {
        lock.lock()
        let count = computationCount
        lock.unlock()
        return count
    }

    func snappedAndMergedSpeechRanges(
        _ speechRanges: [WaveformSpeechRange],
        sourceID: String,
        fps: Double
    ) -> [WaveformSpeechRange] {
        let normalizedFPS = FrameClockSync.normalizeFPS(fps)
        let key = Key(
            sourceID: sourceID,
            fpsMilliframe: Int((normalizedFPS * 1_000).rounded()),
            speechRanges: speechRanges.map(SpeechRangeKey.init)
        )

        lock.lock()
        if lastKey == key {
            let ranges = lastRanges
            lock.unlock()
            return ranges
        }
        lock.unlock()

        let ranges = WaveformSpeechOverlayLayout.snappedAndMergedSpeechRanges(
            speechRanges,
            fps: normalizedFPS
        )

        lock.lock()
        lastKey = key
        lastRanges = ranges
        computationCount += 1
        lock.unlock()
        return ranges
    }
}

nonisolated final class DetailedWaveformColumnMemo {
    private struct Key: Equatable {
        let sourceID: String
        let durationMilliseconds: Int
        let sourcePeakCount: Int
        let width: Int
        let visibleStartColumnBucket: Int64
        let visibleDurationColumnBucket: Int64
        let maxHeight: Int
        let speechRanges: [SpeechRangeKey]
    }

    private struct SpeechRangeKey: Equatable {
        let startMilliseconds: Int
        let endMilliseconds: Int

        init(_ range: WaveformSpeechRange) {
            startMilliseconds = Self.milliseconds(range.start)
            endMilliseconds = Self.milliseconds(range.end)
        }

        private static func milliseconds(_ value: TimeInterval) -> Int {
            Int((value * 1_000).rounded())
        }
    }

    private let lock = NSLock()
    private var lastKey: Key?
    private var lastColumns: [WaveformCacheColumn] = []
    private var computationCount = 0

    var debugComputationCount: Int {
        lock.lock()
        let count = computationCount
        lock.unlock()
        return count
    }

    func columns(
        cache: WaveformLowResolutionCache,
        width: Int,
        visibleStart: TimeInterval,
        visibleEnd: TimeInterval,
        maxHeight: Int,
        speechRanges: [WaveformSpeechRange]
    ) -> [WaveformCacheColumn] {
        let safeWidth = max(1, width)
        let visibleDuration = max(0.001, visibleEnd - visibleStart)
        let secondsPerColumn = visibleDuration / Double(safeWidth)
        let key = Key(
            sourceID: cache.descriptor.sourceID,
            durationMilliseconds: Self.milliseconds(cache.descriptor.duration),
            sourcePeakCount: cache.descriptor.sourcePeakCount,
            width: safeWidth,
            visibleStartColumnBucket: Self.columnBucket(
                visibleStart,
                secondsPerColumn: secondsPerColumn
            ),
            visibleDurationColumnBucket: Self.durationBucket(
                visibleDuration,
                secondsPerColumn: secondsPerColumn
            ),
            maxHeight: maxHeight,
            speechRanges: speechRanges.map(SpeechRangeKey.init)
        )

        lock.lock()
        if lastKey == key {
            let columns = lastColumns
            lock.unlock()
            return columns
        }
        lock.unlock()

        let columns = cache.columns(
            width: width,
            visibleStart: visibleStart,
            visibleEnd: visibleEnd,
            maxHeight: maxHeight,
            speechRanges: speechRanges
        )

        lock.lock()
        lastKey = key
        lastColumns = columns
        computationCount += 1
        lock.unlock()
        return columns
    }

    private static func milliseconds(_ value: TimeInterval) -> Int {
        Int((value * 1_000).rounded())
    }

    private static func columnBucket(_ value: TimeInterval, secondsPerColumn: TimeInterval) -> Int64 {
        guard value.isFinite, secondsPerColumn.isFinite, secondsPerColumn > 0 else {
            return Int64(milliseconds(value))
        }
        return Int64((value / secondsPerColumn).rounded(.down))
    }

    private static func durationBucket(_ value: TimeInterval, secondsPerColumn: TimeInterval) -> Int64 {
        guard value.isFinite, secondsPerColumn.isFinite, secondsPerColumn > 0 else {
            return Int64(milliseconds(value))
        }
        return Int64((value / secondsPerColumn).rounded())
    }
}

nonisolated struct WaveformSpeechOverlaySlice: Equatable, Sendable {
    let leadingFraction: Double
    let widthFraction: Double
}

nonisolated enum WaveformSpeechOverlayLayout {
    nonisolated static func snappedAndMergedSpeechRanges(
        _ speechRanges: [WaveformSpeechRange],
        fps: Double
    ) -> [WaveformSpeechRange] {
        guard !speechRanges.isEmpty else { return [] }
        let normalizedFPS = FrameClockSync.normalizeFPS(fps)
        let snapped = speechRanges.map { range -> WaveformSpeechRange in
            let startFrame = FrameClockSync.frame(for: range.start, fps: normalizedFPS, mode: .nearest)
            let endFrame = max(startFrame + 1, FrameClockSync.frame(for: range.end, fps: normalizedFPS, mode: .nearest))
            return WaveformSpeechRange(
                start: FrameClockSync.time(for: startFrame, fps: normalizedFPS),
                end: FrameClockSync.time(for: endFrame, fps: normalizedFPS)
            )
        }

        let sorted = snapped.sorted { $0.start < $1.start }
        var merged: [WaveformSpeechRange] = []
        merged.reserveCapacity(sorted.count)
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
        return merged
    }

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

    nonisolated static func silenceSlices(
        speechRanges: [WaveformSpeechRange],
        visibleStart: TimeInterval,
        visibleEnd: TimeInterval
    ) -> [WaveformSpeechOverlaySlice] {
        let clampedStart = min(visibleStart, visibleEnd)
        let clampedEnd = max(visibleStart, visibleEnd)
        let visibleDuration = clampedEnd - clampedStart
        guard visibleDuration > 0 else { return [] }
        guard !speechRanges.isEmpty else { return [] }

        let speechSlices = slices(
            speechRanges: speechRanges,
            visibleStart: clampedStart,
            visibleEnd: clampedEnd
        ).sorted { $0.leadingFraction < $1.leadingFraction }
        guard !speechSlices.isEmpty else {
            return [WaveformSpeechOverlaySlice(leadingFraction: 0, widthFraction: 1)]
        }

        var silenceSlices: [WaveformSpeechOverlaySlice] = []
        silenceSlices.reserveCapacity(speechSlices.count + 1)
        var cursor = 0.0
        for slice in speechSlices {
            let start = max(0, min(1, slice.leadingFraction))
            let end = max(start, min(1, slice.leadingFraction + slice.widthFraction))
            if start > cursor {
                silenceSlices.append(WaveformSpeechOverlaySlice(
                    leadingFraction: cursor,
                    widthFraction: start - cursor
                ))
            }
            cursor = max(cursor, end)
        }
        if cursor < 1 {
            silenceSlices.append(WaveformSpeechOverlaySlice(
                leadingFraction: cursor,
                widthFraction: 1 - cursor
            ))
        }
        return silenceSlices.filter { $0.widthFraction > 0 }
    }
}
