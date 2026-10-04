import Foundation
import TaptionFileSupportKit

nonisolated struct BatchCaptionQueueOutputNames: Codable, Equatable, Hashable, Sendable {
    let srtFilename: String
    let movieFilename: String
}

nonisolated enum BatchCaptionQueueOutputNamePlanner {
    nonisolated static func reserve(
        stem: String,
        unavailable: Set<String>
    ) -> BatchCaptionQueueOutputNames {
        let names = TaptionPairedOutputNamePlanner.reserve(stem: stem, firstExtension: "srt",
            secondStemSuffix: "_자막", secondExtension: "mov", unavailable: unavailable)
        return BatchCaptionQueueOutputNames(srtFilename: names.first, movieFilename: names.second)
    }
}
