import Foundation
import Combine
import AVFoundation
import Photos
import QuartzCore

struct PlaybackActiveSubtitleVisualTransaction {
    let currentFrame: Int
    let sourceName: String
    let previousSubtitleID: UUID?
    let activeSubtitleID: UUID?
    let activeSubtitleText: String
    let activeSubtitleSegment: SubtitleSegment?
    let isBoundaryTransaction: Bool
}

enum PlaybackActiveSubtitleVisualTransactionBus {
    static let publisher = PassthroughSubject<PlaybackActiveSubtitleVisualTransaction, Never>()

    static func publish(_ transaction: PlaybackActiveSubtitleVisualTransaction) {
        publisher.send(transaction)
    }
}

/// Which edge of the selected NLE clip a `<<` / `>>` transport press targets
/// while the timeline is in clip edit mode.
nonisolated enum NLEClipTransportJumpEdge: String, Sendable {
    case start
    case end
}

