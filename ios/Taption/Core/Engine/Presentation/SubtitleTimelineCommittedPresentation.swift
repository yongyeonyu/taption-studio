import Foundation
import CoreGraphics

/// A clip permutation in the domain of the retained, pre-edit waveform cache.
/// Source media offsets are deliberately not used as cache offsets: a cache
/// may already contain several media sources on the canonical project spine.
nonisolated struct TimelineClipEditFrameMap: Equatable, Sendable {
    struct Span: Equatable, Sendable {
        let clipID: String
        let source: Range<Int>
        let destination: Range<Int>
    }

    struct Slice: Equatable, Sendable {
        let clipID: String
        let sourceFrames: Range<Double>
        let destinationX: Range<CGFloat>
        let sourceContentOffsetX: CGFloat
        let sourceContentWidth: CGFloat
        let sourceClipFrames: Range<Int>
        let destinationClipFrames: Range<Int>
    }

    let sourceTotalFrames: Int
    let totalFrames: Int
    let spans: [Span]
    let sourceWaveformID: String?
    let sourceWaveformRevision: UInt64?
    /// The entry producer retained for the lifetime of a clip permutation.
    /// Equality deliberately uses source identity and revision above instead
    /// of comparing retained peak or speech arrays on the input path.
    let retainedWaveformCache: WaveformLowResolutionCache?
    let retainedWaveformSpeechRanges: [WaveformSpeechRange]
    let retainedTimelineFPS: Double?

    init?(sourceClips: [TimelineSnapshot.Clip], clips: [TimelineSnapshot.Clip],
          sourceTotalFrames: Int, totalFrames: Int, sourceWaveformID: String? = nil,
          sourceWaveformRevision: UInt64? = nil,
          retainedWaveformCache: WaveformLowResolutionCache? = nil,
          retainedWaveformSpeechRanges: [WaveformSpeechRange] = [],
          retainedTimelineFPS: Double? = nil) {
        guard sourceTotalFrames > 0, totalFrames > 0,
              Set(sourceClips.map(\.id)).count == sourceClips.count,
              Set(clips.map(\.id)).count == clips.count,
              sourceClips.allSatisfy({ $0.startFrame >= 0 && $0.endFrame > $0.startFrame
                  && $0.endFrame <= sourceTotalFrames }),
              zip(sourceClips, sourceClips.dropFirst()).allSatisfy({ $0.0.endFrame <= $0.1.startFrame })
        else { return nil }
        let sourceByID = Dictionary(uniqueKeysWithValues: sourceClips.map { ($0.id, $0) })
        var spans: [Span] = []
        var previousEnd = 0
        for clip in clips {
            guard let source = sourceByID[clip.id],
                  source.startFrame >= 0, source.endFrame <= sourceTotalFrames,
                  source.endFrame > source.startFrame,
                  clip.startFrame >= previousEnd, clip.endFrame <= totalFrames,
                  clip.endFrame > clip.startFrame,
                  source.endFrame - source.startFrame == clip.endFrame - clip.startFrame
            else { return nil }
            spans.append(Span(clipID: clip.id,
                              source: source.startFrame..<source.endFrame,
                              destination: clip.startFrame..<clip.endFrame))
            previousEnd = clip.endFrame
        }
        self.sourceTotalFrames = sourceTotalFrames
        self.totalFrames = totalFrames
        self.spans = spans
        self.sourceWaveformID = sourceWaveformID
        self.sourceWaveformRevision = sourceWaveformRevision
        self.retainedWaveformCache = retainedWaveformCache
        self.retainedWaveformSpeechRanges = retainedWaveformSpeechRanges
        self.retainedTimelineFPS = retainedTimelineFPS
    }

    static func == (lhs: TimelineClipEditFrameMap, rhs: TimelineClipEditFrameMap) -> Bool {
        lhs.sourceTotalFrames == rhs.sourceTotalFrames
            && lhs.totalFrames == rhs.totalFrames
            && lhs.spans == rhs.spans
            && lhs.sourceWaveformID == rhs.sourceWaveformID
            && lhs.sourceWaveformRevision == rhs.sourceWaveformRevision
    }

    func sourceFrame(at frame: Int) -> Int? {
        guard let span = spans.first(where: { $0.destination.contains(frame) }) else { return nil }
        return span.source.lowerBound + (frame - span.destination.lowerBound)
    }

    /// The retained waveform's frame-to-pixel projection is independent of
    /// the renderer underneath. Half-open bounds give each seam one owner.
    func visibleSlices(contentOffsetX: CGFloat, contentWidth: CGFloat,
                       viewportWidth: CGFloat) -> [Slice] {
        guard contentOffsetX.isFinite, contentWidth.isFinite, viewportWidth.isFinite,
              contentWidth > 0, viewportWidth > 0 else { return [] }
        let pixelsPerFrame = contentWidth / CGFloat(totalFrames)
        return spans.compactMap { span in
            let startX = contentOffsetX + CGFloat(span.destination.lowerBound) * pixelsPerFrame
            let endX = contentOffsetX + CGFloat(span.destination.upperBound) * pixelsPerFrame
            let left = max(0, startX)
            let right = min(viewportWidth, endX)
            guard right > left else { return nil }
            let sourceStart = Double(span.source.lowerBound) + Double((left - startX) / pixelsPerFrame)
            let sourceEnd = Double(span.source.lowerBound) + Double((right - startX) / pixelsPerFrame)
            return Slice(clipID: span.clipID,
                         sourceFrames: sourceStart..<sourceEnd,
                         destinationX: left..<right,
                         sourceContentOffsetX: contentOffsetX
                            + CGFloat(span.destination.lowerBound - span.source.lowerBound) * pixelsPerFrame,
                         sourceContentWidth: CGFloat(sourceTotalFrames) * pixelsPerFrame,
                         sourceClipFrames: span.source,
                         destinationClipFrames: span.destination)
        }
    }
}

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
    /// Exact changed span in the already-ordered presentation row domain.
    /// `nil` means the producer cannot prove a bounded replacement and the
    /// retained surface must take its full document-cadence rebuild path.
    let presentationReplacementRange: Range<Int>?
    let selectedSegmentID: UUID?
    let createdUptime: TimeInterval
    let snapshot: TimelineSnapshot
    /// Optional compressed-timeline (drawn-space) counterpart for timeline
    /// lane and subtitle editor transcript surfaces when hidden clips remove
    /// timeline width. Stored `snapshot` and `revision` remain unchanged for
    /// document/edit identity.
    let drawnSnapshot: TimelineSnapshot?
    let drawnPresentationRevision: Int?

    var effectiveTimelineLaneSnapshot: TimelineSnapshot {
        drawnSnapshot ?? snapshot
    }

    var effectiveTimelineLaneRevision: Int {
        drawnPresentationRevision ?? revision
    }

    init(
        revision: Int,
        mutationID: String,
        mutationKind: String,
        presentationReplacementRange: Range<Int>? = nil,
        selectedSegmentID: UUID?,
        createdUptime: TimeInterval,
        snapshot: TimelineSnapshot,
        drawnSnapshot: TimelineSnapshot? = nil,
        drawnPresentationRevision: Int? = nil
    ) {
        self.revision = revision
        self.mutationID = mutationID
        self.mutationKind = mutationKind
        self.presentationReplacementRange = presentationReplacementRange
        self.selectedSegmentID = selectedSegmentID
        self.createdUptime = createdUptime
        self.snapshot = snapshot
        self.drawnSnapshot = drawnSnapshot
        self.drawnPresentationRevision = drawnPresentationRevision
    }
}

struct SubtitleTimelineCommittedPresentationReceipt {
    let applied: Bool
    let revision: Int
    let elapsedMilliseconds: Double
    let visibleNodeCount: Int
}

/// The one subtitle boundary whose arrow is owned by the live overlay during
/// a trim. The opposite arrow remains canonical because that boundary has not
/// moved.
nonisolated enum SubtitleTimelineLiveBoundaryEdge: String, Equatable, Sendable {
    case start
    case end
}

/// Prepared once at Clip Edit entry. This is presentation-only topology:
/// split word IDs may differ from the canonical document, which is untouched
/// until Confirm. Subsequent packets reuse these rows and change frames only.
struct SubtitleTimelineClipEditTopology {
    let id: UUID
    let canonicalRevision: Int
    let snapshot: TimelineSnapshot
    let subtitles: [SubtitleSegment]
    /// Split rows retain their canonical owner; visible IDs must never be
    /// substituted for document IDs when routing a preview edit.
    let sourceSubtitleIDBySegmentID: [UUID: UUID]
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

        nonisolated var isWholeSegmentMove: Bool {
            self == .segmentMove || self == .segmentReorder
        }
    }

    let generation: UInt64
    let phase: Phase
    let visualKind: VisualKind
    let activeBoundaryEdge: SubtitleTimelineLiveBoundaryEdge?
    /// The packet contains an override for every retained timeline row. A
    /// continuing clip-reorder preview can therefore replace the prior frame
    /// columns in place instead of restoring the same canonical columns first.
    let replacesAllFrameRanges: Bool
    /// Dense full-document geometry whose offsets match the accompanying
    /// stable row IDs. Clip reorder reuses one topology for its whole session,
    /// allowing retained consumers to validate identity once and then update
    /// flat frame columns without a UUID hash lookup per row.
    let orderedFrameRangeTopologyID: UUID?
    let orderedFrameRangeSegmentIDs: [UUID]
    let orderedFrameRanges: [SubtitleBoundaryFrameRange]
    /// Positions in live timeline order, expressed as offsets into the stable
    /// canonical row columns above. Clip reorder can change temporal order
    /// without copying row text or rebuilding the committed snapshot.
    let presentationOrderRowOffsets: [Int]
    /// Prefix maximum of normalized end frames in presentation order. This
    /// makes the live visibility lower bound exact even when a long subtitle
    /// overlaps several shorter, non-chain-overlapping rows.
    let presentationPrefixMaximumEndFrames: [Int]
    /// Sorted, merged non-gap runs for the live geometry. The retained density
    /// strip consumes these instead of showing stale canonical occupancy while
    /// a clip permutation is still transient.
    let presentationSubtitleFrameRuns: [ClosedRange<Int>]
    let frameRanges: [UUID: SubtitleBoundaryFrameRange]
    let sourceGhostFrameRanges: [UUID: SubtitleBoundaryFrameRange]
    let overwriteBoundaryFrames: [Int]
    let selectedSegmentID: UUID?
    /// Stable identity of the subtitle body being moved. Replacement IDs also
    /// include crossed rows, so they must never drive the editor's move row.
    let movingSegmentID: UUID?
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
    var clipEditTopology: SubtitleTimelineClipEditTopology? = nil
    var clipEditFrameMap: TimelineClipEditFrameMap? = nil

    var effectiveFrameRangeCount: Int {
        orderedFrameRangeTopologyID == nil
            ? frameRanges.count
            : orderedFrameRanges.count
    }

    func frameRange(for segmentID: UUID) -> SubtitleBoundaryFrameRange? {
        if let direct = frameRanges[segmentID] { return direct }
        guard let offset = orderedFrameRangeSegmentIDs.firstIndex(of: segmentID),
              orderedFrameRanges.indices.contains(offset) else {
            return nil
        }
        return orderedFrameRanges[offset]
    }

    var hasValidClipEditTopology: Bool {
        guard phase != .cancelled, let topology = clipEditTopology else { return true }
        let count = topology.subtitles.count
        guard replacesAllFrameRanges, orderedFrameRangeTopologyID == topology.id,
              orderedFrameRangeSegmentIDs == topology.snapshot.segments.map(\.id),
              orderedFrameRangeSegmentIDs == topology.subtitles.map(\.id),
              Set(orderedFrameRangeSegmentIDs).count == count,
              Set(topology.sourceSubtitleIDBySegmentID.keys) == Set(orderedFrameRangeSegmentIDs),
              orderedFrameRanges.count == count,
              presentationOrderRowOffsets.count == count,
              Set(presentationOrderRowOffsets) == Set(0..<count),
              presentationPrefixMaximumEndFrames.count == count else { return false }
        var previousStart = -1
        var maximumEnd = 0
        for (index, rowOffset) in presentationOrderRowOffsets.enumerated() {
            let range = orderedFrameRanges[rowOffset]
            guard range.startFrame >= previousStart, range.startFrame >= 0,
                  range.endFrame > range.startFrame,
                  range.endFrame <= topology.snapshot.totalFrames else { return false }
            previousStart = range.startFrame
            maximumEnd = max(maximumEnd, range.endFrame)
            guard presentationPrefixMaximumEndFrames[index] == maximumEnd else { return false }
        }
        return clipEditFrameMap == nil || clipEditFrameMap?.totalFrames == topology.snapshot.totalFrames
    }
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
    /// Retained surfaces that render the same lane declare one exclusive role.
    /// A newly mounted generation replaces the older surface synchronously.
    var subtitlePresentationExclusiveRole: String? { get }
    var subtitlePresentationTransitionGeneration: UInt64 { get }

    func setSubtitlePresentationActive(_ isActive: Bool)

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

    var subtitlePresentationExclusiveRole: String? { nil }
    var subtitlePresentationTransitionGeneration: UInt64 { 0 }

    func setSubtitlePresentationActive(_ isActive: Bool) {}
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
        let exclusiveRole: String?
        let transitionGeneration: UInt64

        init(_ value: any SubtitleTimelineCommittedPresentationConsumer) {
            self.value = value
            exclusiveRole = value.subtitlePresentationExclusiveRole
            transitionGeneration =
                value.subtitlePresentationTransitionGeneration
        }
    }

    private var consumers: [ObjectIdentifier: WeakConsumer] = [:]
    private var consumerRegistryGeneration: UInt64 = 0
    private var liveGeneration: UInt64 = 0
    private var latestActiveLivePacket:
        SubtitleTimelineLivePresentationPacket?
    private var wholeMoveDiagnosticPacketCount = 0
    private var lastWholeMoveDiagnosticReplacementIDs: Set<UUID> = []
    private var lastWholeMoveDiagnosticConsumerRegistryGeneration: UInt64 = 0
    private var lastWholeMoveDiagnosticCheapAnomaly = false
    private(set) var latestCommittedPresentation:
        LatestCommittedPresentation?

    var mountedConsumerCount: Int {
        removeReleasedConsumers()
        return consumers.count
    }

    func register(_ consumer: any SubtitleTimelineCommittedPresentationConsumer) {
        removeReleasedConsumers()
        let identifier = ObjectIdentifier(consumer)
        let incoming = WeakConsumer(consumer)
        if let exclusiveRole = incoming.exclusiveRole {
            let sameRoleConsumers = consumers.filter {
                $0.value.exclusiveRole == exclusiveRole
            }
            if sameRoleConsumers.contains(where: {
                $0.value.transitionGeneration > incoming.transitionGeneration
            }) {
                consumer.setSubtitlePresentationActive(false)
                AutomationLogger.shared.log(
                    "subtitle_live_presentation_consumer_registered",
                    fields: [
                        "consumer_id": .string(
                            consumer.subtitlePresentationConsumerDiagnosticID
                        ),
                        "consumer_role": .string(
                            consumer.subtitlePresentationConsumerDiagnosticRole
                        ),
                        "exclusive_role": .string(exclusiveRole),
                        "transition_generation": .string(
                            String(incoming.transitionGeneration)
                        ),
                        "mounted_consumer_count": .int(consumers.count),
                        "status": .string("rejected_stale_generation")
                    ]
                )
                return
            }
            for (existingID, existing) in sameRoleConsumers {
                existing.value?.setSubtitlePresentationActive(false)
                consumers.removeValue(forKey: existingID)
            }
        }
        consumer.setSubtitlePresentationActive(true)
        consumers[identifier] = incoming
        consumerRegistryGeneration &+= 1
        let replayReceipt = latestActiveLivePacket.map {
            consumer.applyLiveSubtitlePresentation($0)
        }
        AutomationLogger.shared.log(
            "subtitle_live_presentation_consumer_registered",
            fields: [
                "consumer_id": .string(
                    consumer.subtitlePresentationConsumerDiagnosticID
                ),
                "consumer_role": .string(
                    consumer.subtitlePresentationConsumerDiagnosticRole
                ),
                "exclusive_role": .string(incoming.exclusiveRole ?? ""),
                "transition_generation": .string(
                    String(incoming.transitionGeneration)
                ),
                "replayed_live_generation": .string(
                    replayReceipt.map { String($0.generation) } ?? ""
                ),
                "mounted_consumer_count": .int(consumers.count),
                "status": .string("registered")
            ]
        )
    }

    func unregister(_ consumer: any SubtitleTimelineCommittedPresentationConsumer) {
        if consumers.removeValue(forKey: ObjectIdentifier(consumer)) != nil {
            consumerRegistryGeneration &+= 1
        }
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
        let segmentIDs = packet.snapshot.segments.map(\.id)
        guard Set(segmentIDs).count == segmentIDs.count else {
            return PublishSummary(
                liveGeneration: nil,
                consumerCount: liveConsumers.count,
                appliedConsumerCount: 0,
                maximumConsumerMilliseconds: 0,
                elapsedMilliseconds: max(
                    0,
                    ProcessInfo.processInfo.systemUptime - startedAt
                ) * 1_000
            )
        }
        latestActiveLivePacket = nil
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
        activeBoundaryEdge: SubtitleTimelineLiveBoundaryEdge? = nil,
        replacesAllFrameRanges: Bool = false,
        orderedFrameRangeTopologyID: UUID? = nil,
        orderedFrameRangeSegmentIDs: [UUID] = [],
        orderedFrameRanges: [SubtitleBoundaryFrameRange] = [],
        presentationOrderRowOffsets: [Int] = [],
        presentationPrefixMaximumEndFrames: [Int] = [],
        presentationSubtitleFrameRuns: [ClosedRange<Int>] = [],
        frameRanges: [UUID: SubtitleBoundaryFrameRange],
        sourceGhostFrameRanges: [UUID: SubtitleBoundaryFrameRange] = [:],
        overwriteBoundaryFrames: [Int] = [],
        selectedSegmentID: UUID? = nil,
        movingSegmentID: UUID? = nil,
        mergePreviewSegmentIDs: Set<UUID> = [],
        sharpSegmentIDs: Set<UUID> = [],
        dimmedSegmentIDs: Set<UUID> = [],
        wholeSegmentMoveReplacementSegmentIDs: Set<UUID> = [],
        clipEditTopology: SubtitleTimelineClipEditTopology? = nil,
        clipEditFrameMap: TimelineClipEditFrameMap? = nil
    ) -> PublishSummary {
        let startedAt = ProcessInfo.processInfo.systemUptime
        liveGeneration = liveGeneration == UInt64.max
            ? 1
            : liveGeneration + 1
        let packet = SubtitleTimelineLivePresentationPacket(
            generation: liveGeneration,
            phase: phase,
            visualKind: visualKind,
            activeBoundaryEdge: activeBoundaryEdge,
            replacesAllFrameRanges: replacesAllFrameRanges,
            orderedFrameRangeTopologyID: orderedFrameRangeTopologyID,
            orderedFrameRangeSegmentIDs: orderedFrameRangeSegmentIDs,
            orderedFrameRanges: orderedFrameRanges,
            presentationOrderRowOffsets: presentationOrderRowOffsets,
            presentationPrefixMaximumEndFrames:
                presentationPrefixMaximumEndFrames,
            presentationSubtitleFrameRuns: presentationSubtitleFrameRuns,
            frameRanges: frameRanges,
            sourceGhostFrameRanges: sourceGhostFrameRanges,
            overwriteBoundaryFrames: overwriteBoundaryFrames,
            selectedSegmentID: selectedSegmentID,
            movingSegmentID: visualKind.isWholeSegmentMove
                ? movingSegmentID
                : nil,
            mergePreviewSegmentIDs: mergePreviewSegmentIDs,
            sharpSegmentIDs: sharpSegmentIDs,
            dimmedSegmentIDs: dimmedSegmentIDs,
            wholeSegmentMoveReplacementSegmentIDs:
                wholeSegmentMoveReplacementSegmentIDs,
            createdUptime: startedAt,
            clipEditTopology: clipEditTopology,
            clipEditFrameMap: clipEditFrameMap
        )
        removeReleasedConsumers()
        let liveConsumers = consumers.compactMap { _, weakConsumer in
            weakConsumer.value
        }
        let previousMap = latestActiveLivePacket?.clipEditFrameMap
        let mapDomainMatches = previousMap == nil || packet.clipEditFrameMap == nil
            || (previousMap?.sourceWaveformID == packet.clipEditFrameMap?.sourceWaveformID
                && previousMap?.sourceWaveformRevision == packet.clipEditFrameMap?.sourceWaveformRevision
                && previousMap?.sourceTotalFrames == packet.clipEditFrameMap?.sourceTotalFrames)
        guard packet.hasValidClipEditTopology, mapDomainMatches else {
            return PublishSummary(liveGeneration: liveGeneration,
                consumerCount: liveConsumers.count, appliedConsumerCount: 0,
                maximumConsumerMilliseconds: 0,
                elapsedMilliseconds: (ProcessInfo.processInfo.systemUptime - startedAt) * 1_000)
        }
        latestActiveLivePacket = packet.phase == .cancelled ? nil : packet
        var appliedConsumerCount = 0
        var maximumConsumerMilliseconds = 0.0
        var receipts: [SubtitleTimelineLivePresentationReceipt] = []
        receipts.reserveCapacity(liveConsumers.count)

        for consumer in liveConsumers {
            let receipt = consumer.applyLiveSubtitlePresentation(packet)
            if receipt.applied {
                appliedConsumerCount += 1
            }
            maximumConsumerMilliseconds = max(
                maximumConsumerMilliseconds,
                receipt.elapsedMilliseconds
            )
            receipts.append(receipt)
        }

        let preDiagnosticSummary = PublishSummary(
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
            receipts: receipts,
            summary: preDiagnosticSummary
        )
        // The public budget result includes the bounded audit work too.  The
        // old timestamp stopped before diagnostics, so a frame could be logged
        // as passing even though its actual main-actor callback exceeded the
        // 4.167-ms contract.
        return PublishSummary(
            liveGeneration: packet.generation,
            consumerCount: liveConsumers.count,
            appliedConsumerCount: appliedConsumerCount,
            maximumConsumerMilliseconds: maximumConsumerMilliseconds,
            elapsedMilliseconds: max(
                0,
                ProcessInfo.processInfo.systemUptime - startedAt
            ) * 1_000
        )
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
        let previousCount = consumers.count
        consumers = consumers.filter { $0.value.value != nil }
        if consumers.count != previousCount {
            consumerRegistryGeneration &+= 1
        }
    }

    private func recordWholeSegmentMoveFanoutIfNeeded(
        packet: SubtitleTimelineLivePresentationPacket,
        consumers: [any SubtitleTimelineCommittedPresentationConsumer],
        receipts: [SubtitleTimelineLivePresentationReceipt],
        summary: PublishSummary
    ) {
        guard packet.visualKind.isWholeSegmentMove else {
            if packet.phase != .changed {
                wholeMoveDiagnosticPacketCount = 0
                lastWholeMoveDiagnosticReplacementIDs = []
                lastWholeMoveDiagnosticConsumerRegistryGeneration =
                    consumerRegistryGeneration
                lastWholeMoveDiagnosticCheapAnomaly = false
            }
            return
        }

        wholeMoveDiagnosticPacketCount += 1
        let replacementIDsChanged =
            packet.wholeSegmentMoveReplacementSegmentIDs
                != lastWholeMoveDiagnosticReplacementIDs
        let consumerSetChanged = consumerRegistryGeneration
            != lastWholeMoveDiagnosticConsumerRegistryGeneration
        let selectedMissingReplacement = packet.selectedSegmentID.map {
            !packet.wholeSegmentMoveReplacementSegmentIDs.contains($0)
        } ?? false
        let overBudget = summary.elapsedMilliseconds
            > InteractionFrameBudgetPolicy.budgetMilliseconds()
        let cheapAnomaly = summary.consumerCount == 0
            || !summary.allMountedConsumersApplied
            || selectedMissingReplacement
            || !packet.sourceGhostFrameRanges.isEmpty
            || packet.wholeSegmentMoveReplacementSegmentIDs.isEmpty
            || overBudget
        let cheapAnomalyChanged =
            cheapAnomaly != lastWholeMoveDiagnosticCheapAnomaly
        let isPeriodicSample = wholeMoveDiagnosticPacketCount == 1
            || wholeMoveDiagnosticPacketCount.isMultiple(of: 32)
        let shouldRecord = replacementIDsChanged
                || consumerSetChanged
                || isPeriodicSample
                || cheapAnomalyChanged
                || packet.phase != .changed
        lastWholeMoveDiagnosticCheapAnomaly = cheapAnomaly
        guard shouldRecord else {
            return
        }
        let diagnosticStartedAt = ProcessInfo.processInfo.systemUptime
        let missingReplacementIDs = Set(packet.frameRanges.keys)
            .subtracting(packet.wholeSegmentMoveReplacementSegmentIDs)
        let detailedHasAnomaly = cheapAnomaly
            || !missingReplacementIDs.isEmpty
        let consumerIDs = consumers.map(
            \.subtitlePresentationConsumerDiagnosticID
        )
        let receiptDiagnostics = zip(consumers, receipts).map {
            consumer, receipt in
            [
                consumer.subtitlePresentationConsumerDiagnosticID,
                consumer.subtitlePresentationConsumerDiagnosticRole,
                receipt.applied ? "applied" : "rejected",
                String(format: "%.3f", receipt.elapsedMilliseconds),
                String(receipt.visibleNodeCount)
            ].joined(separator: "|")
        }
        lastWholeMoveDiagnosticReplacementIDs =
            packet.wholeSegmentMoveReplacementSegmentIDs
        lastWholeMoveDiagnosticConsumerRegistryGeneration =
            consumerRegistryGeneration
        let diagnosticPrepareElapsedMilliseconds = max(
            0,
            ProcessInfo.processInfo.systemUptime - diagnosticStartedAt
        ) * 1_000

        AutomationLogger.shared.log(
            detailedHasAnomaly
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
                "moving_segment_id": .string(
                    packet.movingSegmentID?.uuidString ?? ""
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
                "pre_diagnostic_fanout_elapsed_ms": .double(
                    summary.elapsedMilliseconds
                ),
                "diagnostic_prepare_elapsed_ms": .double(
                    diagnosticPrepareElapsedMilliseconds
                ),
                "frame_budget_ms": .double(
                    InteractionFrameBudgetPolicy.budgetMilliseconds()
                ),
                "status": .string(
                    detailedHasAnomaly ? "anomaly" : "sampled"
                )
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
