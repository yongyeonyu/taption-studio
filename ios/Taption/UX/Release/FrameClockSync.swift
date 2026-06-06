import CoreMedia
import Foundation

enum FrameRoundingMode: Sendable {
    case floor
    case nearest
    case ceil
}

enum FrameClockSync {
    private struct FrameTimebase: Sendable {
        let frameDurationValue: Int64
        let timescale: CMTimeScale
    }

    nonisolated static let defaultFPS = 30.0

    nonisolated static func normalizeFPS(_ value: Double) -> Double {
        guard value.isFinite, value > 0 else {
            return defaultFPS
        }
        return min(max(value, 1), 240)
    }

    nonisolated static func frame(for time: TimeInterval, fps: Double, mode: FrameRoundingMode = .nearest) -> Int {
        let safeTime = max(0, time.isFinite ? time : 0)
        let frameValue = safeTime * normalizeFPS(fps)
        switch mode {
        case .floor:
            return max(0, Int((frameValue + 0.000001).rounded(.down)))
        case .nearest:
            return max(0, Int((frameValue + 0.5).rounded(.down)))
        case .ceil:
            return max(0, Int((frameValue - 0.000001).rounded(.up)))
        }
    }

    nonisolated static func time(for frame: Int, fps: Double) -> TimeInterval {
        Double(max(frame, 0)) / normalizeFPS(fps)
    }

    nonisolated static func cmTime(for frame: Int, fps: Double) -> CMTime {
        let timebase = frameTimebase(for: fps)
        return CMTime(
            value: CMTimeValue(max(frame, 0)) * CMTimeValue(timebase.frameDurationValue),
            timescale: timebase.timescale
        )
    }

    nonisolated static func frameCount(duration: TimeInterval, fps: Double) -> Int {
        let safeDuration = max(0, duration.isFinite ? duration : 0)
        return max(0, Int((safeDuration * normalizeFPS(fps)).rounded()))
    }

    nonisolated static func clampedFrame(_ frame: Int, totalFrames: Int) -> Int {
        guard totalFrames > 0 else {
            return max(0, frame)
        }
        return max(0, min(frame, totalFrames))
    }

    nonisolated static func snappedTime(_ time: TimeInterval, fps: Double) -> TimeInterval {
        self.time(for: frame(for: time, fps: fps), fps: fps)
    }

    nonisolated static func segmentFrameRange(for segment: SubtitleSegment, fps: Double) -> ClosedRange<Int> {
        let startFrame = frame(for: segment.start, fps: fps, mode: .nearest)
        let endFrame = max(startFrame + 1, frame(for: segment.end, fps: fps, mode: .nearest))
        return startFrame...endFrame
    }

    nonisolated static func maxUpperFrame(
        for subtitles: [SubtitleSegment],
        fps: Double
    ) -> Int {
        var maxUpperFrame = 0
        for subtitle in subtitles {
            let segmentRange = segmentFrameRange(for: subtitle, fps: fps)
            if segmentRange.upperBound > maxUpperFrame {
                maxUpperFrame = segmentRange.upperBound
            }
        }
        return maxUpperFrame
    }

    nonisolated static func activeSegmentID(in subtitles: [SubtitleSegment], currentFrame: Int, fps: Double) -> UUID? {
        guard !subtitles.isEmpty else {
            return nil
        }

        let normalizedFPS = normalizeFPS(fps)
        let normalizedCurrentFrame = max(0, currentFrame)

        var orderedFrameRanges: [(id: UUID, index: Int, lower: Int, upper: Int)] = []
        orderedFrameRanges.reserveCapacity(subtitles.count)

        var isLikelySorted = true
        var previousStart: TimeInterval = -.infinity
        var previousIndex = Int.min

        for segment in subtitles where !segment.isGap {
            let range = segmentFrameRange(for: segment, fps: normalizedFPS)
            orderedFrameRanges.append((id: segment.id, index: segment.index, lower: range.lowerBound, upper: range.upperBound))

            if normalizedCurrentFrame >= range.lowerBound && normalizedCurrentFrame < range.upperBound {
                return segment.id
            }

            if isLikelySorted {
                if segment.start < previousStart || (segment.start == previousStart && segment.index < previousIndex) {
                    isLikelySorted = false
                }
            }

            previousStart = segment.start
            previousIndex = segment.index
        }

        guard !orderedFrameRanges.isEmpty else { return nil }

        if isLikelySorted {
            return nil
        }

        orderedFrameRanges.sort {
            if $0.lower == $1.lower {
                return $0.index < $1.index
            }
            return $0.lower < $1.lower
        }

        var low = 0
        var high = orderedFrameRanges.count - 1
        while low <= high {
            let mid = (low + high) / 2
            let segmentRange = orderedFrameRanges[mid]
            if normalizedCurrentFrame < segmentRange.lower {
                high = mid - 1
            } else if normalizedCurrentFrame >= segmentRange.upper {
                low = mid + 1
            } else {
                return segmentRange.id
            }
        }
        return nil
    }

    static func clockText(frame: Int, fps: Double) -> String {
        time(for: frame, fps: fps).frameClockText
    }

    private nonisolated static func frameTimebase(for fps: Double) -> FrameTimebase {
        let normalized = normalizeFPS(fps)
        if abs(normalized - 23.976) < 0.02 {
            return FrameTimebase(frameDurationValue: 1001, timescale: 24_000)
        }
        if abs(normalized - 29.97) < 0.02 {
            return FrameTimebase(frameDurationValue: 1001, timescale: 30_000)
        }
        if abs(normalized - 47.952) < 0.03 {
            return FrameTimebase(frameDurationValue: 1001, timescale: 48_000)
        }
        if abs(normalized - 59.94) < 0.02 {
            return FrameTimebase(frameDurationValue: 1001, timescale: 60_000)
        }
        if abs(normalized - 119.88) < 0.03 {
            return FrameTimebase(frameDurationValue: 1001, timescale: 120_000)
        }
        return FrameTimebase(
            frameDurationValue: 1000,
            timescale: CMTimeScale(max(1, Int32((normalized * 1000).rounded())))
        )
    }
}

private extension TimeInterval {
    var frameClockText: String {
        let totalSeconds = max(Int(self.rounded(.down)), 0)
        let hours = totalSeconds / 3600
        let minutes = (totalSeconds % 3600) / 60
        let seconds = totalSeconds % 60
        if hours > 0 {
            return String(format: "%02d:%02d:%02d", hours, minutes, seconds)
        }
        return String(format: "%02d:%02d", minutes, seconds)
    }
}
