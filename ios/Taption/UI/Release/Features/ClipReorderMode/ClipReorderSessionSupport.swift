import CoreGraphics
import Foundation

// LAYDRG1205: what the in-place clip reorder session still uses from the
// removed Clip Edit thumbnail surface.

nonisolated enum ClipReorderThumbnailRenderPolicy {
    static let maximumDisplaySize = CGSize(width: 280, height: 116)
    static let pixelBucket: CGFloat = 8

    static func pixelSize(
        displaySize: CGSize,
        displayScale: CGFloat
    ) -> CGSize {
        let resolvedScale = displayScale.isFinite && displayScale > 0
            ? min(3, max(1, displayScale))
            : 2
        let boundedWidth = min(
            maximumDisplaySize.width,
            max(1, displaySize.width.isFinite ? displaySize.width : 1)
        )
        let boundedHeight = min(
            maximumDisplaySize.height,
            max(1, displaySize.height.isFinite ? displaySize.height : 1)
        )
        func bucketed(_ value: CGFloat) -> CGFloat {
            let pixelBudget = max(1, floor(value * resolvedScale))
            guard pixelBudget >= pixelBucket else { return pixelBudget }
            return max(pixelBucket, floor(pixelBudget / pixelBucket) * pixelBucket)
        }
        return CGSize(
            width: bucketed(boundedWidth),
            height: bucketed(boundedHeight)
        )
    }
}

/// Prevents malformed media metadata or transient container geometry from
/// reaching SwiftUI's clipping mask as a non-finite frame.
nonisolated enum ClipReorderThumbnailLayoutPolicy {
    static let fallbackAspectRatio: CGFloat = 16.0 / 9.0
    private static let fallbackDisplayWidth: CGFloat = 62
    private static let fallbackDisplayHeight: CGFloat = 54

    static func isUsable(aspectRatio: CGFloat) -> Bool {
        aspectRatio.isFinite && aspectRatio > 0
    }

    static func aspectRatio(width: CGFloat, height: CGFloat) -> CGFloat? {
        guard width.isFinite,
              height.isFinite,
              width > 0,
              height > 0 else {
            return nil
        }
        let ratio = width / height
        return isUsable(aspectRatio: ratio) ? ratio : nil
    }

    static func displaySize(
        proposedHeight: CGFloat,
        slotWidth: CGFloat
    ) -> CGSize {
        let maximumSize = ClipReorderThumbnailRenderPolicy.maximumDisplaySize
        if proposedHeight == 0 || slotWidth == 0 {
            return .zero
        }
        let hasUsableHeight = proposedHeight.isFinite && proposedHeight > 0
        let height = hasUsableHeight
            ? min(maximumSize.height, proposedHeight)
            : fallbackDisplayHeight
        let width = slotWidth.isFinite && slotWidth > 0
            ? min(maximumSize.width, slotWidth)
            : fallbackDisplayWidth
        return CGSize(width: width, height: height)
    }
}

nonisolated struct ClipReorderLatencySummary: Equatable, Sendable {
    let sampleCount: Int
    let retainedSampleCount: Int
    let p50Milliseconds: Double
    let p95Milliseconds: Double
    let maximumMilliseconds: Double
}

@MainActor
final class ClipReorderLatencyRecorder {
    private var samples = Array(repeating: 0.0, count: 4_096)
    private var writeIndex = 0
    private var retainedSampleCount = 0
    private var sampleCount = 0

    func begin() {
        writeIndex = 0
        retainedSampleCount = 0
        sampleCount = 0
    }

    func record(milliseconds: Double) {
        guard milliseconds.isFinite, milliseconds >= 0 else { return }
        samples[writeIndex] = milliseconds
        writeIndex = (writeIndex + 1) % samples.count
        retainedSampleCount = min(samples.count, retainedSampleCount + 1)
        sampleCount += 1
    }

    func finish() -> ClipReorderLatencySummary {
        let retained: [Double]
        if retainedSampleCount == samples.count {
            retained = Array(samples[writeIndex...]) + Array(samples[..<writeIndex])
        } else {
            retained = Array(samples.prefix(retainedSampleCount))
        }
        let sorted = retained.sorted()
        func percentile(_ fraction: Double) -> Double {
            guard !sorted.isEmpty else { return 0 }
            let index = min(
                sorted.count - 1,
                max(0, Int(ceil(Double(sorted.count) * fraction)) - 1)
            )
            return sorted[index]
        }
        let summary = ClipReorderLatencySummary(
            sampleCount: sampleCount,
            retainedSampleCount: retainedSampleCount,
            p50Milliseconds: percentile(0.50),
            p95Milliseconds: percentile(0.95),
            maximumMilliseconds: sorted.last ?? 0
        )
        begin()
        return summary
    }
}
