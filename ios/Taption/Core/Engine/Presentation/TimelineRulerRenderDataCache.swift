import Combine
import CoreGraphics
import Foundation
import TaptionCoreEngine

nonisolated struct TimelineRulerSecondMarkRenderData: Identifiable, Equatable, Sendable {
    let second: Int
    let frame: Int
    let x: CGFloat
    let showsLabel: Bool

    var id: Int { second }
}

nonisolated struct TimelineRulerRenderData: Equatable, Sendable {
    let frameTickPixelPositions: [CGFloat]
    let secondTickPixelPositions: [CGFloat]
    let secondMarks: [TimelineRulerSecondMarkRenderData]
    let resolvedSecondLabels: Set<Int>
}

nonisolated struct TimelineRulerRenderSignature: Equatable, Sendable {
    let visibleLowerFrame: Int
    let visibleUpperFrame: Int
    let totalFrames: Int
    let fpsMilliframe: Int64
    let viewportWidthPixels: Int
    let contentWidthPixels: Int
    let contentOffsetPixels: Int
    let displayScaleMilli: Int

    init(
        visibleFrameRange: ClosedRange<Int>,
        totalFrames: Int,
        fps: Double,
        width: CGFloat,
        layout: TimelineViewportLayout,
        displayScale: CGFloat
    ) {
        let scale = max(displayScale, 1)
        visibleLowerFrame = visibleFrameRange.lowerBound
        visibleUpperFrame = visibleFrameRange.upperBound
        self.totalFrames = max(1, totalFrames)
        fpsMilliframe = Int64((FrameClockSync.normalizeFPS(fps) * 1_000).rounded())
        viewportWidthPixels = Self.pixelSignature(width, scale: scale)
        contentWidthPixels = Self.pixelSignature(layout.contentWidth, scale: scale)
        contentOffsetPixels = Self.pixelSignature(layout.contentOffsetX, scale: scale)
        displayScaleMilli = Int((scale * 1_000).rounded())
    }

    private static func pixelSignature(_ value: CGFloat, scale: CGFloat) -> Int {
        guard value.isFinite else { return 0 }
        return Int((value * scale).rounded())
    }
}

/// Slice-4 retained ruler render signature: keyed by the retained window's
/// content-space position/width rather than the live scroll offset, so
/// scrolling within the same window does not invalidate the cache.
nonisolated struct TimelineRulerRetainedRenderSignature: Equatable, Sendable {
    let windowStartXPixels: Int
    let windowWidthPixels: Int
    let totalFrames: Int
    let fpsMilliframe: Int64
    let displayScaleMilli: Int

    init(
        windowStartX: CGFloat,
        windowWidth: CGFloat,
        totalFrames: Int,
        fps: Double,
        displayScale: CGFloat
    ) {
        let scale = max(displayScale, 1)
        windowStartXPixels = Self.pixelSignature(windowStartX, scale: scale)
        windowWidthPixels = Self.pixelSignature(windowWidth, scale: scale)
        self.totalFrames = max(1, totalFrames)
        fpsMilliframe = Int64((FrameClockSync.normalizeFPS(fps) * 1_000).rounded())
        displayScaleMilli = Int((scale * 1_000).rounded())
    }

    private static func pixelSignature(_ value: CGFloat, scale: CGFloat) -> Int {
        guard value.isFinite else { return 0 }
        return Int((value * scale).rounded())
    }
}

@MainActor
final class TimelineRulerRenderDataCache: ObservableObject {
    /// Enumerate *edited* seconds and frame ticks before assigning x positions.
    /// Filtering labels after a normal draw would get every fractional join wrong.
    func trimmedRenderData(
        clock: NLETrimClock, totalFrames: Int, fps: Double,
        layout: TimelineViewportLayout, width: CGFloat, window: (startX: CGFloat, frameRange: ClosedRange<Int>)?
    ) -> TimelineRulerRenderData {
        let visualRange = window?.frameRange ?? layout.visibleFrameRange(totalFrames: totalFrames)
        let mediaTotal = max(1, totalFrames - clock.omittedCount)
        let first = max(0, clock.media(visualRange.lowerBound))
        let last = min(mediaTotal, clock.media(visualRange.upperBound))
        let origin = window.map { -$0.startX } ?? layout.contentOffsetX
        let scale = layout.contentWidth / CGFloat(max(1, totalFrames))
        let key = TrimKey(clock: clock, range: visualRange, total: totalFrames, fps: fps,
                          origin: origin, width: width, scale: scale)
        if let cached = trimCache, cached.key == key { return cached.value }
        func x(_ frame: Int) -> CGFloat? {
            guard let position = clock.tick(frame, total: mediaTotal),
                  visualRange.contains(position) else { return nil }
            let pixel = CGFloat(position) * scale + origin
            return pixel >= 0 && pixel <= width ? pixel : nil
        }
        let range = first...max(first, last)
        let occupied = max(1, CGFloat(range.upperBound - first) * scale)
        var dots = TimelineRulerTickPolicy.frameTickFrames(
            visibleFrameRange: range, totalFrames: mediaTotal, fps: fps, width: occupied
        ).compactMap(x)
        var seconds = Set(TimelineRulerTickPolicy.secondMarks(
            visibleFrameRange: range, fps: fps, width: occupied))
        let step = TimelineRulerTickPolicy.labelSecondStep(
            visibleFrameRange: range, fps: fps, width: occupied)
        // Always mark the first real frame, including sub-second joins. Keep
        // whole-second joins legible even if the normal zoom stride skips them.
        var joins = Set<Int>()
        var dotSet = Set(dots)
        for span in clock.spans where visualRange.contains(span.visual.upperBound) {
            guard let pixel = x(span.frame) else { continue }
            if dotSet.insert(pixel).inserted { dots.append(pixel) }
            let second = Int(FrameClockSync.time(for: span.frame, fps: fps).rounded())
            if FrameClockSync.frame(for: Double(second), fps: fps) == span.frame {
                seconds.insert(second)
                joins.insert(second)
            }
        }
        let marks = seconds.sorted().compactMap { second -> TimelineRulerSecondMarkRenderData? in
            let frame = FrameClockSync.frame(for: Double(second), fps: fps, mode: .nearest)
            guard let pixel = x(frame) else { return nil }
            return .init(second: second, frame: frame, x: pixel,
                         showsLabel: joins.contains(second) || second % max(1, step) == 0)
        }
        let candidates = marks.filter(\.showsLabel).map {
            TimelineRulerTickPolicy.SecondLabelCandidate(second: $0.second, x: $0.x)
        }
        let joinMarks = candidates.filter { joins.contains($0.second) }
        let pinned = TimelineRulerTickPolicy.resolvedSecondLabels(candidates: joinMarks)
        let spacing = TimelineRulerTickPolicy.minimumSecondLabelPixelSpacing
        let regular = candidates.filter { candidate in
            !joins.contains(candidate.second) && !joinMarks.contains {
                pinned.contains($0.second) && abs($0.x - candidate.x) < spacing
            }
        }
        let labels = pinned.union(TimelineRulerTickPolicy.resolvedSecondLabels(candidates: regular))
        let value = TimelineRulerRenderData(
            frameTickPixelPositions: dots.sorted(), secondTickPixelPositions: marks.map(\.x),
            secondMarks: marks, resolvedSecondLabels: labels)
        trimCache = (key, value)
        rebuildCount += 1
        return value
    }

    private struct TrimKey: Equatable {
        let clock: NLETrimClock
        let range: ClosedRange<Int>
        let total: Int
        let fps: Double
        let origin, width, scale: CGFloat
    }
    private var trimCache: (key: TrimKey, value: TimelineRulerRenderData)?

    private var lastSignature: TimelineRulerRenderSignature?
    private var lastRenderData = TimelineRulerRenderData(
        frameTickPixelPositions: [],
        secondTickPixelPositions: [],
        secondMarks: [],
        resolvedSecondLabels: []
    )
    private(set) var rebuildCount = 0

    func renderData(
        videoState: VideoPresentationState,
        totalFrames: Int,
        layout: TimelineViewportLayout,
        width: CGFloat,
        displayScale: CGFloat
    ) -> TimelineRulerRenderData {
        let resolvedTotalFrames = max(totalFrames, 1)
        let fps = videoState.normalizedFPS
        let visibleFrameRange = layout.visibleFrameRange(totalFrames: resolvedTotalFrames)
        let startFrame = FrameClockSync.clampedFrame(visibleFrameRange.lowerBound, totalFrames: resolvedTotalFrames)
        let endFrame = max(
            startFrame + 1,
            FrameClockSync.clampedFrame(visibleFrameRange.upperBound, totalFrames: resolvedTotalFrames)
        )
        let rulerRange = startFrame...endFrame
        let signature = TimelineRulerRenderSignature(
            visibleFrameRange: rulerRange,
            totalFrames: resolvedTotalFrames,
            fps: fps,
            width: width,
            layout: layout,
            displayScale: displayScale
        )
        if signature == lastSignature {
            return lastRenderData
        }

        let frameTickFrames = TimelineRulerTickPolicy.frameTickFrames(
            visibleFrameRange: rulerRange,
            totalFrames: resolvedTotalFrames,
            fps: fps,
            width: width
        )
        let secondMarks = TimelineRulerTickPolicy.secondMarks(
            visibleFrameRange: rulerRange,
            fps: fps,
            width: width
        )
        let labelSecondStep = TimelineRulerTickPolicy.labelSecondStep(
            visibleFrameRange: rulerRange,
            fps: fps,
            width: width
        )
        let firstVisibleSecond = secondMarks.first ?? 0
        let lastVisibleSecond = secondMarks.last ?? firstVisibleSecond
        let frameTickPixelPositions = Self.uniquePixelPositions(
            for: frameTickFrames,
            totalFrames: resolvedTotalFrames,
            visibleStartFrame: startFrame,
            visibleEndFrame: endFrame,
            width: width,
            layout: layout
        )
        let secondMarkRenderData: [TimelineRulerSecondMarkRenderData] = secondMarks.map { second in
            let frame = TimelineRulerTickPolicy.secondMarkFrame(
                second: second,
                fps: fps,
                totalFrames: resolvedTotalFrames
            )
            let x = Self.clampedViewportX(
                frame: frame,
                totalFrames: resolvedTotalFrames,
                visibleStartFrame: startFrame,
                visibleEndFrame: endFrame,
                width: width,
                layout: layout
            )
            return TimelineRulerSecondMarkRenderData(
                second: second,
                frame: frame,
                x: x,
                showsLabel: TimelineRulerTickPolicy.shouldShowSecondLabel(
                    second: second,
                    firstVisibleSecond: firstVisibleSecond,
                    lastVisibleSecond: lastVisibleSecond,
                    labelStep: labelSecondStep
                )
            )
        }
        let labelCandidates = secondMarkRenderData
            .filter(\.showsLabel)
            .map { TimelineRulerTickPolicy.SecondLabelCandidate(second: $0.second, x: $0.x) }
        let resolvedSecondLabels = TimelineRulerTickPolicy.resolvedSecondLabels(
            candidates: labelCandidates
        )
        let secondTickPixelPositions = Self.uniquePixelPositions(
            forXValues: secondMarkRenderData.map(\.x),
            width: width
        )
        let data = TimelineRulerRenderData(
            frameTickPixelPositions: frameTickPixelPositions.isEmpty ? [0, width] : frameTickPixelPositions,
            secondTickPixelPositions: secondTickPixelPositions.isEmpty ? [0, width] : secondTickPixelPositions,
            secondMarks: secondMarkRenderData,
            resolvedSecondLabels: resolvedSecondLabels
        )
        lastSignature = signature
        lastRenderData = data
        rebuildCount += 1
        return data
    }

    private var lastRetainedSignature: TimelineRulerRetainedRenderSignature?
    private var lastRetainedRenderData = TimelineRulerRenderData(
        frameTickPixelPositions: [],
        secondTickPixelPositions: [],
        secondMarks: [],
        resolvedSecondLabels: []
    )
    private(set) var retainedRebuildCount = 0

    /// Slice-4 retained-window variant: ticks are positioned relative to a
    /// page-aligned content-space window (not the live scroll offset), so
    /// scrolling within the window reuses the cached render data instead of
    /// rebuilding every tick.
    func retainedRenderData(
        videoState: VideoPresentationState,
        totalFrames: Int,
        layout: TimelineViewportLayout,
        windowStartX: CGFloat,
        windowWidth: CGFloat,
        windowFrameRange: ClosedRange<Int>,
        displayScale: CGFloat
    ) -> TimelineRulerRenderData {
        let resolvedTotalFrames = max(totalFrames, 1)
        let fps = videoState.normalizedFPS
        let startFrame = FrameClockSync.clampedFrame(windowFrameRange.lowerBound, totalFrames: resolvedTotalFrames)
        let endFrame = max(
            startFrame + 1,
            FrameClockSync.clampedFrame(windowFrameRange.upperBound, totalFrames: resolvedTotalFrames)
        )
        let rulerRange = startFrame...endFrame
        let signature = TimelineRulerRetainedRenderSignature(
            windowStartX: windowStartX,
            windowWidth: windowWidth,
            totalFrames: resolvedTotalFrames,
            fps: fps,
            displayScale: displayScale
        )
        if signature == lastRetainedSignature {
            return lastRetainedRenderData
        }

        let frameTickFrames = TimelineRulerTickPolicy.frameTickFrames(
            visibleFrameRange: rulerRange,
            totalFrames: resolvedTotalFrames,
            fps: fps,
            width: windowWidth
        )
        let secondMarks = TimelineRulerTickPolicy.secondMarks(
            visibleFrameRange: rulerRange,
            fps: fps,
            width: windowWidth
        )
        let labelSecondStep = TimelineRulerTickPolicy.labelSecondStep(
            visibleFrameRange: rulerRange,
            fps: fps,
            width: windowWidth
        )
        let firstVisibleSecond = secondMarks.first ?? 0
        let lastVisibleSecond = secondMarks.last ?? firstVisibleSecond
        let frameTickPixelPositions = Self.uniqueWindowPixelPositions(
            for: frameTickFrames,
            totalFrames: resolvedTotalFrames,
            windowStartX: windowStartX,
            windowWidth: windowWidth,
            layout: layout
        )
        let secondMarkRenderData: [TimelineRulerSecondMarkRenderData] = secondMarks.map { second in
            let frame = TimelineRulerTickPolicy.secondMarkFrame(
                second: second,
                fps: fps,
                totalFrames: resolvedTotalFrames
            )
            let x = Self.clampedWindowX(
                frame: frame,
                totalFrames: resolvedTotalFrames,
                windowStartX: windowStartX,
                windowWidth: windowWidth,
                layout: layout
            )
            return TimelineRulerSecondMarkRenderData(
                second: second,
                frame: frame,
                x: x,
                showsLabel: TimelineRulerTickPolicy.shouldShowSecondLabel(
                    second: second,
                    firstVisibleSecond: firstVisibleSecond,
                    lastVisibleSecond: lastVisibleSecond,
                    labelStep: labelSecondStep
                )
            )
        }
        let labelCandidates = secondMarkRenderData
            .filter(\.showsLabel)
            .map { TimelineRulerTickPolicy.SecondLabelCandidate(second: $0.second, x: $0.x) }
        let resolvedSecondLabels = TimelineRulerTickPolicy.resolvedSecondLabels(
            candidates: labelCandidates
        )
        let secondTickPixelPositions = Self.uniquePixelPositions(
            forXValues: secondMarkRenderData.map(\.x),
            width: windowWidth
        )
        let data = TimelineRulerRenderData(
            frameTickPixelPositions: frameTickPixelPositions.isEmpty ? [0, windowWidth] : frameTickPixelPositions,
            secondTickPixelPositions: secondTickPixelPositions.isEmpty ? [0, windowWidth] : secondTickPixelPositions,
            secondMarks: secondMarkRenderData,
            resolvedSecondLabels: resolvedSecondLabels
        )
        lastRetainedSignature = signature
        lastRetainedRenderData = data
        retainedRebuildCount += 1
        return data
    }

    private static func uniqueWindowPixelPositions(
        for frames: [Int],
        totalFrames: Int,
        windowStartX: CGFloat,
        windowWidth: CGFloat,
        layout: TimelineViewportLayout
    ) -> [CGFloat] {
        var pixels: [CGFloat] = []
        pixels.reserveCapacity(frames.count)
        var lastPixel: Int?
        let minPixel = -1
        let maxPixel = Int(windowWidth.rounded(.up)) + 1

        for frame in frames {
            let x = resolvedWindowX(
                frame: frame,
                totalFrames: totalFrames,
                windowStartX: windowStartX,
                layout: layout
            )
            guard x.isFinite else { continue }
            let pixel = Int(x.rounded())
            guard pixel >= minPixel && pixel <= maxPixel else { continue }
            guard lastPixel != pixel else { continue }
            pixels.append(CGFloat(pixel))
            lastPixel = pixel
        }

        return pixels
    }

    private static func clampedWindowX(
        frame: Int,
        totalFrames: Int,
        windowStartX: CGFloat,
        windowWidth: CGFloat,
        layout: TimelineViewportLayout
    ) -> CGFloat {
        let x = resolvedWindowX(
            frame: frame,
            totalFrames: totalFrames,
            windowStartX: windowStartX,
            layout: layout
        )
        guard x.isFinite else { return windowWidth / 2 }
        return min(windowWidth - 1, max(1, x))
    }

    /// Frame position relative to the retained window's content-space
    /// origin — i.e. offset-free content x, unlike `resolvedViewportX` which
    /// bakes in the live scroll offset.
    private static func resolvedWindowX(
        frame: Int,
        totalFrames: Int,
        windowStartX: CGFloat,
        layout: TimelineViewportLayout
    ) -> CGFloat {
        layout.contentX(frame: frame, totalFrames: totalFrames) - windowStartX
    }

    private static func uniquePixelPositions(
        for frames: [Int],
        totalFrames: Int,
        visibleStartFrame: Int,
        visibleEndFrame: Int,
        width: CGFloat,
        layout: TimelineViewportLayout
    ) -> [CGFloat] {
        var pixels: [CGFloat] = []
        pixels.reserveCapacity(frames.count)
        var lastPixel: Int?
        let minPixel = -1
        let maxPixel = Int(width.rounded(.up)) + 1

        for frame in frames {
            let x = resolvedViewportX(
                frame: frame,
                totalFrames: totalFrames,
                visibleStartFrame: visibleStartFrame,
                visibleEndFrame: visibleEndFrame,
                width: width,
                layout: layout
            )
            guard x.isFinite else { continue }
            let pixel = Int(x.rounded())
            guard pixel >= minPixel && pixel <= maxPixel else { continue }
            guard lastPixel != pixel else { continue }
            pixels.append(CGFloat(pixel))
            lastPixel = pixel
        }

        return pixels
    }

    private static func uniquePixelPositions(
        forXValues xValues: [CGFloat],
        width: CGFloat
    ) -> [CGFloat] {
        var pixels: [CGFloat] = []
        pixels.reserveCapacity(xValues.count)
        var lastPixel: Int?
        let minPixel = -1
        let maxPixel = Int(width.rounded(.up)) + 1

        for x in xValues {
            guard x.isFinite else { continue }
            let pixel = Int(x.rounded())
            guard pixel >= minPixel && pixel <= maxPixel else { continue }
            guard lastPixel != pixel else { continue }
            pixels.append(CGFloat(pixel))
            lastPixel = pixel
        }

        return pixels
    }

    private static func clampedViewportX(
        frame: Int,
        totalFrames: Int,
        visibleStartFrame: Int,
        visibleEndFrame: Int,
        width: CGFloat,
        layout: TimelineViewportLayout
    ) -> CGFloat {
        let x = resolvedViewportX(
            frame: frame,
            totalFrames: totalFrames,
            visibleStartFrame: visibleStartFrame,
            visibleEndFrame: visibleEndFrame,
            width: width,
            layout: layout
        )
        guard x.isFinite else { return width / 2 }
        return min(width - 1, max(1, x))
    }

    private static func resolvedViewportX(
        frame: Int,
        totalFrames: Int,
        visibleStartFrame: Int,
        visibleEndFrame: Int,
        width: CGFloat,
        layout: TimelineViewportLayout
    ) -> CGFloat {
        let rawX = layout.viewportX(frame: frame, totalFrames: totalFrames)
        if rawX.isFinite {
            return rawX
        }
        let clampedFrame = min(visibleEndFrame, max(visibleStartFrame, frame))
        let visibleSpan = max(1, visibleEndFrame - visibleStartFrame)
        let ratio = CGFloat(clampedFrame - visibleStartFrame) / CGFloat(visibleSpan)
        return width * ratio
    }
}
