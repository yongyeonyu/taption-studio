import Foundation
import TaptionCoreEngine

nonisolated enum AdaptiveCacheConsumer: CaseIterable, Sendable {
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

    var category: AdaptiveCacheCategory {
        switch self {
        case .timelineFrameTicks, .timelineSecondMarks: .timeline
        case .textLayout: .text
        case .waveformPeaks, .waveformSpeech, .waveformCombined: .waveform
        case .previewPosters, .previewStrips, .previewDescriptors,
             .previewPlaybackAssets: .preview
        case .rasterTextTiles, .rasterTextPages: .raster
        case .metalWaveform: .metal
        }
    }

    var basisPoints: Int {
        packageValue.basisPoints
    }

    fileprivate var packageValue: TaptionCoreEngine.AdaptiveCacheConsumer {
        switch self {
        case .timelineFrameTicks: .timelineFrameTicks
        case .timelineSecondMarks: .timelineSecondMarks
        case .textLayout: .textLayout
        case .waveformPeaks: .waveformPeaks
        case .waveformSpeech: .waveformSpeech
        case .waveformCombined: .waveformCombined
        case .previewPosters: .previewPosters
        case .previewStrips: .previewStrips
        case .previewDescriptors: .previewDescriptors
        case .previewPlaybackAssets: .previewPlaybackAssets
        case .rasterTextTiles: .rasterTextTiles
        case .rasterTextPages: .rasterTextPages
        case .metalWaveform: .metalWaveform
        }
    }
}

nonisolated enum AdaptiveCacheCategory: CaseIterable, Sendable {
    case timeline
    case text
    case waveform
    case preview
    case raster
    case metal

    fileprivate var packageValue: TaptionCoreEngine.AdaptiveCacheCategory {
        switch self {
        case .timeline: .timeline
        case .text: .text
        case .waveform: .waveform
        case .preview: .preview
        case .raster: .raster
        case .metal: .metal
        }
    }
}

/// App seam that injects the live resource-governor budget into the package's
/// deterministic byte allocation policy.
nonisolated enum AdaptiveCacheByteAllocationPolicy {
    static let totalBasisPoints =
        TaptionCoreEngine.AdaptiveCacheByteAllocationPolicy.totalBasisPoints

    static func byteLimit(
        for consumer: AdaptiveCacheConsumer,
        totalBudgetBytes: Int
    ) -> Int {
        TaptionCoreEngine.AdaptiveCacheByteAllocationPolicy.byteLimit(
            for: consumer.packageValue,
            totalBudgetBytes: totalBudgetBytes
        )
    }

    static func byteLimit(
        for category: AdaptiveCacheCategory,
        totalBudgetBytes: Int
    ) -> Int {
        TaptionCoreEngine.AdaptiveCacheByteAllocationPolicy.byteLimit(
            for: category.packageValue,
            totalBudgetBytes: totalBudgetBytes
        )
    }

    static func currentByteLimit(for consumer: AdaptiveCacheConsumer) -> Int {
        byteLimit(
            for: consumer,
            totalBudgetBytes: AdaptiveResourceGovernor.shared.currentBudget
                .cacheBudgetBytes
        )
    }

    static func retainedLODIndices(
        byteCounts: [Int],
        byteLimit: Int
    ) -> [Int] {
        TaptionCoreEngine.AdaptiveCacheByteAllocationPolicy.retainedLODIndices(
            byteCounts: byteCounts,
            byteLimit: byteLimit
        )
    }
}
