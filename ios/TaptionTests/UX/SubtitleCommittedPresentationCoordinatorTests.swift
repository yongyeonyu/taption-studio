import Foundation
import Testing

@testable import Taption

@MainActor
struct SubtitleCommittedPresentationCoordinatorTests {
    private final class ProbeConsumer:
        SubtitleTimelineCommittedPresentationConsumer {
        var setterHasReturned = false
        private(set) var appliedBeforeSetterReturn = true
        private(set) var packets: [
            SubtitleTimelineCommittedPresentationPacket
        ] = []
        private(set) var livePackets: [
            SubtitleTimelineLivePresentationPacket
        ] = []

        func applyCommittedSubtitlePresentation(
            _ packet: SubtitleTimelineCommittedPresentationPacket
        ) -> SubtitleTimelineCommittedPresentationReceipt {
            appliedBeforeSetterReturn =
                appliedBeforeSetterReturn && !setterHasReturned
            packets.append(packet)
            return SubtitleTimelineCommittedPresentationReceipt(
                applied: true,
                revision: packet.revision,
                elapsedMilliseconds: 0.01,
                visibleNodeCount: packet.snapshot.segments.count
            )
        }

        func applyLiveSubtitlePresentation(
            _ packet: SubtitleTimelineLivePresentationPacket
        ) -> SubtitleTimelineLivePresentationReceipt {
            appliedBeforeSetterReturn =
                appliedBeforeSetterReturn && !setterHasReturned
            livePackets.append(packet)
            return SubtitleTimelineLivePresentationReceipt(
                applied: true,
                generation: packet.generation,
                elapsedMilliseconds: 0.01,
                visibleNodeCount: packet.frameRanges.count
            )
        }
    }

    private final class ExclusiveProbeConsumer:
        SubtitleTimelineCommittedPresentationConsumer {
        let subtitlePresentationTransitionGeneration: UInt64
        var subtitlePresentationExclusiveRole: String? {
            "subtitle_segment_surface"
        }
        private(set) var isActive = true
        private(set) var activeTransitions: [Bool] = []
        private(set) var committedPackets: [
            SubtitleTimelineCommittedPresentationPacket
        ] = []
        private(set) var livePackets: [
            SubtitleTimelineLivePresentationPacket
        ] = []

        init(generation: UInt64) {
            subtitlePresentationTransitionGeneration = generation
        }

        func setSubtitlePresentationActive(_ isActive: Bool) {
            self.isActive = isActive
            activeTransitions.append(isActive)
        }

        func applyCommittedSubtitlePresentation(
            _ packet: SubtitleTimelineCommittedPresentationPacket
        ) -> SubtitleTimelineCommittedPresentationReceipt {
            committedPackets.append(packet)
            return .init(
                applied: true,
                revision: packet.revision,
                elapsedMilliseconds: 0.01,
                visibleNodeCount: packet.snapshot.segments.count
            )
        }

        func applyLiveSubtitlePresentation(
            _ packet: SubtitleTimelineLivePresentationPacket
        ) -> SubtitleTimelineLivePresentationReceipt {
            livePackets.append(packet)
            return .init(
                applied: true,
                generation: packet.generation,
                elapsedMilliseconds: 0.01,
                visibleNodeCount: packet.frameRanges.count
            )
        }
    }

    private final class DuplicateRejectingProbeConsumer:
        SubtitleTimelineCommittedPresentationConsumer {
        private(set) var committedPackets: [
            SubtitleTimelineCommittedPresentationPacket
        ] = []
        private(set) var livePackets: [
            SubtitleTimelineLivePresentationPacket
        ] = []

        func applyCommittedSubtitlePresentation(
            _ packet: SubtitleTimelineCommittedPresentationPacket
        ) -> SubtitleTimelineCommittedPresentationReceipt {
            committedPackets.append(packet)
            let segmentIDs = packet.snapshot.segments.map(\.id)
            return .init(
                applied: Set(segmentIDs).count == segmentIDs.count,
                revision: packet.revision,
                elapsedMilliseconds: 0.01,
                visibleNodeCount: packet.snapshot.segments.count
            )
        }

        func applyLiveSubtitlePresentation(
            _ packet: SubtitleTimelineLivePresentationPacket
        ) -> SubtitleTimelineLivePresentationReceipt {
            livePackets.append(packet)
            return .init(
                applied: true,
                generation: packet.generation,
                elapsedMilliseconds: 0.01,
                visibleNodeCount: packet.frameRanges.count
            )
        }
    }

    @Test func coordinatorPublishesEveryMountedConsumerInline() {
        let coordinator = SubtitleTimelineCommittedPresentationCoordinator()
        let first = ProbeConsumer()
        let second = ProbeConsumer()
        coordinator.register(first)
        coordinator.register(second)
        let segmentID = UUID()
        let packet = SubtitleTimelineCommittedPresentationPacket(
            revision: 7,
            mutationID: "subtitle-r7",
            mutationKind: "timing_only",
            selectedSegmentID: segmentID,
            createdUptime: ProcessInfo.processInfo.systemUptime,
            snapshot: TimelineSnapshot(
                documentVersion: 7,
                totalFrames: 300,
                fps: 30,
                segments: [
                    .init(
                        id: segmentID,
                        startFrame: 30,
                        endFrame: 90,
                        isGap: false,
                        text: "Immediate"
                    )
                ],
                clips: []
            )
        )

        let summary = coordinator.publish(packet)

        #expect(summary.consumerCount == 2)
        #expect(summary.appliedConsumerCount == 2)
        #expect(summary.allMountedConsumersApplied)
        #expect(first.packets.map(\.revision) == [7])
        #expect(second.packets.map(\.revision) == [7])
        #expect(coordinator.latestCommittedPresentation?.revision == 7)
        #expect(
            coordinator.latestCommittedPresentation?.mutationID
                == "subtitle-r7"
        )
        #expect(
            coordinator.latestCommittedPresentation?.selectedSegmentID
                == segmentID
        )
        #expect(
            coordinator.latestCommittedPresentation?.frameRange(
                for: segmentID
            ) == SubtitleBoundaryFrameRange(startFrame: 30, endFrame: 90)
        )
        #expect(
            coordinator.latestCommittedPresentation?
                .allMountedConsumersApplied == true
        )
    }

    @Test func duplicateIDPacketCannotReplaceCanonicalRestoreSnapshot() throws {
        let coordinator = SubtitleTimelineCommittedPresentationCoordinator()
        let consumer = DuplicateRejectingProbeConsumer()
        coordinator.register(consumer)
        let segmentID = UUID()
        _ = coordinator.publish(
            SubtitleTimelineCommittedPresentationPacket(
                revision: 10,
                mutationID: "valid-r10",
                mutationKind: "timing_only",
                selectedSegmentID: segmentID,
                createdUptime: ProcessInfo.processInfo.systemUptime,
                snapshot: TimelineSnapshot(
                    documentVersion: 10,
                    totalFrames: 300,
                    fps: 30,
                    segments: [
                        .init(
                            id: segmentID,
                            startFrame: 30,
                            endFrame: 90,
                            isGap: false,
                            text: "Valid"
                        )
                    ],
                    clips: []
                )
            )
        )
        let activeLive = coordinator.publishLive(
            phase: .changed,
            visualKind: .segmentMove,
            frameRanges: [
                segmentID: .init(startFrame: 36, endFrame: 96)
            ],
            selectedSegmentID: segmentID,
            wholeSegmentMoveReplacementSegmentIDs: [segmentID]
        )

        let rejected = coordinator.publish(
            SubtitleTimelineCommittedPresentationPacket(
                revision: 11,
                mutationID: "duplicate-r11",
                mutationKind: "timing_only",
                selectedSegmentID: segmentID,
                createdUptime: ProcessInfo.processInfo.systemUptime,
                snapshot: TimelineSnapshot(
                    documentVersion: 11,
                    totalFrames: 300,
                    fps: 30,
                    segments: [
                        .init(
                            id: segmentID,
                            startFrame: 120,
                            endFrame: 150,
                            isGap: false,
                            text: "Duplicate A"
                        ),
                        .init(
                            id: segmentID,
                            startFrame: 180,
                            endFrame: 210,
                            isGap: false,
                            text: "Duplicate B"
                        )
                    ],
                    clips: []
                )
            )
        )

        #expect(rejected.consumerCount == 1)
        #expect(rejected.appliedConsumerCount == 0)
        #expect(consumer.committedPackets.map(\.revision) == [10])
        #expect(coordinator.latestCommittedPresentation?.revision == 10)
        #expect(coordinator.latestCommittedPresentation?.mutationID == "valid-r10")

        let replayConsumer = DuplicateRejectingProbeConsumer()
        coordinator.register(replayConsumer)
        #expect(replayConsumer.livePackets.map(\.generation) == [activeLive.liveGeneration])
        #expect(
            replayConsumer.livePackets.first?.frameRanges[segmentID]
                == SubtitleBoundaryFrameRange(startFrame: 36, endFrame: 96)
        )

        _ = coordinator.publishCanonicalRestore(
            segmentIDs: [segmentID],
            selectedSegmentID: segmentID
        )
        let restore = try #require(consumer.livePackets.last)
        #expect(
            restore.frameRanges[segmentID]
                == SubtitleBoundaryFrameRange(startFrame: 30, endFrame: 90)
        )
    }

    @Test func newerExclusiveHostReplacesOldAndReplaysActiveMoveInline() {
        let coordinator = SubtitleTimelineCommittedPresentationCoordinator()
        let oldHost = ExclusiveProbeConsumer(generation: 10)
        let newHost = ExclusiveProbeConsumer(generation: 11)
        let segmentID = UUID()
        coordinator.register(oldHost)

        let initial = coordinator.publishLive(
            phase: .changed,
            visualKind: .segmentReorder,
            frameRanges: [
                segmentID: .init(startFrame: 40, endFrame: 80)
            ],
            selectedSegmentID: segmentID,
            wholeSegmentMoveReplacementSegmentIDs: [segmentID]
        )
        #expect(initial.consumerCount == 1)
        #expect(oldHost.livePackets.count == 1)

        coordinator.register(newHost)

        #expect(!oldHost.isActive)
        #expect(newHost.isActive)
        #expect(coordinator.mountedConsumerCount == 1)
        #expect(newHost.livePackets.count == 1)
        #expect(newHost.livePackets[0].generation == initial.liveGeneration)
        #expect(
            newHost.livePackets[0]
                .wholeSegmentMoveReplacementSegmentIDs == [segmentID]
        )

        _ = coordinator.publishLive(
            phase: .changed,
            visualKind: .segmentReorder,
            frameRanges: [
                segmentID: .init(startFrame: 50, endFrame: 90)
            ],
            selectedSegmentID: segmentID,
            wholeSegmentMoveReplacementSegmentIDs: [segmentID]
        )
        #expect(oldHost.livePackets.count == 1)
        #expect(newHost.livePackets.count == 2)
    }

    @Test func staleExclusiveHostCannotReplaceNewerGeneration() {
        let coordinator = SubtitleTimelineCommittedPresentationCoordinator()
        let currentHost = ExclusiveProbeConsumer(generation: 20)
        let staleHost = ExclusiveProbeConsumer(generation: 19)
        coordinator.register(currentHost)

        coordinator.register(staleHost)

        #expect(currentHost.isActive)
        #expect(!staleHost.isActive)
        #expect(coordinator.mountedConsumerCount == 1)
        let summary = coordinator.publishLive(
            phase: .changed,
            frameRanges: [:]
        )
        #expect(summary.consumerCount == 1)
        #expect(currentHost.livePackets.count == 1)
        #expect(staleHost.livePackets.isEmpty)
    }

    @Test func cancelledLivePacketIsNotReplayedToReplacementHost() {
        let coordinator = SubtitleTimelineCommittedPresentationCoordinator()
        let firstHost = ExclusiveProbeConsumer(generation: 30)
        let replacementHost = ExclusiveProbeConsumer(generation: 31)
        coordinator.register(firstHost)
        _ = coordinator.publishLive(
            phase: .changed,
            visualKind: .segmentMove,
            frameRanges: [:]
        )
        _ = coordinator.publishLive(
            phase: .cancelled,
            frameRanges: [:]
        )

        coordinator.register(replacementHost)

        #expect(replacementHost.livePackets.isEmpty)
        #expect(coordinator.mountedConsumerCount == 1)
    }

    @Test func modelRetimeMoveAndDeleteReachPresentationBeforeSetterReturns() {
        let model = ContentViewModel(
            previewMode: true,
            automationLogger: { _, _ in }
        )
        let consumer = ProbeConsumer()
        model.committedSubtitlePresentationCoordinator.register(consumer)
        let original = model.subtitles
        let targetID = original[0].id

        var retimed = original
        retimed[0] = original[0].updatingTiming(
            start: original[0].start,
            end: original[0].end + 0.5
        )
        consumer.setterHasReturned = false
        model.subtitles = retimed
        consumer.setterHasReturned = true
        let retimePacket = try? #require(consumer.packets.last)
        #expect(retimePacket?.revision == model.subtitleSourceRevision)
        #expect(
            retimePacket?.snapshot.segments.first(where: { $0.id == targetID })?
                .endFrame
                == FrameClockSync.frame(
                    for: retimed[0].end,
                    fps: model.canvasVideoState.normalizedFPS,
                    mode: .ceil
                )
        )

        var moved = retimed
        moved[0] = retimed[0].updatingTiming(
            start: retimed[0].start + 1,
            end: retimed[0].end + 1
        )
        consumer.setterHasReturned = false
        model.subtitles = moved
        consumer.setterHasReturned = true
        let movePacket = try? #require(consumer.packets.last)
        #expect(movePacket?.revision == model.subtitleSourceRevision)
        #expect(
            movePacket?.snapshot.segments.first(where: { $0.id == targetID })?
                .startFrame
                == FrameClockSync.frame(
                    for: moved[0].start,
                    fps: model.canvasVideoState.normalizedFPS,
                    mode: .floor
                )
        )

        consumer.setterHasReturned = false
        model.subtitles = Array(moved.dropFirst())
        consumer.setterHasReturned = true
        let deletePacket = try? #require(consumer.packets.last)
        #expect(deletePacket?.revision == model.subtitleSourceRevision)
        #expect(
            deletePacket?.snapshot.segments.contains(where: { $0.id == targetID })
                == false
        )
        #expect(consumer.appliedBeforeSetterReturn)
    }

    @Test func livePreviewPublishesEveryMountedSurfaceInline() {
        let coordinator = SubtitleTimelineCommittedPresentationCoordinator()
        let consumer = ProbeConsumer()
        coordinator.register(consumer)
        let segmentID = UUID()
        let selectedSegmentID = UUID()

        let summary = coordinator.publishLive(
            phase: .changed,
            visualKind: .segmentMove,
            frameRanges: [
                segmentID: SubtitleBoundaryFrameRange(
                    startFrame: 20,
                    endFrame: 80
                )
            ],
            selectedSegmentID: selectedSegmentID,
            movingSegmentID: segmentID,
            mergePreviewSegmentIDs: [segmentID]
        )

        #expect(summary.allMountedConsumersApplied)
        #expect(consumer.livePackets.count == 1)
        #expect(consumer.livePackets[0].frameRanges[segmentID]?.endFrame == 80)
        #expect(consumer.livePackets[0].visualKind == .segmentMove)
        #expect(consumer.livePackets[0].selectedSegmentID == selectedSegmentID)
        #expect(consumer.livePackets[0].movingSegmentID == segmentID)
        #expect(consumer.livePackets[0].mergePreviewSegmentIDs == [segmentID])
    }

    @Test func wholeMoveNeverFallsBackFromMissingMovingIdentityToSelection() {
        let coordinator = SubtitleTimelineCommittedPresentationCoordinator()
        let consumer = ProbeConsumer()
        coordinator.register(consumer)

        _ = coordinator.publishLive(
            phase: .changed,
            visualKind: .segmentMove,
            frameRanges: [:],
            selectedSegmentID: UUID()
        )

        #expect(consumer.livePackets.last?.movingSegmentID == nil)
    }

    @Test func cancelledProposalPublishesNewestCanonicalRangesInline() throws {
        let coordinator = SubtitleTimelineCommittedPresentationCoordinator()
        let consumer = ProbeConsumer()
        coordinator.register(consumer)
        let selectedID = UUID()
        let neighbourID = UUID()
        _ = coordinator.publish(
            SubtitleTimelineCommittedPresentationPacket(
                revision: 41,
                mutationID: "canonical-before-overwrite",
                mutationKind: "timing_only",
                selectedSegmentID: selectedID,
                createdUptime: ProcessInfo.processInfo.systemUptime,
                snapshot: TimelineSnapshot(
                    documentVersion: 41,
                    totalFrames: 300,
                    fps: 30,
                    segments: [
                        .init(
                            id: selectedID,
                            startFrame: 30,
                            endFrame: 90,
                            isGap: false,
                            text: "Selected"
                        ),
                        .init(
                            id: neighbourID,
                            startFrame: 90,
                            endFrame: 150,
                            isGap: false,
                            text: "Neighbour"
                        )
                    ],
                    clips: []
                )
            )
        )

        let summary = coordinator.publishCanonicalRestore(
            segmentIDs: [selectedID, neighbourID],
            selectedSegmentID: selectedID
        )

        let packet = try #require(consumer.livePackets.last)
        #expect(summary.allMountedConsumersApplied)
        #expect(packet.phase == .cancelled)
        #expect(packet.selectedSegmentID == selectedID)
        #expect(packet.frameRanges[selectedID] ==
            SubtitleBoundaryFrameRange(startFrame: 30, endFrame: 90))
        #expect(packet.frameRanges[neighbourID] ==
            SubtitleBoundaryFrameRange(startFrame: 90, endFrame: 150))
        #expect(packet.sourceGhostFrameRanges.isEmpty)
        #expect(packet.overwriteBoundaryFrames.isEmpty)
    }
}
