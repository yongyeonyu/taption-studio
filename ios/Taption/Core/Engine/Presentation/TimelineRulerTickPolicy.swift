import CoreGraphics
import Foundation

enum TimelineRulerTickPolicy {
    private static let frameTickFramesCache = TimelineRulerFrameTickCache(maxEntries: 48)
    private static let secondMarksCache = TimelineRulerSecondMarkCache(maxEntries: 48)

    private enum TickSpacingRole {
        case secondMark
        case secondLabel
    }

    struct SecondLabelCandidate: Equatable {
        let second: Int
        let x: CGFloat
    }

    static let maximumRenderableFrameTicks = 8_000
    static let minimumFrameTickPixelSpacing: CGFloat = 8
    static let minimumSecondTickPixelSpacing: CGFloat = 32
    static let minimumSecondLabelPixelSpacing: CGFloat = 170

    static func frameTickFrames(
        visibleFrameRange: ClosedRange<Int>,
        totalFrames: Int,
        maximumRenderableTickCount: Int = maximumRenderableFrameTicks,
        fps: Double? = nil,
        width: CGFloat? = nil,
        minimumFrameSpacing: CGFloat = minimumFrameTickPixelSpacing
    ) -> [Int] {
        let bounds = normalizedVisibleBounds(visibleFrameRange: visibleFrameRange, totalFrames: totalFrames)
        let lower = bounds.lower
        let upperExclusive = bounds.upperExclusive
        let lastVisibleFrame = upperExclusive - 1
        let visibleFrameCount = upperExclusive - lower
        let clampedTotalFrames = max(1, totalFrames)
        let frameStride = max(1, Int(ceil(Double(visibleFrameCount) / Double(maximumRenderableTickCount))))
        let adaptedFrameSpacing = adaptedFrameTickSpacing(
            baseSpacing: minimumFrameSpacing,
            visibleFrameCount: visibleFrameCount,
            fps: fps
        )
        let widthStride = widthStride(
            visibleFrameCount: visibleFrameCount,
            width: width,
            minimumSpacing: adaptedFrameSpacing
        )
        let strideStep = max(frameStride, widthStride)
        let cacheKey = FrameTickCacheKey(
            lower: lower,
            upperExclusive: upperExclusive,
            totalFrames: clampedTotalFrames,
            maximumRenderableTickCount: maximumRenderableTickCount,
            fps: fps.map(FrameTimeQuantizer.rateCacheKey(fps:)),
            width: width.flatMap { value in value.isFinite ? Int(value.rounded()) : nil },
            minimumFrameTickSpacing: Int((minimumFrameSpacing * 1_000).rounded()),
            adaptedFrameTickSpacing: Int((adaptedFrameSpacing * 1_000).rounded())
        )
        if let cached = frameTickFramesCache.value(forKey: cacheKey) {
            return cached
        }
        var frames = Array(
            Swift.stride(
                from: lower,
                through: lastVisibleFrame,
                by: strideStep
            )
        )
        if frames.first != lower {
            frames.insert(lower, at: 0)
        }
        if frames.last != lastVisibleFrame {
            frames.append(lastVisibleFrame)
        }
        frameTickFramesCache.set(frames, forKey: cacheKey)
        return frames
    }

    static func secondMarks(
        visibleFrameRange: ClosedRange<Int>,
        fps: Double,
        width: CGFloat? = nil,
        minimumSecondSpacing: CGFloat = minimumSecondTickPixelSpacing
    ) -> [Int] {
        let normalizedFPS = FrameClockSync.normalizeFPS(fps)
        let lower = max(0, visibleFrameRange.lowerBound)
        let upper = max(lower + 1, visibleFrameRange.upperBound)
        let startSecond = max(0, Int(floor(FrameClockSync.time(for: lower, fps: normalizedFPS))))
        let endSecond = max(startSecond, Int(ceil(FrameClockSync.time(for: upper, fps: normalizedFPS))))
        let widthBucket = width.flatMap { value in value.isFinite ? Int(value.rounded()) : nil }
        let cacheKey = SecondMarkCacheKey(
            lower: lower,
            upper: upper,
            totalSecondsFromFrames: endSecond - startSecond,
            fps: FrameTimeQuantizer.rateCacheKey(fps: normalizedFPS),
            width: widthBucket,
            minimumSecondSpacing: Int((minimumSecondSpacing * 1_000).rounded())
        )
        if let cached = secondMarksCache.value(forKey: cacheKey) {
            return cached
        }
        guard let width else {
            let marks = Array(startSecond...endSecond)
            secondMarksCache.set(marks, forKey: cacheKey)
            return Array(startSecond...endSecond)
        }
        let markStep = secondMarkStep(
            visibleFrameRange: visibleFrameRange,
            fps: normalizedFPS,
            width: width,
            minimumPixelSpacing: minimumSecondSpacing
        )
        var marks = Array(stride(from: startSecond, through: endSecond, by: max(1, markStep)))
        if marks.first != startSecond {
            marks.insert(startSecond, at: 0)
        }
        if marks.last != endSecond {
            marks.append(endSecond)
        }
        secondMarksCache.set(marks, forKey: cacheKey)
        return marks
    }

    static func secondMarkFrame(second: Int, fps: Double, totalFrames: Int) -> Int {
        FrameClockSync.clampedFrame(
            FrameClockSync.frame(for: Double(max(0, second)), fps: fps),
            totalFrames: totalFrames
        )
    }

    static func labelSecondStep(
        visibleFrameRange: ClosedRange<Int>,
        fps: Double,
        width: CGFloat
    ) -> Int {
        return secondMarkStep(
            visibleFrameRange: visibleFrameRange,
            fps: fps,
            width: width,
            minimumPixelSpacing: minimumSecondLabelPixelSpacing,
            spacingRole: .secondLabel
        )
    }

    static func secondMarkStep(
        visibleFrameRange: ClosedRange<Int>,
        fps: Double,
        width: CGFloat,
        minimumPixelSpacing: CGFloat
    ) -> Int {
        secondMarkStep(
            visibleFrameRange: visibleFrameRange,
            fps: fps,
            width: width,
            minimumPixelSpacing: minimumPixelSpacing,
            spacingRole: .secondMark
        )
    }

    static func shouldShowSecondLabel(
        second: Int,
        firstVisibleSecond: Int,
        lastVisibleSecond: Int,
        labelStep: Int
    ) -> Bool {
        if second == firstVisibleSecond || second == lastVisibleSecond {
            return true
        }
        let step = max(1, labelStep)
        return ((second - firstVisibleSecond) % step) == 0
    }

    static func resolvedSecondLabels(
        candidates: [SecondLabelCandidate],
        minimumPixelSpacing: CGFloat = minimumSecondLabelPixelSpacing
    ) -> Set<Int> {
        let finiteCandidates = candidates.filter { $0.x.isFinite }
        guard !finiteCandidates.isEmpty else { return [] }
        guard finiteCandidates.count > 1 else {
            return Set([finiteCandidates[0].second])
        }

        let spacing = max(0, minimumPixelSpacing.isFinite ? minimumPixelSpacing : minimumSecondLabelPixelSpacing)
        var acceptedIndices: [Int] = [0]
        acceptedIndices.reserveCapacity(finiteCandidates.count)

        if spacing == 0 {
            acceptedIndices.append(contentsOf: finiteCandidates.indices.dropFirst())
            return Set(acceptedIndices.map { finiteCandidates[$0].second })
        }

        for index in finiteCandidates.indices.dropFirst().dropLast() {
            let lastAccepted = acceptedIndices.last ?? 0
            guard abs(finiteCandidates[index].x - finiteCandidates[lastAccepted].x) >= spacing else {
                continue
            }
            acceptedIndices.append(index)
        }

        let lastIndex = finiteCandidates.count - 1
        if !acceptedIndices.contains(lastIndex) {
            while acceptedIndices.count > 1,
                  let lastAccepted = acceptedIndices.last,
                  abs(finiteCandidates[lastIndex].x - finiteCandidates[lastAccepted].x) < spacing {
                acceptedIndices.removeLast()
            }
            acceptedIndices.append(lastIndex)
        }

        return Set(acceptedIndices.map { finiteCandidates[$0].second })
    }

    private static func secondMarkStep(
        visibleFrameRange: ClosedRange<Int>,
        fps: Double,
        width: CGFloat,
        minimumPixelSpacing: CGFloat,
        spacingRole: TickSpacingRole
    ) -> Int {
        let normalizedFPS = FrameClockSync.normalizeFPS(fps)
        let visibleFrames = max(1, visibleFrameRange.upperBound - visibleFrameRange.lowerBound)
        let visibleDuration = FrameTimeQuantizer.time(
            for: visibleFrames,
            fps: normalizedFPS
        )
        let adaptedMinimumPixelSpacing = adaptedSecondTickSpacing(
            baseSpacing: minimumPixelSpacing,
            visibleDuration: visibleDuration,
            role: spacingRole
        )
        let minimumSeconds = Double(adaptedMinimumPixelSpacing / max(width, 1)) * visibleDuration
        return niceSecondStep(minimumSeconds: minimumSeconds)
    }

    private static func widthStride(
        visibleFrameCount: Int,
        width: CGFloat?,
        minimumSpacing: CGFloat
    ) -> Int {
        guard
            let width,
            width.isFinite,
            width > 0,
            minimumSpacing.isFinite,
            minimumSpacing > 0
        else {
            return 1
        }
        let needed = Double(visibleFrameCount) * Double(minimumSpacing) / Double(width)
        return max(1, Int(ceil(needed)))
    }

    private static func adaptedFrameTickSpacing(
        baseSpacing: CGFloat,
        visibleFrameCount: Int,
        fps: Double?
    ) -> CGFloat {
        guard
            baseSpacing.isFinite,
            baseSpacing > 0,
            let fps
        else {
            return minimumFrameTickPixelSpacing
        }
        let normalizedFPS = FrameClockSync.normalizeFPS(fps)
        let visibleDuration = FrameTimeQuantizer.time(
            for: max(1, visibleFrameCount),
            fps: normalizedFPS
        )
        switch visibleDuration {
        case ..<8:
            return baseSpacing
        case ..<45:
            return baseSpacing * 1.2
        case ..<180:
            return baseSpacing * 1.45
        default:
            return baseSpacing * 1.8
        }
    }

    private static func adaptedSecondTickSpacing(
        baseSpacing: CGFloat,
        visibleDuration: Double,
        role: TickSpacingRole
    ) -> CGFloat {
        guard baseSpacing.isFinite, baseSpacing > 0 else {
            return minimumSecondTickPixelSpacing
        }
        let clampedDuration = max(0, visibleDuration.isFinite ? visibleDuration : 0)
        let multiplier: CGFloat
        switch role {
        case .secondMark:
            switch clampedDuration {
            case ..<8:
                multiplier = 1
            case ..<45:
                multiplier = 1.15
            case ..<180:
                multiplier = 1.35
            default:
                multiplier = 1.55
            }
        case .secondLabel:
            switch clampedDuration {
            case ..<8:
                multiplier = 1
            case ..<45:
                multiplier = 1.1
            case ..<180:
                multiplier = 1.25
            default:
                multiplier = 1.45
            }
        }
        return baseSpacing * multiplier
    }

    static func niceSecondStep(minimumSeconds: Double) -> Int {
        let required = max(1, Int(ceil(minimumSeconds)))
        let steps = [1, 2, 3, 4, 5, 6, 8, 10, 12, 15, 20, 30, 45, 60, 90, 120, 180, 300, 600, 900, 1800, 3600]
        return steps.first(where: { $0 >= required }) ?? max(required, 3600)
    }

    private static func normalizedVisibleBounds(
        visibleFrameRange: ClosedRange<Int>,
        totalFrames: Int
    ) -> (lower: Int, upperExclusive: Int) {
        let clampedTotal = max(1, totalFrames)
        let lower = FrameClockSync.clampedFrame(visibleFrameRange.lowerBound, totalFrames: clampedTotal)
        let upperExclusive = max(
            lower + 1,
            FrameClockSync.clampedFrame(visibleFrameRange.upperBound, totalFrames: clampedTotal)
        )
        return (lower, upperExclusive)
    }
}

private struct FrameTickCacheKey: Hashable {
    let lower: Int
    let upperExclusive: Int
    let totalFrames: Int
    let maximumRenderableTickCount: Int
    let fps: Int?
    let width: Int?
    let minimumFrameTickSpacing: Int
    let adaptedFrameTickSpacing: Int
}

private struct SecondMarkCacheKey: Hashable {
    let lower: Int
    let upper: Int
    let totalSecondsFromFrames: Int
    let fps: Int
    let width: Int?
    let minimumSecondSpacing: Int
}

private struct TimelineRulerTickCacheEntry {
    var values: [Int]
    var lastAccess: UInt64
    let byteCount: Int
}

private final class TimelineRulerFrameTickCache {
    private let maxEntries: Int
    private let lock = NSLock()
    private var entries: [FrameTickCacheKey: TimelineRulerTickCacheEntry] = [:]
    private var accessCounter: UInt64 = 0
    private var residentByteCount = 0

    init(maxEntries: Int) {
        self.maxEntries = max(1, maxEntries)
    }

    func value(forKey key: FrameTickCacheKey) -> [Int]? {
        lock.lock()
        defer { lock.unlock() }
        trimToLimit()
        guard var entry = entries[key] else {
            return nil
        }
        accessCounter &+= 1
        entry.lastAccess = accessCounter
        entries[key] = entry
        return entry.values
    }

    func set(_ value: [Int], forKey key: FrameTickCacheKey) {
        lock.lock()
        defer { lock.unlock() }
        let byteCount = Self.byteCount(for: value)
        let byteLimit = AdaptiveCacheByteAllocationPolicy.currentByteLimit(
            for: .timelineFrameTicks
        )
        if let replaced = entries.removeValue(forKey: key) {
            residentByteCount = max(0, residentByteCount - replaced.byteCount)
        }
        guard byteCount <= byteLimit else {
            return
        }
        accessCounter &+= 1
        entries[key] = TimelineRulerTickCacheEntry(
            values: value,
            lastAccess: accessCounter,
            byteCount: byteCount
        )
        residentByteCount += byteCount
        trimToLimit()
    }

    private func touch(_ key: FrameTickCacheKey) {
        accessCounter &+= 1
        guard var entry = entries[key] else {
            return
        }
        entry.lastAccess = accessCounter
        entries[key] = entry
    }

    private func trimToLimit() {
        let byteLimit = AdaptiveCacheByteAllocationPolicy.currentByteLimit(
            for: .timelineFrameTicks
        )
        while entries.count > maxEntries || residentByteCount > byteLimit {
            var oldestKey: FrameTickCacheKey?
            var oldestAccess = UInt64.max

            for (key, entry) in entries {
                if entry.lastAccess < oldestAccess {
                    oldestAccess = entry.lastAccess
                    oldestKey = key
                }
            }

            guard let keyToEvict = oldestKey else {
                break
            }
            if let removed = entries.removeValue(forKey: keyToEvict) {
                residentByteCount = max(
                    0,
                    residentByteCount - removed.byteCount
                )
            }
        }
    }

    private static func byteCount(for values: [Int]) -> Int {
        128 + values.count * MemoryLayout<Int>.stride
    }
}

private final class TimelineRulerSecondMarkCache {
    private let maxEntries: Int
    private let lock = NSLock()
    private var entries: [SecondMarkCacheKey: TimelineRulerTickCacheEntry] = [:]
    private var accessCounter: UInt64 = 0
    private var residentByteCount = 0

    init(maxEntries: Int) {
        self.maxEntries = max(1, maxEntries)
    }

    func value(forKey key: SecondMarkCacheKey) -> [Int]? {
        lock.lock()
        defer { lock.unlock() }
        trimToLimit()
        guard var entry = entries[key] else {
            return nil
        }
        accessCounter &+= 1
        entry.lastAccess = accessCounter
        entries[key] = entry
        return entry.values
    }

    func set(_ value: [Int], forKey key: SecondMarkCacheKey) {
        lock.lock()
        defer { lock.unlock() }
        let byteCount = Self.byteCount(for: value)
        let byteLimit = AdaptiveCacheByteAllocationPolicy.currentByteLimit(
            for: .timelineSecondMarks
        )
        if let replaced = entries.removeValue(forKey: key) {
            residentByteCount = max(0, residentByteCount - replaced.byteCount)
        }
        guard byteCount <= byteLimit else {
            return
        }
        accessCounter &+= 1
        entries[key] = TimelineRulerTickCacheEntry(
            values: value,
            lastAccess: accessCounter,
            byteCount: byteCount
        )
        residentByteCount += byteCount
        trimToLimit()
    }

    private func touch(_ key: SecondMarkCacheKey) {
        accessCounter &+= 1
        guard var entry = entries[key] else {
            return
        }
        entry.lastAccess = accessCounter
        entries[key] = entry
    }

    private func trimToLimit() {
        let byteLimit = AdaptiveCacheByteAllocationPolicy.currentByteLimit(
            for: .timelineSecondMarks
        )
        while entries.count > maxEntries || residentByteCount > byteLimit {
            var oldestKey: SecondMarkCacheKey?
            var oldestAccess = UInt64.max

            for (key, entry) in entries {
                if entry.lastAccess < oldestAccess {
                    oldestAccess = entry.lastAccess
                    oldestKey = key
                }
            }

            guard let keyToEvict = oldestKey else {
                break
            }
            if let removed = entries.removeValue(forKey: keyToEvict) {
                residentByteCount = max(
                    0,
                    residentByteCount - removed.byteCount
                )
            }
        }
    }

    private static func byteCount(for values: [Int]) -> Int {
        128 + values.count * MemoryLayout<Int>.stride
    }
}
