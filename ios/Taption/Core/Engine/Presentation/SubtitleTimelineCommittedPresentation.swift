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
    let selectedSegmentID: UUID?
    let createdUptime: TimeInterval
    let snapshot: TimelineSnapshot
}

struct SubtitleTimelineCommittedPresentationReceipt {
    let applied: Bool
    let revision: Int
    let elapsedMilliseconds: Double
    let visibleNodeCount: Int
}

/// One input-callback subtitle preview handed directly to the retained lane.
///
/// This packet deliberately carries only frame overrides, a retained chrome
/// kind, and merge-highlight ids. Rebuilding a `TimelineSnapshot` for every
/// finger sample makes the
/// document-cadence text/fill pipeline part of a 240-Hz gesture. The mounted
/// Core Animation surface already owns the canonical snapshot, so an O(changed
/// segments) override is both sufficient and the only permitted hot path.
struct SubtitleTimelineLivePresentationPacket {
    enum Phase: String, Equatable {
        case changed
        case cancelled
        case mergeProposal
    }

    enum VisualKind: String, Equatable {
        case none
        case boundaryTrim
        case segmentMove
        /// Body long-press reorder. Unlike arrow/overwrite movement, this
        /// presentation replaces the source body completely while the finger
        /// remains down and uses the black-fill/white-text lift treatment.
        case segmentReorder

        var isWholeSegmentMove: Bool {
            self == .segmentMove || self == .segmentReorder
        }
    }

    let generation: UInt64
    let phase: Phase
    let visualKind: VisualKind
    let frameRanges: [UUID: SubtitleBoundaryFrameRange]
    let sourceGhostFrameRanges: [UUID: SubtitleBoundaryFrameRange]
    let overwriteBoundaryFrames: [Int]
    let selectedSegmentID: UUID?
    let mergePreviewSegmentIDs: Set<UUID>
    /// Segments whose canonical body/text stays fully legible during the live
    /// interaction. Sharp wins if an ID is also present in `dimmedSegmentIDs`.
    let sharpSegmentIDs: Set<UUID>
    /// Canonical segments crossed by an overwrite sweep. Their retained body
    /// and text are dimmed without rebuilding the document snapshot.
    let dimmedSegmentIDs: Set<UUID>
    /// Every subtitle body that has participated in the current whole-segment
    /// move. This is session-scoped rather than sample-scoped: once a segment
    /// is crossed, its canonical pixels stay suppressed until release/cancel.
    let wholeSegmentMoveReplacementSegmentIDs: Set<UUID>
    let createdUptime: TimeInterval
}

struct SubtitleTimelineLivePresentationReceipt {
    let applied: Bool
    let generation: UInt64
    let elapsedMilliseconds: Double
    let visibleNodeCount: Int
}

@MainActor
protocol SubtitleTimelineCommittedPresentationConsumer: AnyObject {
    var subtitlePresentationConsumerDiagnosticID: String { get }
    var subtitlePresentationConsumerDiagnosticRole: String { get }

    func applyCommittedSubtitlePresentation(
        _ packet: SubtitleTimelineCommittedPresentationPacket
    ) -> SubtitleTimelineCommittedPresentationReceipt

    func applyLiveSubtitlePresentation(
        _ packet: SubtitleTimelineLivePresentationPacket
    ) -> SubtitleTimelineLivePresentationReceipt
}

extension SubtitleTimelineCommittedPresentationConsumer {
    var subtitlePresentationConsumerDiagnosticID: String {
        String(describing: ObjectIdentifier(self))
    }

    var subtitlePresentationConsumerDiagnosticRole: String {
        String(reflecting: type(of: self))
    }
}

/// Per-editor synchronous bridge from canonical subtitle mutations to every
/// mounted retained subtitle surface. Consumers are weak so closing a scene
/// cannot leave presentation ownership alive.
@MainActor
final class SubtitleTimelineCommittedPresentationCoordinator {
    struct PublishSummary {
        /// `nil` for document commits; exact packet generation for live
        /// previews. Callers use this to correlate resolver, fanout and layer
        /// audit records without guessing from timestamps.
        let liveGeneration: UInt64?
        let consumerCount: Int
        let appliedConsumerCount: Int
        let maximumConsumerMilliseconds: Double
        let elapsedMilliseconds: Double

        var allMountedConsumersApplied: Bool {
            consumerCount == appliedConsumerCount
        }
    }

    struct LatestCommittedPresentation {
        let revision: Int
        let mutationID: String
        let selectedSegmentID: UUID?
        let snapshot: TimelineSnapshot
        let consumerCount: Int
        let appliedConsumerCount: Int

        var allMountedConsumersApplied: Bool {
            consumerCount == appliedConsumerCount
        }

        func frameRange(for segmentID: UUID) -> SubtitleBoundaryFrameRange? {
            snapshot.segments.first(where: { $0.id == segmentID }).map {
                SubtitleBoundaryFrameRange(
                    startFrame: $0.startFrame,
                    endFrame: $0.endFrame
                )
            }
        }
    }

    private final class WeakConsumer {
        weak var value: (any SubtitleTimelineCommittedPresentationConsumer)?

        init(_ value: any SubtitleTimelineCommittedPresentationConsumer) {
            self.value = value
        }
    }

    private var consumers: [ObjectIdentifier: WeakConsumer] = [:]
    private var liveGeneration: UInt64 = 0
    private var wholeMoveDiagnosticPacketCount = 0
    private var lastWholeMoveDiagnosticReplacementIDs: Set<UUID> = []
    private var lastWholeMoveDiagnosticConsumerIDs: Set<String> = []
    private(set) var latestCommittedPresentation:
        LatestCommittedPresentation?

    var mountedConsumerCount: Int {
        removeReleasedConsumers()
        return consumers.count
    }

    func register(_ consumer: any SubtitleTimelineCommittedPresentationConsumer) {
        removeReleasedConsumers()
        consumers[ObjectIdentifier(consumer)] = WeakConsumer(consumer)
        AutomationLogger.shared.log(
            "subtitle_live_presentation_consumer_registered",
            fields: [
                "consumer_id": .string(
                    consumer.subtitlePresentationConsumerDiagnosticID
                ),
                "consumer_role": .string(
                    consumer.subtitlePresentationConsumerDiagnosticRole
                ),
                "mounted_consumer_count": .int(consumers.count),
                "status": .string("registered")
            ]
        )
    }

    func unregister(_ consumer: any SubtitleTimelineCommittedPresentationConsumer) {
        consumers.removeValue(forKey: ObjectIdentifier(consumer))
        AutomationLogger.shared.log(
            "subtitle_live_presentation_consumer_unregistered",
            fields: [
                "consumer_id": .string(
                    consumer.subtitlePresentationConsumerDiagnosticID
                ),
                "consumer_role": .string(
                    consumer.subtitlePresentationConsumerDiagnosticRole
                ),
                "mounted_consumer_count": .int(consumers.count),
                "status": .string("unregistered")
            ]
        )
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

        let summary = PublishSummary(
            liveGeneration: nil,
            consumerCount: liveConsumers.count,
            appliedConsumerCount: appliedConsumerCount,
            maximumConsumerMilliseconds: maximumConsumerMilliseconds,
            elapsedMilliseconds: max(
                0,
                ProcessInfo.processInfo.systemUptime - startedAt
            ) * 1_000
        )
        latestCommittedPresentation = LatestCommittedPresentation(
            revision: packet.revision,
            mutationID: packet.mutationID,
            selectedSegmentID: packet.selectedSegmentID,
            snapshot: packet.snapshot,
            consumerCount: summary.consumerCount,
            appliedConsumerCount: summary.appliedConsumerCount
        )
        return summary
    }

    /// Publishes the exact live preview inline. Returning means every mounted
    /// subtitle surface has applied this generation (or rejected it as stale),
    /// so callers may enforce the 4.167-ms input budget without treating a
    /// later SwiftUI transaction as evidence.
    func publishLive(
        phase: SubtitleTimelineLivePresentationPacket.Phase,
        visualKind: SubtitleTimelineLivePresentationPacket.VisualKind = .none,
        frameRanges: [UUID: SubtitleBoundaryFrameRange],
        sourceGhostFrameRanges: [UUID: SubtitleBoundaryFrameRange] = [:],
        overwriteBoundaryFrames: [Int] = [],
        selectedSegmentID: UUID? = nil,
        mergePreviewSegmentIDs: Set<UUID> = [],
        sharpSegmentIDs: Set<UUID> = [],
        dimmedSegmentIDs: Set<UUID> = [],
        wholeSegmentMoveReplacementSegmentIDs: Set<UUID> = []
    ) -> PublishSummary {
        let startedAt = ProcessInfo.processInfo.systemUptime
        liveGeneration = liveGeneration == UInt64.max
            ? 1
            : liveGeneration + 1
        let packet = SubtitleTimelineLivePresentationPacket(
            generation: liveGeneration,
            phase: phase,
            visualKind: visualKind,
            frameRanges: frameRanges,
            sourceGhostFrameRanges: sourceGhostFrameRanges,
            overwriteBoundaryFrames: overwriteBoundaryFrames,
            selectedSegmentID: selectedSegmentID,
            mergePreviewSegmentIDs: mergePreviewSegmentIDs,
            sharpSegmentIDs: sharpSegmentIDs,
            dimmedSegmentIDs: dimmedSegmentIDs,
            wholeSegmentMoveReplacementSegmentIDs:
                wholeSegmentMoveReplacementSegmentIDs,
            createdUptime: startedAt
        )
        removeReleasedConsumers()
        let liveConsumers = consumers.compactMap { _, weakConsumer in
            weakConsumer.value
        }
        var appliedConsumerCount = 0
        var maximumConsumerMilliseconds = 0.0
        var receiptDiagnostics: [String] = []
        receiptDiagnostics.reserveCapacity(liveConsumers.count)

        for consumer in liveConsumers {
            let receipt = consumer.applyLiveSubtitlePresentation(packet)
            if receipt.applied {
                appliedConsumerCount += 1
            }
            maximumConsumerMilliseconds = max(
                maximumConsumerMilliseconds,
                receipt.elapsedMilliseconds
            )
            receiptDiagnostics.append(
                [
                    consumer.subtitlePresentationConsumerDiagnosticID,
                    consumer.subtitlePresentationConsumerDiagnosticRole,
                    receipt.applied ? "applied" : "rejected",
                    String(format: "%.3f", receipt.elapsedMilliseconds),
                    String(receipt.visibleNodeCount)
                ].joined(separator: "|")
            )
        }

        let summary = PublishSummary(
            liveGeneration: packet.generation,
            consumerCount: liveConsumers.count,
            appliedConsumerCount: appliedConsumerCount,
            maximumConsumerMilliseconds: maximumConsumerMilliseconds,
            elapsedMilliseconds: max(
                0,
                ProcessInfo.processInfo.systemUptime - startedAt
            ) * 1_000
        )
        recordWholeSegmentMoveFanoutIfNeeded(
            packet: packet,
            consumers: liveConsumers,
            receiptDiagnostics: receiptDiagnostics,
            summary: summary
        )
        return summary
    }

    /// Restores a cancelled proposal from the newest post-cache canonical
    /// snapshot, not from a gesture-local preview or a later SwiftUI rebuild.
    /// The explicit ranges make cancellation visible before this callback
    /// returns even when a retained consumer's local columns were mid-preview.
    func publishCanonicalRestore(
        segmentIDs: Set<UUID>,
        selectedSegmentID: UUID?
    ) -> PublishSummary {
        let canonicalRanges: [UUID: SubtitleBoundaryFrameRange]
        if let latestCommittedPresentation {
            canonicalRanges = segmentIDs.reduce(into: [:]) { result, id in
                if let range = latestCommittedPresentation.frameRange(
                    for: id
                ) {
                    result[id] = range
                }
            }
        } else {
            canonicalRanges = [:]
        }
        return publishLive(
            phase: .cancelled,
            frameRanges: canonicalRanges,
            selectedSegmentID: selectedSegmentID
        )
    }

    private func removeReleasedConsumers() {
        consumers = consumers.filter { $0.value.value != nil }
    }

    private func recordWholeSegmentMoveFanoutIfNeeded(
        packet: SubtitleTimelineLivePresentationPacket,
        consumers: [any SubtitleTimelineCommittedPresentationConsumer],
        receiptDiagnostics: [String],
        summary: PublishSummary
    ) {
        guard packet.visualKind.isWholeSegmentMove else {
            if packet.phase != .changed {
                wholeMoveDiagnosticPacketCount = 0
                lastWholeMoveDiagnosticReplacementIDs = []
                lastWholeMoveDiagnosticConsumerIDs = []
            }
            return
        }

        wholeMoveDiagnosticPacketCount += 1
        let consumerIDs = Set(
            consumers.map(\.subtitlePresentationConsumerDiagnosticID)
        )
        let replacementIDsChanged =
            packet.wholeSegmentMoveReplacementSegmentIDs
                != lastWholeMoveDiagnosticReplacementIDs
        let consumerSetChanged = consumerIDs
            != lastWholeMoveDiagnosticConsumerIDs
        let missingReplacementIDs = Set(packet.frameRanges.keys)
            .subtracting(packet.wholeSegmentMoveReplacementSegmentIDs)
        let selectedMissingReplacement = packet.selectedSegmentID.map {
            !packet.wholeSegmentMoveReplacementSegmentIDs.contains($0)
        } ?? false
        let overBudget = summary.elapsedMilliseconds
            > InteractionFrameBudgetPolicy.budgetMilliseconds()
        let hasAnomaly = summary.consumerCount == 0
            || !summary.allMountedConsumersApplied
            || !missingReplacementIDs.isEmpty
            || selectedMissingReplacement
            || !packet.sourceGhostFrameRanges.isEmpty
            || packet.wholeSegmentMoveReplacementSegmentIDs.isEmpty
            || overBudget
        let isPeriodicSample = wholeMoveDiagnosticPacketCount == 1
            || wholeMoveDiagnosticPacketCount.isMultiple(of: 8)
        guard replacementIDsChanged
                || consumerSetChanged
                || isPeriodicSample
                || hasAnomaly else {
            return
        }
        lastWholeMoveDiagnosticReplacementIDs =
            packet.wholeSegmentMoveReplacementSegmentIDs
        lastWholeMoveDiagnosticConsumerIDs = consumerIDs

        AutomationLogger.shared.log(
            hasAnomaly
                ? "subtitle_whole_move_packet_fanout_anomaly"
                : "subtitle_whole_move_packet_fanout",
            fields: [
                "generation": .string(String(packet.generation)),
                "packet_sample_index": .int(wholeMoveDiagnosticPacketCount),
                "phase": .string(packet.phase.rawValue),
                "visual_kind": .string(packet.visualKind.rawValue),
                "selected_segment_id": .string(
                    packet.selectedSegmentID?.uuidString ?? ""
                ),
                "frame_range_count": .int(packet.frameRanges.count),
                "frame_range_ids": .string(
                    AutomationLogger.sortedIDList(packet.frameRanges.keys)
                ),
                "frame_ranges": .string(
                    AutomationLogger.sortedFrameRangeMap(packet.frameRanges)
                ),
                "replacement_segment_count": .int(
                    packet.wholeSegmentMoveReplacementSegmentIDs.count
                ),
                "replacement_segment_ids": .string(
                    AutomationLogger.sortedIDList(
                        packet.wholeSegmentMoveReplacementSegmentIDs
                    )
                ),
                "sharp_segment_ids": .string(
                    AutomationLogger.sortedIDList(packet.sharpSegmentIDs)
                ),
                "dimmed_segment_ids": .string(
                    AutomationLogger.sortedIDList(packet.dimmedSegmentIDs)
                ),
                "source_ghost_count": .int(
                    packet.sourceGhostFrameRanges.count
                ),
                "source_ghost_ranges": .string(
                    AutomationLogger.sortedFrameRangeMap(
                        packet.sourceGhostFrameRanges
                    )
                ),
                "frame_ids_missing_replacement_ids": .string(
                    AutomationLogger.sortedIDList(missingReplacementIDs)
                ),
                "selected_missing_replacement": .bool(
                    selectedMissingReplacement
                ),
                "mounted_consumer_count": .int(summary.consumerCount),
                "applied_consumer_count": .int(
                    summary.appliedConsumerCount
                ),
                "consumer_ids": .string(
                    consumerIDs.sorted().joined(separator: ",")
                ),
                "consumer_roles": .string(
                    consumers.map(\.subtitlePresentationConsumerDiagnosticRole)
                        .sorted()
                        .joined(separator: ",")
                ),
                "consumer_receipts_id_role_status_ms_visible": .string(
                    receiptDiagnostics.sorted().joined(separator: ",")
                ),
                "multiple_mounted_consumers": .bool(
                    summary.consumerCount > 1
                ),
                "maximum_consumer_ms": .double(
                    summary.maximumConsumerMilliseconds
                ),
                "fanout_elapsed_ms": .double(summary.elapsedMilliseconds),
                "frame_budget_ms": .double(
                    InteractionFrameBudgetPolicy.budgetMilliseconds()
                ),
                "status": .string(hasAnomaly ? "anomaly" : "sampled")
            ]
        )
    }
}

extension TimelineSpliceEditScript {
    var committedPresentationMutationKind: String {
        switch self {
        case .unchanged:
            return "unchanged"
        case .indexOnly:
            return "index_only"
        case .textOnly:
            return "text_only"
        case .timingOnly:
            return "timing_only"
        case .replacement:
            return "replacement"
        case .replacementWithIndexNormalization:
            return "replacement_with_index_normalization"
        case .unsupported:
            return "unsupported"
        }
    }
}
