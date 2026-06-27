import AVFoundation
import CoreGraphics
import Foundation

nonisolated struct VideoCutBoundaryDetectionSample: Equatable, Sendable {
    let frame: Int
    let luma: Double
    let edge: Double
    let lumaHistogram: [Double]

    init(frame: Int, luma: Double, edge: Double, lumaHistogram: [Double]) {
        self.frame = frame
        self.luma = luma
        self.edge = edge
        self.lumaHistogram = lumaHistogram
    }
}

nonisolated struct VideoCutBoundaryDetectionResult: Equatable, Sendable {
    let frames: [Int]
    let sampleCount: Int
    let durationSeconds: TimeInterval
}

nonisolated enum VideoCutBoundaryDetectionPolicy {
    static func detectedFrames(
        from samples: [VideoCutBoundaryDetectionSample],
        totalFrames: Int,
        minimumDistanceFrames: Int
    ) -> [Int] {
        guard samples.count >= 2, totalFrames > 1 else { return [] }
        let ordered = samples.sorted { $0.frame < $1.frame }
        let transitions = zip(ordered, ordered.dropFirst()).map { previous, current in
            let histogramDelta = histogramDistance(previous.lumaHistogram, current.lumaHistogram)
            let lumaDelta = abs(current.luma - previous.luma)
            let edgeDelta = abs(current.edge - previous.edge)
            return (
                frame: min(max(1, current.frame), max(1, totalFrames - 1)),
                score: histogramDelta * 0.70 + lumaDelta * 0.20 + edgeDelta * 0.10,
                histogramDelta: histogramDelta,
                lumaDelta: lumaDelta,
                edgeDelta: edgeDelta
            )
        }

        guard !transitions.isEmpty else { return [] }
        let mean = transitions.map(\.score).reduce(0, +) / Double(transitions.count)
        let variance = transitions
            .map { pow($0.score - mean, 2) }
            .reduce(0, +) / Double(transitions.count)
        let standardDeviation = sqrt(variance)
        let adaptiveThreshold = max(0.18, mean + min(0.16, max(0.05, standardDeviation * 0.6)))

        var result: [Int] = []
        for transition in transitions.sorted(by: { $0.score > $1.score }) {
            guard transition.score >= adaptiveThreshold else { continue }
            guard (transition.histogramDelta >= 0.14 && transition.lumaDelta >= 0.12)
                || transition.lumaDelta >= 0.18
                || transition.edgeDelta >= 0.20 else {
                continue
            }
            guard !result.contains(where: { abs($0 - transition.frame) < minimumDistanceFrames }) else {
                continue
            }
            result.append(transition.frame)
        }
        return result.sorted()
    }

    private static func histogramDistance(_ lhs: [Double], _ rhs: [Double]) -> Double {
        let count = min(lhs.count, rhs.count)
        guard count > 0 else { return 0 }
        let distance = zip(lhs.prefix(count), rhs.prefix(count))
            .map { abs($0 - $1) }
            .reduce(0, +)
        return distance * 0.5
    }
}

nonisolated enum VideoCutBoundaryBackgroundDetector {
    static let defaultMaximumSampleCount = 48

    static func detect(
        in asset: AVAsset,
        fps: Double,
        totalFrames: Int,
        duration: TimeInterval,
        maximumSampleCount: Int = defaultMaximumSampleCount
    ) async -> VideoCutBoundaryDetectionResult {
        let started = Date()
        guard totalFrames > 1, duration > 0, maximumSampleCount >= 2 else {
            return VideoCutBoundaryDetectionResult(frames: [], sampleCount: 0, durationSeconds: 0)
        }

        let times = sampleTimes(duration: duration, maximumSampleCount: maximumSampleCount)
        let samples = await imageSamples(from: asset, times: times, fps: FrameClockSync.normalizeFPS(fps))
        let minimumDistance = max(12, Int((FrameClockSync.normalizeFPS(fps) * 0.45).rounded()))
        let frames = VideoCutBoundaryDetectionPolicy.detectedFrames(
            from: samples,
            totalFrames: totalFrames,
            minimumDistanceFrames: minimumDistance
        )
        return VideoCutBoundaryDetectionResult(
            frames: frames,
            sampleCount: samples.count,
            durationSeconds: Date().timeIntervalSince(started)
        )
    }

    private static func sampleTimes(duration: TimeInterval, maximumSampleCount: Int) -> [NSValue] {
        let count = min(maximumSampleCount, max(2, Int(duration.rounded(.up))))
        let step = duration / Double(count)
        return (0..<count).map { index in
            let seconds = min(duration, (Double(index) + 0.5) * step)
            return NSValue(time: CMTime(seconds: seconds, preferredTimescale: 600))
        }
    }

    private static func imageSamples(
        from asset: AVAsset,
        times: [NSValue],
        fps: Double
    ) async -> [VideoCutBoundaryDetectionSample] {
        await withCheckedContinuation { continuation in
            let generator = AVAssetImageGenerator(asset: asset)
            generator.appliesPreferredTrackTransform = true
            generator.maximumSize = CGSize(width: 144, height: 81)
            generator.requestedTimeToleranceBefore = CMTime(seconds: 0.08, preferredTimescale: 600)
            generator.requestedTimeToleranceAfter = CMTime(seconds: 0.08, preferredTimescale: 600)

            let lock = NSLock()
            var remaining = times.count
            var samples: [VideoCutBoundaryDetectionSample] = []
            samples.reserveCapacity(times.count)

            generator.generateCGImagesAsynchronously(forTimes: times) { requestedTime, image, actualTime, result, _ in
                defer {
                    lock.lock()
                    remaining -= 1
                    let isFinished = remaining == 0
                    let resolved = samples.sorted { $0.frame < $1.frame }
                    lock.unlock()
                    if isFinished {
                        continuation.resume(returning: resolved)
                    }
                }

                guard result == .succeeded,
                      let image,
                      let features = features(from: image)
                else {
                    return
                }
                let time = actualTime.isValid ? actualTime : requestedTime
                let frame = max(0, FrameClockSync.frame(for: time.seconds, fps: fps))
                let sample = VideoCutBoundaryDetectionSample(
                    frame: frame,
                    luma: features.luma,
                    edge: features.edge,
                    lumaHistogram: features.lumaHistogram
                )
                lock.lock()
                samples.append(sample)
                lock.unlock()
            }
        }
    }

    private static func features(from image: CGImage) -> (luma: Double, edge: Double, lumaHistogram: [Double])? {
        let width = 32
        let height = 18
        let bytesPerPixel = 4
        let bytesPerRow = width * bytesPerPixel
        var pixels = [UInt8](repeating: 0, count: bytesPerRow * height)
        guard let context = CGContext(
            data: &pixels,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: bytesPerRow,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else {
            return nil
        }
        context.interpolationQuality = .low
        context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))

        var lumaValues = [Double](repeating: 0, count: width * height)
        var histogram = [Double](repeating: 0, count: 8)
        var lumaSum = 0.0
        for index in 0..<(width * height) {
            let offset = index * bytesPerPixel
            let red = Double(pixels[offset]) / 255
            let green = Double(pixels[offset + 1]) / 255
            let blue = Double(pixels[offset + 2]) / 255
            let luma = 0.2126 * red + 0.7152 * green + 0.0722 * blue
            lumaValues[index] = luma
            lumaSum += luma
            let bucket = min(histogram.count - 1, Int((luma * Double(histogram.count)).rounded(.down)))
            histogram[bucket] += 1
        }

        let count = Double(width * height)
        histogram = histogram.map { $0 / count }

        var edgeSum = 0.0
        var edgeCount = 0
        for y in 0..<height {
            for x in 1..<width {
                let index = y * width + x
                edgeSum += abs(lumaValues[index] - lumaValues[index - 1])
                edgeCount += 1
            }
        }

        return (
            luma: lumaSum / count,
            edge: edgeCount > 0 ? edgeSum / Double(edgeCount) : 0,
            lumaHistogram: histogram
        )
    }
}
