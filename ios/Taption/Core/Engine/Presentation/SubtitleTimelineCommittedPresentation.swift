import Foundation

/// Post-cache subtitle document handed directly to the retained subtitle lane.
///
/// `@Published` and `objectWillChange` only schedule SwiftUI reconciliation.
/// They cannot be the primary publication path for pixels owned by a mounted
/// UIKit/Core Animation surface. The model therefore publishes this packet
/// synchronously after its timeline cache is current and before the mutation's
/// main-actor input callback returns.
struct SubtitleTimelineCommittedPresentationPacket {
    let revision: Int
    let mutationID: String
    let mutationKind: String
    let createdUptime: TimeInterval
    let snapshot: TimelineSnapshot
}

struct SubtitleTimelineCommittedPresentationReceipt {
    let applied: Bool
    let revision: Int
    let elapsedMilliseconds: Double
    let visibleNodeCount: Int
}

@MainActor
protocol SubtitleTimelineCommittedPresentationConsumer: AnyObject {
    func applyCommittedSubtitlePresentation(
        _ packet: SubtitleTimelineCommittedPresentationPacket
    ) -> SubtitleTimelineCommittedPresentationReceipt
}

/// Per-editor synchronous bridge from canonical subtitle mutations to every
/// mounted retained subtitle surface. Consumers are weak so closing a scene
/// cannot leave presentation ownership alive.
@MainActor
final class SubtitleTimelineCommittedPresentationCoordinator {
    struct PublishSummary {
        let consumerCount: Int
        let appliedConsumerCount: Int
        let maximumConsumerMilliseconds: Double
        let elapsedMilliseconds: Double

        var allMountedConsumersApplied: Bool {
            consumerCount == appliedConsumerCount
        }
    }

    private final class WeakConsumer {
        weak var value: (any SubtitleTimelineCommittedPresentationConsumer)?

        init(_ value: any SubtitleTimelineCommittedPresentationConsumer) {
            self.value = value
        }
    }

    private var consumers: [ObjectIdentifier: WeakConsumer] = [:]

    var mountedConsumerCount: Int {
        removeReleasedConsumers()
        return consumers.count
    }

    func register(_ consumer: any SubtitleTimelineCommittedPresentationConsumer) {
        removeReleasedConsumers()
        consumers[ObjectIdentifier(consumer)] = WeakConsumer(consumer)
    }

    func unregister(_ consumer: any SubtitleTimelineCommittedPresentationConsumer) {
        consumers.removeValue(forKey: ObjectIdentifier(consumer))
    }

    /// Calls every mounted surface inline. Returning from this function means
    /// every live consumer has either applied this exact revision or explicitly
    /// rejected it as stale.
    func publish(
        _ packet: SubtitleTimelineCommittedPresentationPacket
    ) -> PublishSummary {
        let startedAt = ProcessInfo.processInfo.systemUptime
        removeReleasedConsumers()
        let liveConsumers = consumers.values.compactMap(\.value)
        var appliedConsumerCount = 0
        var maximumConsumerMilliseconds = 0.0

        for consumer in liveConsumers {
            let receipt = consumer.applyCommittedSubtitlePresentation(packet)
            if receipt.applied {
                appliedConsumerCount += 1
            }
            maximumConsumerMilliseconds = max(
                maximumConsumerMilliseconds,
                receipt.elapsedMilliseconds
            )
        }

        return PublishSummary(
            consumerCount: liveConsumers.count,
            appliedConsumerCount: appliedConsumerCount,
            maximumConsumerMilliseconds: maximumConsumerMilliseconds,
            elapsedMilliseconds: max(
                0,
                ProcessInfo.processInfo.systemUptime - startedAt
            ) * 1_000
        )
    }

    private func removeReleasedConsumers() {
        consumers = consumers.filter { $0.value.value != nil }
    }
}

extension TimelineSpliceEditScript {
    var committedPresentationMutationKind: String {
        switch self {
        case .unchanged:
            return "unchanged"
        case .textOnly:
            return "text_only"
        case .timingOnly:
            return "timing_only"
        case .replacement:
            return "replacement"
        case .unsupported:
            return "unsupported"
        }
    }
}
