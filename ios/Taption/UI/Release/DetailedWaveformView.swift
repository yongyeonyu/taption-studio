import Foundation
import SwiftUI

struct DetailedWaveformView: View {
    private static let topInset: CGFloat = 0
    private static let bottomInset: CGFloat = 10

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
        Canvas(rendersAsynchronously: true) { context, size in
            let rect = CGRect(origin: .zero, size: size)
            let drawingRect = CGRect(
                x: rect.minX,
                y: rect.minY + Self.topInset,
                width: rect.width,
                height: max(1, rect.height - Self.topInset - Self.bottomInset)
            )
            drawBaseline(in: drawingRect, context: context)
            guard let layout = WaveformVisibleRegionLayout.resolve(
                visibleRange: visibleRange,
                waveformDuration: waveformDuration
            ) else {
                return
            }
            let waveformRect = CGRect(
                x: drawingRect.minX + drawingRect.width * layout.leadingFraction,
                y: drawingRect.minY,
                width: max(1, drawingRect.width * layout.widthFraction),
                height: drawingRect.height
            )
            drawSpeechOverlayBands(
                renderSpeechRanges,
                visibleStart: layout.sampleStart,
                visibleEnd: layout.sampleEnd,
                in: waveformRect,
                context: context
            )
            let columns = columnMemo.columns(
                cache: cache,
                width: max(1, Int((waveformRect.width * CGFloat(editorInterfaceSettings.waveformColumnWidthMultiplier)).rounded(.up))),
                visibleStart: layout.sampleStart,
                visibleEnd: layout.sampleEnd,
                maxHeight: 14,
                speechRanges: renderSpeechRanges
            )
            drawWaveformColumns(columns, in: waveformRect, context: context)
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

private nonisolated final class DetailedWaveformColumnMemo {
    private struct Key: Equatable {
        let sourceID: String
        let durationMilliseconds: Int
        let sourcePeakCount: Int
        let width: Int
        let visibleStartMilliseconds: Int
        let visibleEndMilliseconds: Int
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

    func columns(
        cache: WaveformLowResolutionCache,
        width: Int,
        visibleStart: TimeInterval,
        visibleEnd: TimeInterval,
        maxHeight: Int,
        speechRanges: [WaveformSpeechRange]
    ) -> [WaveformCacheColumn] {
        let key = Key(
            sourceID: cache.descriptor.sourceID,
            durationMilliseconds: Self.milliseconds(cache.descriptor.duration),
            sourcePeakCount: cache.descriptor.sourcePeakCount,
            width: width,
            visibleStartMilliseconds: Self.milliseconds(visibleStart),
            visibleEndMilliseconds: Self.milliseconds(visibleEnd),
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
        lock.unlock()
        return columns
    }

    private static func milliseconds(_ value: TimeInterval) -> Int {
        Int((value * 1_000).rounded())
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
}
