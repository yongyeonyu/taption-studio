import Foundation

public enum AdaptiveCacheConsumer: CaseIterable, Sendable {
    case timelineFrameTicks
    case timelineSecondMarks
    case textLayout
    case waveformPeaks
    case waveformSpeech
    case waveformCombined
    case previewPosters
    case previewStrips
    case previewDescriptors
    case previewPlaybackAssets
    case rasterTextTiles
    case rasterTextPages
    case metalWaveform

    public var category: AdaptiveCacheCategory {
        switch self {
        case .timelineFrameTicks, .timelineSecondMarks:
            return .timeline
        case .textLayout:
            return .text
        case .waveformPeaks, .waveformSpeech, .waveformCombined:
            return .waveform
        case .previewPosters, .previewStrips, .previewDescriptors,
             .previewPlaybackAssets:
            return .preview
        case .rasterTextTiles, .rasterTextPages:
            return .raster
        case .metalWaveform:
            return .metal
        }
    }

    public var basisPoints: Int {
        switch self {
        case .timelineFrameTicks: return 600
        case .timelineSecondMarks: return 400
        case .textLayout: return 1_000
        case .waveformPeaks: return 1_500
        case .waveformSpeech: return 500
        case .waveformCombined: return 1_000
        case .previewPosters: return 800
        case .previewStrips: return 800
        case .previewDescriptors: return 100
        case .previewPlaybackAssets: return 300
        case .rasterTextTiles: return 1_300
        case .rasterTextPages: return 700
        case .metalWaveform: return 1_000
        }
    }
}

public enum AdaptiveCacheCategory: CaseIterable, Sendable {
    case timeline
    case text
    case waveform
    case preview
    case raster
    case metal
}

/// Pure byte apportionment and LOD-retention policy. The live device governor
/// remains in the app adapter and supplies only the current total budget.
public enum AdaptiveCacheByteAllocationPolicy {
    public static let totalBasisPoints = 10_000

    public static func byteLimit(
        for consumer: AdaptiveCacheConsumer,
        totalBudgetBytes: Int
    ) -> Int {
        apportionedBytes(
            totalBudgetBytes: totalBudgetBytes,
            basisPoints: consumer.basisPoints
        )
    }

    public static func byteLimit(
        for category: AdaptiveCacheCategory,
        totalBudgetBytes: Int
    ) -> Int {
        let basisPoints = AdaptiveCacheConsumer.allCases
            .filter { $0.category == category }
            .reduce(0) { $0 + $1.basisPoints }
        return apportionedBytes(
            totalBudgetBytes: totalBudgetBytes,
            basisPoints: basisPoints
        )
    }

    public static func retainedLODIndices(
        byteCounts: [Int],
        byteLimit: Int
    ) -> [Int] {
        let limit = max(0, byteLimit)
        guard limit > 0, !byteCounts.isEmpty else { return [] }
        var remaining = limit
        var retained: [Int] = []
        retained.reserveCapacity(byteCounts.count)
        for index in byteCounts.indices.reversed() {
            let cost = max(0, byteCounts[index])
            guard cost <= remaining else { continue }
            retained.append(index)
            remaining -= cost
        }
        return retained.sorted()
    }

    private static func apportionedBytes(
        totalBudgetBytes: Int,
        basisPoints: Int
    ) -> Int {
        let total = max(0, totalBudgetBytes)
        let points = min(totalBasisPoints, max(0, basisPoints))
        return (total / totalBasisPoints) * points
            + ((total % totalBasisPoints) * points) / totalBasisPoints
    }
}
