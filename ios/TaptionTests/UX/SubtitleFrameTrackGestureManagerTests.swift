import CoreGraphics
import Testing
@testable import Taption

@MainActor
struct SubtitleFrameTrackGestureManagerTests {
    @Test func interruptedBoundaryTrimIsCancelledByItsOwnHandleOnly() {
        var cancelCount = 0
        var finishedCount = 0
        let manager = SubtitleFrameTrackGestureManager()
        manager.callbacks = Self.callbacks(
            onFinishSubtitleBoundaryDrag: { _, _, _, _ in finishedCount += 1 },
            onCancelSubtitleBoundaryDrag: { cancelCount += 1 }
        )
        let current = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "Current")
        let next = SubtitleSegment(index: 2, start: 2.0, end: 3.0, text: "Next")
        let videoState = VideoPresentationState(
            currentTime: 0,
            duration: 3,
            currentFrame: 0,
            totalFrames: 90,
            fps: 30,
            resolution: .zero,
            sourceName: "interrupted-trim.mp4"
        )

        manager.beginBoundaryDrag(
            segmentID: current.id,
            edge: .end,
            behavior: .singleEdge,
            subtitles: [current, next],
            videoState: videoState
        )
        manager.updateBoundaryDrag(
            segmentID: current.id,
            edge: .end,
            behavior: .singleEdge,
            targetFrame: 20,
            subtitles: [current, next],
            videoState: videoState,
            totalFrames: 90
        )
        #expect(manager.activeBoundaryDragKey != nil)
        #expect(manager.boundaryDragPreviewFrameRanges != nil)

        // Resets from the other edge or another segment own nothing here.
        manager.cancelInterruptedBoundaryDrag(segmentID: current.id, edge: .start)
        manager.cancelInterruptedBoundaryDrag(segmentID: next.id, edge: .end)
        #expect(manager.activeBoundaryDragKey != nil)
        #expect(cancelCount == 0)

        manager.cancelInterruptedBoundaryDrag(segmentID: current.id, edge: .end)
        #expect(manager.activeBoundaryDragKey == nil)
        #expect(manager.activeBoundaryDragFrame == nil)
        #expect(manager.boundaryDragPreviewFrameRanges == nil)
        #expect(cancelCount == 1)
        #expect(finishedCount == 0)

        manager.cancelInterruptedBoundaryDrag(segmentID: current.id, edge: .end)
        #expect(cancelCount == 1)
    }

    @Test func longPressMoveReachesFirstAndLastSubtitleSlotsPastOuterSilence() {
        let first = SubtitleSegment(index: 1, start: 1, end: 2, text: "First")
        let moving = SubtitleSegment(index: 2, start: 3, end: 4, text: "Moving")
        let last = SubtitleSegment(index: 3, start: 5, end: 6, text: "Last")
        let rows = [
            SubtitleTimelineRows.silenceSegment(
                startFrame: 0,
                endFrame: 30,
                fps: 30,
                index: 1
            ),
            first,
            SubtitleTimelineRows.silenceSegment(
                startFrame: 60,
                endFrame: 90,
                fps: 30,
                index: 3
            ),
            moving,
            SubtitleTimelineRows.silenceSegment(
                startFrame: 120,
                endFrame: 150,
                fps: 30,
                index: 5
            ),
            last,
            SubtitleTimelineRows.silenceSegment(
                startFrame: 180,
                endFrame: 300,
                fps: 30,
                index: 7
            ),
        ]
        let videoState = VideoPresentationState(
            currentTime: 3.5,
            duration: 10,
            currentFrame: 105,
            totalFrames: 300,
            fps: 30,
            resolution: .zero,
            sourceName: "outer-silence-slots.mp4"
        )

        func committedTarget(
            targetFrame: Int,
            translationX: CGFloat
        ) -> Int? {
            let manager = SubtitleFrameTrackGestureManager()
            var committedTarget: Int?
            manager.configureCallbacks(Self.callbacks(
                onFinishSubtitleSegmentMove: { _, frame in
                    committedTarget = frame
                }
            ))
            manager.beginSegmentLongPressMerge(
                segmentID: moving.id,
                subtitles: rows,
                videoState: videoState
            )
            _ = manager.updateSegmentLongPressMerge(
                segmentID: moving.id,
                translationX: translationX,
                targetFrame: targetFrame,
                subtitles: rows,
                videoState: videoState,
                totalFrames: 300
            )
            manager.finishSegmentLongPressMerge(
                segmentID: moving.id,
                translationX: translationX,
                targetFrame: targetFrame,
                subtitles: rows,
                videoState: videoState,
                totalFrames: 300
            )
            return committedTarget
        }

        #expect(committedTarget(targetFrame: 0, translationX: -240) == 30)
        #expect(committedTarget(targetFrame: 300, translationX: 240) == 180)
    }

    @Test func longPressMoveEntersUnevenTerminalSlotsAtCueMidpoints() {
        let first = SubtitleSegment(
            index: 1,
            start: 1,
            end: 5,
            text: "Long first"
        )
        let moving = SubtitleSegment(
            index: 2,
            start: 6,
            end: 7,
            text: "Short moving"
        )
        let last = SubtitleSegment(
            index: 3,
            start: 8,
            end: 14,
            text: "Long last"
        )
        let rows = [
            SubtitleTimelineRows.silenceSegment(
                startFrame: 0,
                endFrame: 30,
                fps: 30,
                index: 1
            ),
            first,
            moving,
            last,
            SubtitleTimelineRows.silenceSegment(
                startFrame: 420,
                endFrame: 600,
                fps: 30,
                index: 5
            ),
        ]
        let videoState = VideoPresentationState(
            currentTime: 6.5,
            duration: 20,
            currentFrame: 195,
            totalFrames: 600,
            fps: 30,
            resolution: .zero,
            sourceName: "uneven-terminal-slots.mp4"
        )

        func committedTarget(
            targetFrame: Int,
            translationX: CGFloat
        ) -> Int? {
            let manager = SubtitleFrameTrackGestureManager()
            var committedFrame: Int?
            manager.configureCallbacks(Self.callbacks(
                onFinishSubtitleSegmentMove: { _, frame in
                    committedFrame = frame
                }
            ))
            manager.beginSegmentLongPressMerge(
                segmentID: moving.id,
                subtitles: rows,
                videoState: videoState
            )
            _ = manager.updateSegmentLongPressMerge(
                segmentID: moving.id,
                translationX: translationX,
                targetFrame: targetFrame,
                subtitles: rows,
                videoState: videoState,
                totalFrames: 600,
                enableMagnetSnapping: false
            )
            manager.finishSegmentLongPressMerge(
                segmentID: moving.id,
                translationX: translationX,
                targetFrame: targetFrame,
                subtitles: rows,
                videoState: videoState,
                totalFrames: 600,
                enableMagnetSnapping: false
            )
            return committedFrame
        }

        // Moving-start crosses the first cue's midpoint (90) without needing
        // to reach its start (30); moving-end crosses the last cue's midpoint
        // (330) without needing to reach its end (420).
        #expect(committedTarget(targetFrame: 89, translationX: -120) == 30)
        #expect(committedTarget(targetFrame: 301, translationX: 120) == 420)
    }

    @Test func pinnedWholeMoveReleaseUsesCanonicalCommittedSubtitleStart() {
        let manager = SubtitleFrameTrackGestureManager()
        let moving = SubtitleSegment(index: 1, start: 0, end: 1, text: "Moving")
        let next = SubtitleSegment(index: 2, start: 1, end: 2, text: "Next")
        let tail = SubtitleSegment(index: 3, start: 2, end: 3, text: "Tail")
        let subtitles = [moving, next, tail]
        let videoState = VideoPresentationState(
            currentTime: 0,
            duration: 5,
            currentFrame: 15,
            totalFrames: 150,
            fps: 30,
            resolution: .zero,
            sourceName: "move-release.mp4"
        )
        let canonicalCommittedStart = 18
        var proposedStart: Int?
        var scrubRequests: [(frame: Int, isFinal: Bool)] = []
        manager.configureCallbacks(Self.callbacks(
            onFinishSubtitleSegmentMove: { _, frame in
                proposedStart = frame
            },
            committedSubtitleStartFrame: { _, _ in
                canonicalCommittedStart
            },
            onScrubToFrame: { frame, isFinal in
                scrubRequests.append((frame, isFinal))
            },
            onCommitSubtitleMoveToFrame: { frame in
                scrubRequests.append((frame, true))
            }
        ))

        manager.beginSegmentLongPressMerge(
            segmentID: moving.id,
            subtitles: subtitles,
            videoState: videoState,
            pinsMidpointToPlayhead: true
        )
        _ = manager.updateSegmentMove(
            segmentID: moving.id,
            targetStartFrame: 31,
            subtitles: subtitles,
            videoState: videoState,
            totalFrames: 150
        )
        manager.finishSegmentMove(
            segmentID: moving.id,
            targetStartFrame: 31,
            subtitles: subtitles,
            videoState: videoState,
            totalFrames: 150
        )

        #expect(proposedStart == 30)
        #expect(scrubRequests.last?.frame == canonicalCommittedStart)
        #expect(scrubRequests.last?.isFinal == true)
    }

    @Test func pinnedWholeMoveReleaseUsesDedicatedExactCommitRoute() {
        let moving = SubtitleSegment(
            index: 1,
            start: 1,
            end: 2,
            text: "Moving"
        )
        let trailing = SubtitleSegment(
            index: 2,
            start: 3,
            end: 4,
            text: "Trailing"
        )
        let videoState = VideoPresentationState(
            currentTime: 1.5,
            duration: 6,
            currentFrame: 45,
            totalFrames: 180,
            fps: 30,
            resolution: .zero,
            sourceName: "exact-commit-route.mp4"
        )
        let manager = SubtitleFrameTrackGestureManager()
        var previewRequests: [(Int, Bool)] = []
        var exactCommitFrames: [Int] = []
        manager.configureCallbacks(Self.callbacks(
            committedSubtitleStartFrame: { _, _ in 90 },
            onScrubToFrame: { previewRequests.append(($0, $1)) },
            onCommitSubtitleMoveToFrame: {
                exactCommitFrames.append($0)
            }
        ))

        manager.beginSegmentLongPressMerge(
            segmentID: moving.id,
            subtitles: [moving, trailing],
            videoState: videoState
        )
        _ = manager.updateSegmentMove(
            segmentID: moving.id,
            targetStartFrame: 91,
            subtitles: [moving, trailing],
            videoState: videoState,
            totalFrames: 180,
            enableMagnetSnapping: false
        )
        manager.finishSegmentMove(
            segmentID: moving.id,
            targetStartFrame: 91,
            subtitles: [moving, trailing],
            videoState: videoState,
            totalFrames: 180,
            enableMagnetSnapping: false
        )

        #expect(exactCommitFrames == [90])
        #expect(previewRequests.last?.1 == false)
    }

    @Test func pinnedWholeMoveFailedCommitRestoresOriginalPlayhead() {
        let manager = SubtitleFrameTrackGestureManager()
        let moving = SubtitleSegment(index: 1, start: 0, end: 1, text: "Moving")
        let next = SubtitleSegment(index: 2, start: 1, end: 2, text: "Next")
        let subtitles = [moving, next]
        let videoState = VideoPresentationState(
            currentTime: 2.0 / 3.0,
            duration: 5,
            currentFrame: 20,
            totalFrames: 150,
            fps: 30,
            resolution: .zero,
            sourceName: "move-release-failure.mp4"
        )
        var scrubRequests: [(frame: Int, isFinal: Bool)] = []
        let coordinator = SubtitleTimelineCommittedPresentationCoordinator()
        let probe = LivePresentationProbe()
        coordinator.register(probe)
        manager.configureLivePresentationCoordinator(coordinator)
        manager.configureCallbacks(Self.callbacks(
            committedSubtitleStartFrame: { _, _ in nil },
            onScrubToFrame: { frame, isFinal in
                scrubRequests.append((frame, isFinal))
            }
        ))

        manager.beginSegmentLongPressMerge(
            segmentID: moving.id,
            subtitles: subtitles,
            videoState: videoState,
            pinsMidpointToPlayhead: true
        )
        _ = manager.updateSegmentMove(
            segmentID: moving.id,
            targetStartFrame: 60,
            subtitles: subtitles,
            videoState: videoState,
            totalFrames: 150,
            enableMagnetSnapping: false
        )
        manager.finishSegmentMove(
            segmentID: moving.id,
            targetStartFrame: 60,
            subtitles: subtitles,
            videoState: videoState,
            totalFrames: 150,
            enableMagnetSnapping: false
        )

        #expect(scrubRequests.last?.frame == 20)
        #expect(scrubRequests.last?.isFinal == false)
        #expect(manager.activeSegmentMoveDragKey == nil)
        #expect(probe.livePackets.last?.phase == .cancelled)
        #expect(probe.livePackets.last?.selectedSegmentID == nil)
    }

    private final class LivePresentationProbe:
        SubtitleTimelineCommittedPresentationConsumer {
        private(set) var phases: [SubtitleTimelineLivePresentationPacket.Phase]
            = []
        private(set) var visualKinds:
            [SubtitleTimelineLivePresentationPacket.VisualKind] = []
        private(set) var selectedSegmentIDs: [UUID?] = []
        private(set) var livePackets: [
            SubtitleTimelineLivePresentationPacket
        ] = []
        var onApplyLive: ((SubtitleTimelineLivePresentationPacket) -> Void)?

        func applyCommittedSubtitlePresentation(
            _ packet: SubtitleTimelineCommittedPresentationPacket
        ) -> SubtitleTimelineCommittedPresentationReceipt {
            SubtitleTimelineCommittedPresentationReceipt(
                applied: true,
                revision: packet.revision,
                elapsedMilliseconds: 0,
                visibleNodeCount: 0
            )
        }

        func applyLiveSubtitlePresentation(
            _ packet: SubtitleTimelineLivePresentationPacket
        ) -> SubtitleTimelineLivePresentationReceipt {
            onApplyLive?(packet)
            livePackets.append(packet)
            phases.append(packet.phase)
            visualKinds.append(packet.visualKind)
            selectedSegmentIDs.append(packet.selectedSegmentID)
            return SubtitleTimelineLivePresentationReceipt(
                applied: true,
                generation: packet.generation,
                elapsedMilliseconds: 0,
                visibleNodeCount: 0
            )
        }
    }

    @Test func subtitleMoveModeAdmitsOnlyRealSubtitleContainingPlayhead() {
        let segment = SubtitleSegment(index: 1, start: 1, end: 2, text: "Caption")
        let videoState = VideoPresentationState(
            currentTime: 0,
            duration: 4,
            currentFrame: 0,
            totalFrames: 120,
            fps: 30,
            resolution: .zero,
            sourceName: "subtitle-move-mode.mp4"
        )
        let manager = SubtitleFrameTrackGestureManager()
        #expect(!manager.beginSubtitleMoveMode(
            subtitles: [segment],
            videoState: videoState
        ))

        let containingState = VideoPresentationState(
            currentTime: 1.2,
            duration: 4,
            currentFrame: 36,
            totalFrames: 120,
            fps: 30,
            resolution: .zero,
            sourceName: "subtitle-move-mode.mp4"
        )
        #expect(manager.beginSubtitleMoveMode(
            subtitles: [segment],
            videoState: containingState
        ))
        #expect(manager.activeSegmentMoveVisualKind == .segmentReorder)
        #expect(manager.segmentMovePinsMidpointToPlayhead)
        manager.cancelSubtitleMoveMode()
    }

    @Test func subtitleMoveModeMovesOneNeighborAndCommitsOnce() {
        let first = SubtitleSegment(index: 1, start: 0, end: 1, text: "First")
        let moving = SubtitleSegment(index: 2, start: 1, end: 2, text: "Moving")
        let third = SubtitleSegment(index: 3, start: 2, end: 3, text: "Third")
        let source = [first, moving, third]
        let videoState = VideoPresentationState(
            currentTime: 1.5,
            duration: 4,
            currentFrame: 45,
            totalFrames: 120,
            fps: 30,
            resolution: .zero,
            sourceName: "subtitle-move-mode.mp4"
        )
        let manager = SubtitleFrameTrackGestureManager()
        var committedTargets: [Int] = []
        var scrubbedFrames: [Int] = []
        manager.callbacks = Self.callbacks(
            onFinishSubtitleSegmentMove: { id, target in
                #expect(id == moving.id)
                committedTargets.append(target)
            },
            committedSubtitleStartFrame: { _, _ in 60 },
            onScrubToFrame: { frame, _ in scrubbedFrames.append(frame) }
        )

        #expect(
            manager.beginSubtitleMoveMode(
                subtitles: source,
                videoState: videoState
            )
        )
        #expect(scrubbedFrames.first == 45)
        manager.advanceSubtitleMoveMode(
            direction: .next,
            subtitles: source,
            videoState: videoState
        )
        manager.finishSubtitleMoveMode(
            subtitles: source,
            videoState: videoState
        )

        #expect(committedTargets.count == 1)
        #expect(committedTargets.last == 90)
        #expect(scrubbedFrames.last == 60)
        #expect(manager.subtitleMoveModeSegmentID == nil)
        #expect(manager.activeSegmentMoveDragKey == nil)
    }

    @Test func subtitleMoveModeReachesUnequalFirstAndLastSlotsExactly() {
        func committedRealOrder(
            rows: [SubtitleSegment],
            currentFrame: Int,
            direction: SubtitleTransportMoveDirection
        ) -> [UUID] {
            let moving = rows[1]
            let videoState = VideoPresentationState(
                currentTime: Double(currentFrame) / 30,
                duration: 8,
                currentFrame: currentFrame,
                totalFrames: 240,
                fps: 30,
                resolution: .zero,
                sourceName: "unequal-subtitle-slots.mp4"
            )
            let manager = SubtitleFrameTrackGestureManager()
            var committedRows = rows
            manager.callbacks = Self.callbacks(
                onFinishSubtitleSegmentMove: { segmentID, commitFrame in
                    committedRows = SubtitleBoundaryAdjustment
                        .finishedWholeSegmentMoveRows(
                            from: rows,
                            segmentID: segmentID,
                            targetStartFrame: commitFrame,
                            fps: 30,
                            totalFrames: 240,
                            enableMagnetSnapping: false
                        )
                },
                committedSubtitleStartFrame: { segmentID, _ in
                    committedRows.first(where: { $0.id == segmentID }).map {
                        FrameClockSync.segmentFrameRange(
                            for: $0,
                            fps: 30
                        ).lowerBound
                    }
                }
            )

            #expect(manager.beginSubtitleMoveMode(
                subtitles: rows,
                videoState: videoState
            ))
            manager.advanceSubtitleMoveMode(
                direction: direction,
                subtitles: rows,
                videoState: videoState
            )
            manager.finishSubtitleMoveMode(
                subtitles: rows,
                videoState: videoState
            )
            #expect(committedRows.contains { $0.id == moving.id })
            return committedRows.filter { !$0.isGap }.map(\.id)
        }

        let longFirst = SubtitleSegment(
            index: 1,
            start: 0,
            end: 5,
            text: "Long first"
        )
        let movingLeft = SubtitleSegment(
            index: 2,
            start: 5,
            end: 6,
            text: "Moving left"
        )
        let leftTail = SubtitleSegment(
            index: 3,
            start: 6,
            end: 7,
            text: "Tail"
        )
        #expect(committedRealOrder(
            rows: [longFirst, movingLeft, leftTail],
            currentFrame: 165,
            direction: .previous
        ) == [movingLeft.id, longFirst.id, leftTail.id])

        let rightFirst = SubtitleSegment(
            index: 1,
            start: 0,
            end: 1,
            text: "First"
        )
        let movingRight = SubtitleSegment(
            index: 2,
            start: 1,
            end: 2,
            text: "Moving right"
        )
        let longLast = SubtitleSegment(
            index: 3,
            start: 2,
            end: 7,
            text: "Long last"
        )
        #expect(committedRealOrder(
            rows: [rightFirst, movingRight, longLast],
            currentFrame: 45,
            direction: .next
        ) == [rightFirst.id, longLast.id, movingRight.id])
        #expect(committedRealOrder(
            rows: [rightFirst, movingRight, longLast],
            currentFrame: 15,
            direction: .previous
        ) == [rightFirst.id, movingRight.id, longLast.id])
        #expect(committedRealOrder(
            rows: [rightFirst, movingRight, longLast],
            currentFrame: 90,
            direction: .next
        ) == [rightFirst.id, movingRight.id, longLast.id])

        let longMoving = SubtitleSegment(
            index: 2,
            start: 1,
            end: 5,
            text: "Long moving"
        )
        let shortNeighbor = SubtitleSegment(
            index: 3,
            start: 5,
            end: 6,
            text: "Short neighbor"
        )
        let intermediateTail = SubtitleSegment(
            index: 4,
            start: 6,
            end: 7,
            text: "Tail"
        )
        #expect(committedRealOrder(
            rows: [rightFirst, longMoving, shortNeighbor, intermediateTail],
            currentFrame: 90,
            direction: .next
        ) == [rightFirst.id, shortNeighbor.id, longMoving.id, intermediateTail.id])
    }

    @Test func subtitleMoveModeReversesThroughOriginalSlotWithoutDrift() {
        let first = SubtitleSegment(index: 1, start: 0, end: 1, text: "First")
        let previous = SubtitleSegment(index: 2, start: 1, end: 2, text: "Previous")
        let moving = SubtitleSegment(index: 3, start: 2, end: 5, text: "Moving")
        let next = SubtitleSegment(index: 4, start: 5, end: 6, text: "Next")
        let last = SubtitleSegment(index: 5, start: 6, end: 8, text: "Last")
        let source = [first, previous, moving, next, last]
        let videoState = VideoPresentationState(
            currentTime: 3,
            duration: 9,
            currentFrame: 90,
            totalFrames: 270,
            fps: 30,
            resolution: .zero,
            sourceName: "reverse-subtitle-slot.mp4"
        )

        func committedRows(
            directions: [SubtitleTransportMoveDirection],
            expectedIndex: Int
        ) -> [UUID] {
            let manager = SubtitleFrameTrackGestureManager()
            var result = source
            manager.callbacks = Self.callbacks(
                onFinishSubtitleSegmentMove: { segmentID, commitFrame in
                    result = SubtitleBoundaryAdjustment
                        .finishedWholeSegmentMoveRows(
                            from: source,
                            segmentID: segmentID,
                            targetStartFrame: commitFrame,
                            fps: 30,
                            totalFrames: 270,
                            enableMagnetSnapping: false
                        )
                },
                committedSubtitleStartFrame: { segmentID, _ in
                    result.first(where: { $0.id == segmentID }).map {
                        FrameClockSync.segmentFrameRange(
                            for: $0,
                            fps: 30
                        ).lowerBound
                    }
                }
            )
            #expect(manager.beginSubtitleMoveMode(
                subtitles: source,
                videoState: videoState
            ))
            for direction in directions {
                manager.advanceSubtitleMoveMode(
                    direction: direction,
                    subtitles: source,
                    videoState: videoState
                )
            }
            #expect(manager.subtitleMoveModeIndex == expectedIndex)
            manager.finishSubtitleMoveMode(
                subtitles: source,
                videoState: videoState
            )
            return result.filter { !$0.isGap }.map(\.id)
        }

        let originalOrder = source.map(\.id)
        #expect(committedRows(
            directions: [.next, .previous],
            expectedIndex: 2
        ) == originalOrder)
        #expect(committedRows(
            directions: [.previous, .next],
            expectedIndex: 2
        ) == originalOrder)
        #expect(committedRows(
            directions: [.next, .next, .previous],
            expectedIndex: 3
        ) == [first.id, previous.id, next.id, moving.id, last.id])
        #expect(committedRows(
            directions: [.previous, .previous, .next],
            expectedIndex: 1
        ) == [first.id, moving.id, previous.id, next.id, last.id])
    }

    @Test func cancelledSubtitleMoveModeRestoresCanonicalPlayheadWithoutCommit() {
        let moving = SubtitleSegment(index: 1, start: 1, end: 2, text: "Moving")
        let next = SubtitleSegment(index: 2, start: 2, end: 3, text: "Next")
        let source = [moving, next]
        let videoState = VideoPresentationState(
            currentTime: 1.2,
            duration: 4,
            currentFrame: 36,
            totalFrames: 120,
            fps: 30,
            resolution: .zero,
            sourceName: "subtitle-move-cancel.mp4"
        )
        let manager = SubtitleFrameTrackGestureManager()
        var commitCount = 0
        var scrubbedFrames: [Int] = []
        manager.callbacks = Self.callbacks(
            onFinishSubtitleSegmentMove: { _, _ in commitCount += 1 },
            onScrubToFrame: { frame, _ in scrubbedFrames.append(frame) }
        )

        #expect(
            manager.beginSubtitleMoveMode(
                subtitles: source,
                videoState: videoState
            )
        )
        #expect(scrubbedFrames.first == 45)
        manager.cancelSubtitleMoveMode()

        #expect(commitCount == 0)
        #expect(scrubbedFrames.last == 36)
        #expect(manager.boundaryDragPreviewFrameRanges == nil)
    }

    @Test func subtitleMoveModeExitWithoutAdvanceDoesNotCommit() {
        let moving = SubtitleSegment(index: 1, start: 1, end: 2, text: "Moving")
        let next = SubtitleSegment(index: 2, start: 2, end: 3, text: "Next")
        let source = [moving, next]
        let videoState = VideoPresentationState(
            currentTime: 1.2,
            duration: 4,
            currentFrame: 36,
            totalFrames: 120,
            fps: 30,
            resolution: .zero,
            sourceName: "subtitle-move-noop-exit.mp4"
        )
        let manager = SubtitleFrameTrackGestureManager()
        var commitCount = 0
        var scrubbedFrames: [Int] = []
        manager.callbacks = Self.callbacks(
            onFinishSubtitleSegmentMove: { _, _ in commitCount += 1 },
            onScrubToFrame: { frame, _ in scrubbedFrames.append(frame) }
        )

        #expect(manager.beginSubtitleMoveMode(
            subtitles: source,
            videoState: videoState
        ))
        manager.finishSubtitleMoveMode(
            subtitles: source,
            videoState: videoState
        )

        #expect(commitCount == 0)
        #expect(scrubbedFrames == [45, 36])
        #expect(manager.subtitleMoveModeSegmentID == nil)
        #expect(manager.activeSegmentMoveDragKey == nil)
    }

    @Test func bodyLongPressPinsMovingMidpointToThePlayhead() {
        let moving = SubtitleSegment(index: 1, start: 1, end: 2, text: "Moving")
        let next = SubtitleSegment(index: 2, start: 3, end: 4, text: "Next")
        let source = [moving, next]
        let videoState = VideoPresentationState(
            currentTime: 0,
            duration: 5,
            currentFrame: 0,
            totalFrames: 150,
            fps: 30,
            resolution: .zero,
            sourceName: "body-pin.mp4"
        )
        let manager = SubtitleFrameTrackGestureManager()
        var scrubbedFrames: [Int] = []
        manager.callbacks = Self.callbacks(
            onScrubToFrame: { frame, _ in scrubbedFrames.append(frame) }
        )

        manager.beginSegmentLongPressMerge(
            segmentID: moving.id,
            subtitles: source,
            videoState: videoState,
            dragScreenX: 200,
            contentWidth: 1_500,
            totalFrames: 150
        )
        #expect(scrubbedFrames == [45])
        _ = manager.updateSegmentLongPressMerge(
            segmentID: moving.id,
            translationX: 300,
            targetFrame: 60,
            subtitles: source,
            videoState: videoState,
            totalFrames: 150
        )

        #expect(scrubbedFrames.last == 75)
        #expect(manager.segmentMovePinsMidpointToPlayhead)
        manager.cancelSegmentLongPressMerge(segmentID: moving.id)
        #expect(scrubbedFrames.last == 0)
    }

    @Test func realSubtitleReorderPublishesCrossedSilenceReplacementImmediately() throws {
        let moving = SubtitleSegment(index: 1, start: 0, end: 1, text: "Moving")
        let gap = SubtitleTimelineRows.silenceSegment(
            startFrame: 30,
            endFrame: 60,
            fps: 30,
            index: 2
        )
        let next = SubtitleSegment(index: 3, start: 2, end: 3, text: "Next")
        let source = [moving, gap, next]
        let videoState = VideoPresentationState(
            currentTime: 0,
            duration: 4,
            currentFrame: 0,
            totalFrames: 120,
            fps: 30,
            resolution: .zero,
            sourceName: "gap-live-replacement.mp4"
        )
        let manager = SubtitleFrameTrackGestureManager()
        let coordinator = SubtitleTimelineCommittedPresentationCoordinator()
        let probe = LivePresentationProbe()
        coordinator.register(probe)
        manager.configureLivePresentationCoordinator(coordinator)

        manager.beginSegmentMove(
            segmentID: moving.id,
            subtitles: source,
            videoState: videoState
        )
        _ = manager.updateSegmentMove(
            segmentID: moving.id,
            targetStartFrame: 60,
            subtitles: source,
            videoState: videoState,
            totalFrames: 120,
            enableMagnetSnapping: false
        )

        let packet = try #require(probe.livePackets.last)
        #expect(packet.frameRanges[gap.id] != nil)
        #expect(packet.wholeSegmentMoveReplacementSegmentIDs.contains(gap.id))
        #expect(manager.liveWholeSegmentMoveReplacementSegmentIDs.contains(gap.id))
    }

    @Test func bodyLongPressImmediatelyOwnsOneExclusiveReorderPreview() throws {
        let previous = SubtitleSegment(
            index: 1,
            start: 0,
            end: 1,
            text: "Previously highlighted"
        )
        let pressed = SubtitleSegment(
            index: 2,
            start: 1,
            end: 2,
            text: "Pressed while not highlighted"
        )
        let videoState = VideoPresentationState(
            currentTime: 0.5,
            duration: 3,
            currentFrame: 15,
            totalFrames: 90,
            fps: 30,
            resolution: .zero,
            sourceName: "long-press-reorder.mp4"
        )
        let manager = SubtitleFrameTrackGestureManager()
        let coordinator = SubtitleTimelineCommittedPresentationCoordinator()
        let liveProbe = LivePresentationProbe()
        coordinator.register(liveProbe)
        manager.configureLivePresentationCoordinator(coordinator)

        manager.beginSegmentLongPressMerge(
            segmentID: pressed.id,
            subtitles: [previous, pressed],
            videoState: videoState,
            inputRoute: "dense_track_overlay",
            dragScreenX: 32
        )

        let packet = try #require(liveProbe.livePackets.last)
        #expect(packet.phase == .changed)
        #expect(packet.visualKind == .segmentReorder)
        #expect(packet.selectedSegmentID == pressed.id)
        #expect(packet.frameRanges == [
            pressed.id: SubtitleBoundaryFrameRange(
                startFrame: 30,
                endFrame: 60
            )
        ])
        #expect(packet.sourceGhostFrameRanges.isEmpty)
        #expect(packet.sharpSegmentIDs == [pressed.id])
        #expect(manager.isSegmentReordering(pressed.id))
        #expect(manager.activeSegmentLongPressInputRoute == "dense_track_overlay")
        #expect(manager.activeSegmentMoveDragScreenX == 32)
        #expect(!manager.segmentMoveHasPhysicalHorizontalMovement)

        _ = manager.updateSegmentLongPressMerge(
            segmentID: pressed.id,
            translationX: 0,
            targetFrame: 30,
            subtitles: [previous, pressed],
            videoState: videoState,
            totalFrames: 90,
            enableMagnetSnapping: false
        )
        #expect(!manager.segmentMoveHasPhysicalHorizontalMovement)

        _ = manager.updateSegmentLongPressMerge(
            segmentID: pressed.id,
            translationX: 40,
            targetFrame: 70,
            subtitles: [previous, pressed],
            videoState: videoState,
            totalFrames: 90,
            enableMagnetSnapping: false
        )
        #expect(manager.activeSegmentMoveDragScreenX == 72)
        #expect(manager.segmentMoveHasPhysicalHorizontalMovement)

        manager.cancelSegmentLongPressMerge(segmentID: pressed.id)
        #expect(!manager.isSegmentReordering(pressed.id))
        #expect(manager.activeSegmentMoveDragScreenX == nil)
        #expect(!manager.segmentMoveHasPhysicalHorizontalMovement)
    }

    @Test func systemInterruptionCancelsBodyReorderAndRestoresCanonicalPresentation() throws {
        let first = SubtitleSegment(index: 1, start: 0, end: 1, text: "First")
        let moving = SubtitleSegment(index: 2, start: 1, end: 2, text: "Moving")
        let third = SubtitleSegment(index: 3, start: 2, end: 3, text: "Third")
        let subtitles = [first, moving, third]
        let videoState = VideoPresentationState(
            currentTime: 1.5,
            duration: 6,
            currentFrame: 45,
            totalFrames: 180,
            fps: 30,
            resolution: .zero,
            sourceName: "arrow-reorder.mp4"
        )
        let manager = SubtitleFrameTrackGestureManager()
        let coordinator = SubtitleTimelineCommittedPresentationCoordinator()
        let liveProbe = LivePresentationProbe()
        coordinator.register(liveProbe)
        manager.configureLivePresentationCoordinator(coordinator)
        var cancelledSegmentIDs: [UUID] = []
        manager.configureCallbacks(
            Self.callbacks(
                onCancelSubtitleSegmentMove: { segmentID in
                    cancelledSegmentIDs.append(segmentID)
                }
            )
        )

        manager.beginSegmentLongPressMerge(
            segmentID: moving.id,
            subtitles: subtitles,
            videoState: videoState,
            inputRoute: "per_block_overlay"
        )

        #expect(manager.isSegmentReordering(moving.id))
        _ = manager.updateSegmentMove(
            segmentID: moving.id,
            targetStartFrame: 60,
            subtitles: subtitles,
            videoState: videoState,
            totalFrames: 180,
            enableMagnetSnapping: false
        )
        #expect(manager.boundaryDragPreviewFrameRanges != nil)

        manager.cancelSegmentMoveForSystemInterruption()

        #expect(cancelledSegmentIDs == [moving.id])
        #expect(!manager.isSegmentReordering(moving.id))
        #expect(manager.activeSegmentLongPressSelectionAction == nil)
        #expect(manager.boundaryDragPreviewFrameRanges == nil)
        #expect(liveProbe.phases.contains(.cancelled))
    }

    @Test func fingerAnchoredMoveKeepsGrabOffsetAndReversesInOneDrag() {
        let moving = SubtitleSegment(
            index: 1,
            start: 2,
            end: 3,
            text: "Finger anchored"
        )
        let videoState = VideoPresentationState(
            currentTime: 2,
            duration: 10,
            currentFrame: 20,
            totalFrames: 100,
            fps: 10,
            resolution: .zero,
            sourceName: "finger-anchor.mp4"
        )
        let manager = SubtitleFrameTrackGestureManager()

        // The finger begins at frame 25, five frames inside the segment.
        manager.beginSegmentLongPressMerge(
            segmentID: moving.id,
            subtitles: [moving],
            videoState: videoState,
            dragScreenX: 250,
            contentWidth: 1_000,
            totalFrames: 100,
            contentOffsetX: 0,
            pinsMidpointToPlayhead: false
        )

        let movedRight = manager.updateSegmentLongPressMerge(
            segmentID: moving.id,
            translationX: 100,
            targetFrame: nil,
            subtitles: [moving],
            videoState: videoState,
            totalFrames: 100,
            enableMagnetSnapping: false,
            contentOffsetX: 0
        )
        #expect(movedRight == 30)

        let reversedLeft = manager.updateSegmentLongPressMerge(
            segmentID: moving.id,
            translationX: -100,
            targetFrame: nil,
            subtitles: [moving],
            videoState: videoState,
            totalFrames: 100,
            enableMagnetSnapping: false,
            contentOffsetX: 0
        )
        #expect(reversedLeft == 10)
        #expect(manager.activeSegmentMoveDragScreenX == 150)

        manager.cancelSegmentLongPressMerge(segmentID: moving.id)
    }

    @Test func bodyDragRouteUsesOneFingerAnchoredMoveSession() {
        let moving = SubtitleSegment(
            index: 1,
            start: 2,
            end: 3,
            text: "Body drag"
        )
        let videoState = VideoPresentationState(
            currentTime: 2,
            duration: 10,
            currentFrame: 20,
            totalFrames: 100,
            fps: 10,
            resolution: .zero,
            sourceName: "body-drag.mp4"
        )
        let manager = SubtitleFrameTrackGestureManager()
        var beginCount = 0
        var finishCount = 0
        manager.configureCallbacks(Self.callbacks(
            onBeginSubtitleSegmentMove: { _ in beginCount += 1 },
            onFinishSubtitleSegmentMove: { _, _ in finishCount += 1 }
        ))

        manager.beginSegmentLongPressMerge(
            segmentID: moving.id,
            subtitles: [moving],
            videoState: videoState,
            inputRoute: "body_drag",
            dragScreenX: 250,
            contentWidth: 1_000,
            totalFrames: 100,
            contentOffsetX: 0,
            pinsMidpointToPlayhead: false
        )
        #expect(beginCount == 1)

        #expect(manager.updateSegmentLongPressMerge(
            segmentID: moving.id,
            translationX: 100,
            targetFrame: nil,
            subtitles: [moving],
            videoState: videoState,
            totalFrames: 100,
            enableMagnetSnapping: false,
            contentOffsetX: 0
        ) == 30)
        #expect(manager.updateSegmentLongPressMerge(
            segmentID: moving.id,
            translationX: -100,
            targetFrame: nil,
            subtitles: [moving],
            videoState: videoState,
            totalFrames: 100,
            enableMagnetSnapping: false,
            contentOffsetX: 0
        ) == 10)

        manager.finishSegmentLongPressMerge(
            segmentID: moving.id,
            translationX: -100,
            targetFrame: nil,
            subtitles: [moving],
            videoState: videoState,
            totalFrames: 100,
            enableMagnetSnapping: false,
            contentOffsetX: 0
        )
        #expect(finishCount == 1)
        #expect(manager.activeSegmentMoveDragKey == nil)
    }

    @Test func wholeMovePreview240SamplesStayInsideInputBudget() {
        let moving = SubtitleSegment(index: 2, start: 2, end: 3, text: "Move")
        let previous = SubtitleSegment(index: 1, start: 0, end: 1, text: "Previous")
        let next = SubtitleSegment(index: 3, start: 4, end: 5, text: "Next")
        let subtitles = [previous, moving, next]
        let videoState = VideoPresentationState(
            currentTime: 2,
            duration: 8,
            currentFrame: 60,
            totalFrames: 240,
            fps: 30,
            resolution: .zero,
            sourceName: "whole-move-240hz.mp4"
        )
        let manager = SubtitleFrameTrackGestureManager()
        manager.beginSegmentMove(
            segmentID: moving.id,
            subtitles: subtitles,
            videoState: videoState,
            visualKind: .segmentReorder
        )

        var samples: [Double] = []
        samples.reserveCapacity(240)
        for sample in 0..<240 {
            let startedAt = ProcessInfo.processInfo.systemUptime
            _ = manager.updateSegmentMove(
                segmentID: moving.id,
                targetStartFrame: 30 + sample % 150,
                subtitles: subtitles,
                videoState: videoState,
                totalFrames: 240,
                enableMagnetSnapping: false
            )
            samples.append(
                (ProcessInfo.processInfo.systemUptime - startedAt) * 1_000
            )
        }
        let sorted = samples.sorted()
        let p95 = sorted[Int((Double(sorted.count - 1) * 0.95).rounded())]
        print("subtitle_whole_move_240hz samples=\(samples.count) p95_ms=\(p95)")
        #expect(p95 <= 4.167)
        manager.cancelSegmentMove()
    }

    @Test func fixedCenterEdgeScrollSurvivesStaleFingerSamplesAndRelease() {
        let moving = SubtitleSegment(
            index: 1,
            start: 2,
            end: 3,
            text: "Edge anchored"
        )
        let videoState = VideoPresentationState(
            currentTime: 2,
            duration: 20,
            currentFrame: 20,
            totalFrames: 200,
            fps: 10,
            resolution: .zero,
            sourceName: "fixed-center-edge-scroll.mp4"
        )
        let manager = SubtitleFrameTrackGestureManager()
        var finishedTargetFrame: Int?
        manager.configureCallbacks(
            Self.callbacks(
                onFinishSubtitleSegmentMove: { _, frame in
                    finishedTargetFrame = frame
                }
            )
        )
        manager.beginSegmentLongPressMerge(
            segmentID: moving.id,
            subtitles: [moving],
            videoState: videoState,
            dragScreenX: 250,
            contentWidth: 1_000,
            totalFrames: 200,
            contentOffsetX: 0,
            pinsMidpointToPlayhead: false
        )

        let fingerTarget = manager.updateSegmentLongPressMerge(
            segmentID: moving.id,
            translationX: 100,
            targetFrame: nil,
            subtitles: [moving],
            videoState: videoState,
            totalFrames: 200,
            enableMagnetSnapping: false,
            contentOffsetX: 0
        )
        #expect(fingerTarget == 40)

        manager.consumeWholeSegmentMoveAutoScroll(
            -100,
            contentWidth: 1_000,
            subtitles: [moving],
            videoState: videoState,
            totalFrames: 200,
            enableMagnetSnapping: false,
            magnetSnappingStrengthStep: 0
        )
        #expect(manager.wholeSegmentMoveAutoScrollFrameDelta == 20)
        #expect(
            manager.boundaryDragPreviewFrameRanges?[moving.id]?.startFrame
                == 60
        )

        // The fixed-center playhead has moved, but the gesture closure still
        // carries its pre-scroll layout offset. This sample and release must
        // not erase the edge-clock distance that is not reflected there yet.
        let staleLayoutTarget = manager.updateSegmentLongPressMerge(
            segmentID: moving.id,
            translationX: 100,
            targetFrame: nil,
            subtitles: [moving],
            videoState: videoState,
            totalFrames: 200,
            enableMagnetSnapping: false,
            contentOffsetX: 0
        )
        #expect(staleLayoutTarget == 60)
        #expect(manager.wholeSegmentMoveAutoScrollFrameDelta == 20)

        manager.finishSegmentLongPressMerge(
            segmentID: moving.id,
            translationX: 100,
            targetFrame: nil,
            subtitles: [moving],
            videoState: videoState,
            totalFrames: 200,
            enableMagnetSnapping: false,
            contentOffsetX: 0
        )
        #expect(finishedTargetFrame == 60)
    }

    @Test func refreshedFingerOffsetDoesNotDoubleCountEdgeScroll() {
        let moving = SubtitleSegment(
            index: 1,
            start: 2,
            end: 3,
            text: "Reflected edge scroll"
        )
        let videoState = VideoPresentationState(
            currentTime: 2,
            duration: 20,
            currentFrame: 20,
            totalFrames: 200,
            fps: 10,
            resolution: .zero,
            sourceName: "reflected-edge-scroll.mp4"
        )
        let manager = SubtitleFrameTrackGestureManager()
        manager.beginSegmentLongPressMerge(
            segmentID: moving.id,
            subtitles: [moving],
            videoState: videoState,
            dragScreenX: 250,
            contentWidth: 1_000,
            totalFrames: 200,
            contentOffsetX: 0,
            pinsMidpointToPlayhead: false
        )
        _ = manager.updateSegmentLongPressMerge(
            segmentID: moving.id,
            translationX: 100,
            targetFrame: nil,
            subtitles: [moving],
            videoState: videoState,
            totalFrames: 200,
            enableMagnetSnapping: false,
            contentOffsetX: 0
        )
        manager.consumeWholeSegmentMoveAutoScroll(
            -100,
            contentWidth: 1_000,
            subtitles: [moving],
            videoState: videoState,
            totalFrames: 200,
            enableMagnetSnapping: false,
            magnetSnappingStrengthStep: 0
        )

        let refreshedLayoutTarget = manager.updateSegmentLongPressMerge(
            segmentID: moving.id,
            translationX: 100,
            targetFrame: nil,
            subtitles: [moving],
            videoState: videoState,
            totalFrames: 200,
            enableMagnetSnapping: false,
            contentOffsetX: -100
        )
        #expect(refreshedLayoutTarget == 60)
        #expect(manager.wholeSegmentMoveAutoScrollFrameDelta == 0)

        manager.cancelSegmentLongPressMerge(segmentID: moving.id)
    }

    @Test func unchangedGeometryPublishesTrimToMoveChromeTransition() {
        let segmentID = UUID()
        let ranges = [
            segmentID: SubtitleBoundaryFrameRange(
                startFrame: 100,
                endFrame: 200
            )
        ]
        let manager = SubtitleFrameTrackGestureManager()
        let coordinator = SubtitleTimelineCommittedPresentationCoordinator()
        let liveProbe = LivePresentationProbe()
        coordinator.register(liveProbe)
        manager.configureLivePresentationCoordinator(coordinator)

        manager.activeBoundaryDragKey =
            "\(segmentID.uuidString)-end-singleEdge"
        manager.applyBoundaryPreviewFrameRanges(ranges)
        manager.activeBoundaryDragKey =
            "\(segmentID.uuidString)-end-singleEdgeMove"
        manager.applyBoundaryPreviewFrameRanges(ranges)

        #expect(liveProbe.phases == [.changed, .changed])
        #expect(liveProbe.visualKinds == [.boundaryTrim, .segmentMove])
        #expect(liveProbe.livePackets.map(\.activeBoundaryEdge) == [.end, nil])
        #expect(liveProbe.selectedSegmentIDs == [segmentID, segmentID])
        #expect(liveProbe.livePackets.map(\.movingSegmentID) == [nil, segmentID])
        #expect(manager.boundaryDragPreviewFrameRanges == ranges)
    }

    @Test func boundaryTrimPublishesTheDraggedStartEdge() throws {
        let segmentID = UUID()
        let manager = SubtitleFrameTrackGestureManager()
        let coordinator = SubtitleTimelineCommittedPresentationCoordinator()
        let liveProbe = LivePresentationProbe()
        coordinator.register(liveProbe)
        manager.configureLivePresentationCoordinator(coordinator)
        manager.activeBoundaryDragKey =
            "\(segmentID.uuidString)-start-singleEdge"

        manager.applyBoundaryPreviewFrameRanges([
            segmentID: SubtitleBoundaryFrameRange(
                startFrame: 120,
                endFrame: 240
            )
        ])

        let packet = try #require(liveProbe.livePackets.last)
        #expect(packet.visualKind == .boundaryTrim)
        #expect(packet.activeBoundaryEdge == .start)
        #expect(packet.selectedSegmentID == segmentID)
    }

    @Test func movingIdentityStaysIndependentFromSelectedNeighbor() throws {
        let movingID = UUID()
        let selectedNeighborID = UUID()
        let manager = SubtitleFrameTrackGestureManager()
        let coordinator = SubtitleTimelineCommittedPresentationCoordinator()
        let liveProbe = LivePresentationProbe()
        coordinator.register(liveProbe)
        manager.configureLivePresentationCoordinator(coordinator)
        manager.activeBoundaryDragKey =
            "\(selectedNeighborID.uuidString)-end-singleEdge"
        manager.activeSegmentMoveDragKey = "\(movingID.uuidString)-center"

        manager.applyBoundaryPreviewFrameRanges([
            movingID: SubtitleBoundaryFrameRange(startFrame: 300, endFrame: 400),
            selectedNeighborID: SubtitleBoundaryFrameRange(startFrame: 100, endFrame: 200)
        ])

        let packet = try #require(liveProbe.livePackets.last)
        #expect(packet.selectedSegmentID == selectedNeighborID)
        #expect(packet.movingSegmentID == movingID)
    }

    @Test func sameSegmentMovePublishesAgainAfterCancelAndReentry() {
        let moving = SubtitleSegment(index: 1, start: 1, end: 2, text: "Moving")
        let videoState = VideoPresentationState(
            currentTime: 1,
            duration: 4,
            currentFrame: 30,
            totalFrames: 120,
            fps: 30,
            resolution: .zero,
            sourceName: "move-reentry.mp4"
        )
        let manager = SubtitleFrameTrackGestureManager()
        let coordinator = SubtitleTimelineCommittedPresentationCoordinator()
        let liveProbe = LivePresentationProbe()
        coordinator.register(liveProbe)
        manager.configureLivePresentationCoordinator(coordinator)

        for _ in 0..<2 {
            manager.beginSegmentMove(
                segmentID: moving.id,
                subtitles: [moving],
                videoState: videoState
            )
            manager.applyBoundaryPreviewFrameRanges([
                moving.id: SubtitleBoundaryFrameRange(startFrame: 30, endFrame: 60)
            ])
            manager.cancelSegmentMove()
        }

        let changedPackets = liveProbe.livePackets.filter { $0.phase == .changed }
        #expect(changedPackets.count == 2)
        #expect(changedPackets.allSatisfy { $0.movingSegmentID == moving.id })
    }

    @Test func wholeSegmentMovePublishesEveryReplacementAcrossPreviewSteps() throws {
        let movingID = UUID()
        let firstCrossedID = UUID()
        let secondCrossedID = UUID()
        let manager = SubtitleFrameTrackGestureManager()
        let coordinator = SubtitleTimelineCommittedPresentationCoordinator()
        let liveProbe = LivePresentationProbe()
        coordinator.register(liveProbe)
        manager.configureLivePresentationCoordinator(coordinator)
        manager.activeSegmentMoveDragKey = "\(movingID.uuidString)-center"
        manager.activeSegmentMoveVisualKind = .segmentReorder

        manager.applyBoundaryPreviewFrameRanges([
            movingID: SubtitleBoundaryFrameRange(startFrame: 300, endFrame: 400),
            firstCrossedID: SubtitleBoundaryFrameRange(startFrame: 100, endFrame: 200)
        ])
        let firstStep = try #require(liveProbe.livePackets.last)
        #expect(firstStep.movingSegmentID == movingID)
        #expect(firstStep.wholeSegmentMoveReplacementSegmentIDs == [
            movingID,
            firstCrossedID
        ])

        manager.applyBoundaryPreviewFrameRanges([
            movingID: SubtitleBoundaryFrameRange(startFrame: 400, endFrame: 500),
            secondCrossedID: SubtitleBoundaryFrameRange(startFrame: 200, endFrame: 300)
        ])
        let secondStep = try #require(liveProbe.livePackets.last)
        let expectedReplacementIDs: Set<UUID> = [
            movingID,
            firstCrossedID,
            secondCrossedID
        ]
        #expect(
            manager.liveWholeSegmentMoveReplacementSegmentIDs
                == expectedReplacementIDs
        )
        #expect(
            secondStep.wholeSegmentMoveReplacementSegmentIDs
                == expectedReplacementIDs
        )

        manager.activeSegmentMoveDragKey = nil
        manager.applyBoundaryPreviewFrameRanges([:])
        let cancellation = try #require(liveProbe.livePackets.last)
        #expect(manager.liveWholeSegmentMoveReplacementSegmentIDs.isEmpty)
        #expect(cancellation.wholeSegmentMoveReplacementSegmentIDs.isEmpty)
    }

    @Test func wholeSegmentMovePublishesFallbackSuppressionBeforeRetainedPacket() {
        let movingID = UUID()
        let crossedID = UUID()
        let manager = SubtitleFrameTrackGestureManager()
        let coordinator = SubtitleTimelineCommittedPresentationCoordinator()
        let liveProbe = LivePresentationProbe()
        var replacementIDsSeenByRetainedConsumer: Set<UUID> = []
        liveProbe.onApplyLive = { _ in
            replacementIDsSeenByRetainedConsumer =
                manager.liveWholeSegmentMoveReplacementSegmentIDs
        }
        coordinator.register(liveProbe)
        manager.configureLivePresentationCoordinator(coordinator)
        manager.activeSegmentMoveDragKey = "\(movingID.uuidString)-center"
        manager.activeSegmentMoveVisualKind = .segmentReorder

        manager.applyBoundaryPreviewFrameRanges([
            movingID: SubtitleBoundaryFrameRange(startFrame: 300, endFrame: 400),
            crossedID: SubtitleBoundaryFrameRange(startFrame: 100, endFrame: 200)
        ])

        #expect(replacementIDsSeenByRetainedConsumer == [movingID, crossedID])
    }

    @Test func preparedMultiSelectionPreviewMatchesBaselineAcrossDenseThirtyMinuteTimeline() {
        let fps = 30.0
        let totalFrames = 54_000
        let realRows = (0..<1_000).map { offset in
            let start = Double(offset) * 1.8
            return SubtitleSegment(
                index: offset + 1,
                start: start,
                end: start + 1.2,
                text: "Cue \(offset + 1)"
            )
        }
        let timelineRows = SubtitleTimelineRows.rows(
            for: realRows,
            duration: 1_800,
            fps: fps,
            includeLeading: true,
            includeTrailing: true
        )
        let selectedRows = Array(realRows[499...501])
        let selectedRanges = selectedRows.map {
            FrameClockSync.segmentFrameRange(for: $0, fps: fps)
        }
        let selection = SubtitleSegmentSelectionActionState(
            anchorSegmentID: selectedRows[1].id,
            selectedSegmentIDs: selectedRows.map(\.id),
            targetSegmentID: nil,
            direction: nil,
            startFrame: selectedRanges.map(\.lowerBound).min()!,
            endFrame: selectedRanges.map(\.upperBound).max()!
        )
        let context = SubtitleBoundaryAdjustment.dragContext(
            from: timelineRows,
            fps: fps,
            totalFrames: totalFrames
        )
        let prepared = SubtitleBoundaryAdjustment.selectionMovePreviewContext(
            from: context,
            selection: selection,
            totalFrames: totalFrames
        )
        #expect(prepared != nil)
        #expect(
            prepared?.unselectedUnits.count
                == realRows.count - selectedRows.count
        )

        let localDelta = SubtitleBoundaryAdjustment.movedSelectionFrameRangeDelta(
            from: timelineRows,
            selection: selection,
            targetStartFrame: selection.startFrame + 1,
            fps: fps,
            totalFrames: totalFrames,
            context: context,
            previewContext: prepared,
            enableMagnetSnapping: false
        )
        #expect(Set(localDelta.keys) == Set(selectedRows.map(\.id)))

        for targetStartFrame in [
            0,
            selection.startFrame - 120,
            selection.startFrame + 30,
            selection.endFrame + 300,
            totalFrames - (selection.endFrame - selection.startFrame)
        ] {
            let baseline = SubtitleBoundaryAdjustment.movedSelectionFrameRanges(
                from: timelineRows,
                selection: selection,
                targetStartFrame: targetStartFrame,
                fps: fps,
                totalFrames: totalFrames,
                context: context,
                enableMagnetSnapping: true
            )
            let candidate = SubtitleBoundaryAdjustment.movedSelectionFrameRanges(
                from: timelineRows,
                selection: selection,
                targetStartFrame: targetStartFrame,
                fps: fps,
                totalFrames: totalFrames,
                context: context,
                previewContext: prepared,
                enableMagnetSnapping: true
            )
            let delta = SubtitleBoundaryAdjustment.movedSelectionFrameRangeDelta(
                from: timelineRows,
                selection: selection,
                targetStartFrame: targetStartFrame,
                fps: fps,
                totalFrames: totalFrames,
                context: context,
                previewContext: prepared,
                enableMagnetSnapping: true
            )
            var reconstructed = context.ranges
            reconstructed.merge(delta) { _, preview in preview }
            let mismatchedIDs = Set(candidate.keys).union(baseline.keys).filter {
                candidate[$0] != baseline[$0]
            }
            let firstMismatch = mismatchedIDs.first.map {
                "\($0.uuidString): candidate=\(String(describing: candidate[$0])) baseline=\(String(describing: baseline[$0]))"
            } ?? "none"
            #expect(
                mismatchedIDs.isEmpty,
                Comment(
                    rawValue: "target=\(targetStartFrame) mismatch_count=\(mismatchedIDs.count) first=\(firstMismatch)"
                )
            )
            #expect(reconstructed == candidate)
            #expect(delta.allSatisfy { context.ranges[$0.key] != $0.value })
        }

        let noOpDelta = SubtitleBoundaryAdjustment.movedSelectionFrameRangeDelta(
            from: timelineRows,
            selection: selection,
            targetStartFrame: selection.startFrame,
            fps: fps,
            totalFrames: totalFrames,
            context: context,
            previewContext: prepared,
            enableMagnetSnapping: false
        )
        #expect(noOpDelta.isEmpty)
    }

    @Test func preparedSelectionMovePreservesOverlapPropagationAndGapCandidateKind() throws {
        let fps = 30.0
        let first = SubtitleSegment(index: 1, start: 10.0 / fps, end: 50.0 / fps, text: "A")
        let second = SubtitleSegment(index: 2, start: 40.0 / fps, end: 60.0 / fps, text: "B")
        let selected = SubtitleSegment(index: 3, start: 100.0 / fps, end: 110.0 / fps, text: "Selected")
        let gap = SubtitleTimelineRows.silenceSegment(
            startFrame: 110,
            endFrame: 140,
            fps: fps,
            index: 4
        )
        let source = [first, second, selected, gap]
        let selection = SubtitleSegmentSelectionActionState(
            anchorSegmentID: selected.id,
            selectedSegmentIDs: [selected.id],
            targetSegmentID: nil,
            direction: nil,
            startFrame: 100,
            endFrame: 110
        )
        let context = SubtitleBoundaryAdjustment.dragContext(
            from: source,
            fps: fps,
            totalFrames: 180
        )
        let prepared = try #require(
            SubtitleBoundaryAdjustment.selectionMovePreviewContext(
                from: context,
                selection: selection,
                totalFrames: 180
            )
        )

        let baseline = SubtitleBoundaryAdjustment.movedSelectionFrameRanges(
            from: source,
            selection: selection,
            targetStartFrame: 60,
            fps: fps,
            totalFrames: 180,
            context: context,
            enableMagnetSnapping: false
        )
        let preparedResult = SubtitleBoundaryAdjustment.movedSelectionFrameRanges(
            from: source,
            selection: selection,
            targetStartFrame: 60,
            fps: fps,
            totalFrames: 180,
            context: context,
            previewContext: prepared,
            enableMagnetSnapping: false
        )

        #expect(preparedResult == baseline)
        #expect(preparedResult[first.id]?.endFrame == 40)
        #expect(prepared.attachedSubtitleCandidateKind(at: 110) == "gap")
    }

    @Test func finishBoundaryDragPrefersRawSingleGapCloseOverSmoothedOverwriteProposal() {
        let current = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "Current")
        let next = SubtitleSegment(index: 2, start: 2.0, end: 3.0, text: "Next")
        let timelineRows = SubtitleTimelineRows.rows(
            for: [current, next],
            duration: 3.0,
            fps: 30,
            includeLeading: false,
            includeTrailing: false
        )

        let finalTargetFrame = SubtitleFrameTrackGestureManager.correctedBoundaryDragFinishFrame(
            source: timelineRows,
            segmentID: current.id,
            edge: .end,
            behavior: .singleEdge,
            rawTargetFrame: 60,
            candidateTargetFrame: 61,
            fps: 30,
            totalFrames: 90,
            playheadFrame: 0,
            speechRanges: [],
            enableMagnetSnapping: false,
            magnetSnappingStrengthStep: 0
        )

        #expect(finalTargetFrame == 61) // Under the new strict contract, 61 does not produce a proposal, so raw-vs-smoothed correction is skipped and it returns candidateTargetFrame (61) directly.
        #expect(
            SubtitleSegmentMergeProposal.resolveForDrag(
                from: timelineRows,
                segmentID: current.id,
                edge: .end,
                behavior: .singleEdge,
                targetFrame: finalTargetFrame,
                fps: 30,
                totalFrames: 90,
                enableMagnetSnapping: false,
                magnetSnappingStrengthStep: 0
            ) == nil
        )
    }

    @Test func finishBoundaryDragDoesNotForceSingleGapAttachmentWhenMagnetSnappingIsDisabled() {
        let current = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "Current")
        let next = SubtitleSegment(index: 2, start: 2.0, end: 3.0, text: "Next")
        let timelineRows = SubtitleTimelineRows.rows(
            for: [current, next],
            duration: 3.0,
            fps: 30,
            includeLeading: false,
            includeTrailing: false
        )

        let finalTargetFrame = SubtitleFrameTrackGestureManager.correctedBoundaryDragFinishFrame(
            source: timelineRows,
            segmentID: current.id,
            edge: .end,
            behavior: .singleEdge,
            rawTargetFrame: 66,
            candidateTargetFrame: 67,
            fps: 30,
            totalFrames: 90,
            playheadFrame: 0,
            speechRanges: [],
            enableMagnetSnapping: false,
            magnetSnappingStrengthStep: 0
        )

        #expect(finalTargetFrame == 67)
    }

    @Test func finishBoundaryDragKeepsSingleGapAttachmentWhenMagnetSnappingIsEnabled() {
        let current = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "Current")
        let next = SubtitleSegment(index: 2, start: 2.0, end: 3.0, text: "Next")
        let timelineRows = SubtitleTimelineRows.rows(
            for: [current, next],
            duration: 3.0,
            fps: 30,
            includeLeading: false,
            includeTrailing: false
        )

        let finalTargetFrame = SubtitleFrameTrackGestureManager.correctedBoundaryDragFinishFrame(
            source: timelineRows,
            segmentID: current.id,
            edge: .end,
            behavior: .singleEdge,
            rawTargetFrame: 66,
            candidateTargetFrame: 67,
            fps: 30,
            totalFrames: 90,
            playheadFrame: 0,
            speechRanges: [],
            enableMagnetSnapping: true,
            magnetSnappingStrengthStep: 0
        )

        #expect(finalTargetFrame == 67) // Under the new strict contract, 67 does not produce a proposal, so raw-vs-smoothed correction is skipped and it returns candidateTargetFrame (67) directly.
        #expect(
            SubtitleSegmentMergeProposal.resolveForDrag(
                from: timelineRows,
                segmentID: current.id,
                edge: .end,
                behavior: .singleEdge,
                targetFrame: finalTargetFrame,
                fps: 30,
                totalFrames: 90,
                enableMagnetSnapping: false,
                magnetSnappingStrengthStep: 0
            ) == nil
        )
    }

    @Test func singleGapAttachmentIgnoresFarGapInterior() {
        let previous = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "Previous")
        let current = SubtitleSegment(index: 2, start: 2.0, end: 3.0, text: "Current")
        let timelineRows = SubtitleTimelineRows.rows(
            for: [previous, current],
            duration: 4,
            fps: 30,
            includeLeading: false,
            includeTrailing: false
        )

        let farAttachment = SubtitleFrameTrackGestureManager.singleGapAttachmentFrameIfNearOneGapClose(
            source: timelineRows,
            segmentID: current.id,
            edge: .start,
            requestedFrame: 45,
            fps: 30,
            enableMagnetSnapping: true
        )
        let nearAttachment = SubtitleFrameTrackGestureManager.singleGapAttachmentFrameIfNearOneGapClose(
            source: timelineRows,
            segmentID: current.id,
            edge: .start,
            requestedFrame: 33,
            fps: 30,
            enableMagnetSnapping: true
        )

        #expect(farAttachment == nil)
        #expect(nearAttachment == 30)
    }

    @Test func zeroGapAttachmentAcceptsBothExactAdjacentSeams() {
        let previous = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "Previous")
        let current = SubtitleSegment(index: 2, start: 1.0, end: 2.0, text: "Current")
        let next = SubtitleSegment(index: 3, start: 2.0, end: 3.0, text: "Next")
        let subtitles = [previous, current, next]

        let startAttachment = SubtitleFrameTrackGestureManager
            .singleGapAttachmentFrameIfNearOneGapClose(
                source: subtitles,
                segmentID: current.id,
                edge: .start,
                requestedFrame: 33,
                fps: 30
            )
        let endAttachment = SubtitleFrameTrackGestureManager
            .singleGapAttachmentFrameIfNearOneGapClose(
                source: subtitles,
                segmentID: current.id,
                edge: .end,
                requestedFrame: 57,
                fps: 30
            )
        let magnetOff = SubtitleFrameTrackGestureManager
            .singleGapAttachmentFrameIfNearOneGapClose(
                source: subtitles,
                segmentID: current.id,
                edge: .start,
                requestedFrame: 33,
                fps: 30,
                enableMagnetSnapping: false
            )

        #expect(startAttachment == 30)
        #expect(endAttachment == 60)
        #expect(magnetOff == nil)
    }

    @Test func overlappingNeighborsAreNotZeroGapAttachmentTargets() {
        let previous = SubtitleSegment(index: 1, start: 0.0, end: 1.2, text: "Previous")
        let current = SubtitleSegment(index: 2, start: 1.0, end: 2.0, text: "Current")
        let next = SubtitleSegment(index: 3, start: 1.8, end: 3.0, text: "Next")

        let startAttachment = SubtitleFrameTrackGestureManager
            .singleGapAttachmentFrameIfNearOneGapClose(
                source: [previous, current],
                segmentID: current.id,
                edge: .start,
                requestedFrame: 36,
                fps: 30
            )
        let endAttachment = SubtitleFrameTrackGestureManager
            .singleGapAttachmentFrameIfNearOneGapClose(
                source: [current, next],
                segmentID: current.id,
                edge: .end,
                requestedFrame: 54,
                fps: 30
            )

        #expect(startAttachment == nil)
        #expect(endAttachment == nil)
    }

    @Test func zeroGapStartDragSnapsAgainWithoutLiftingAndFinishesWithoutMerge() {
        var finishedTargetFrame: Int?
        var didRequestMergeProposal = false
        let manager = SubtitleFrameTrackGestureManager()
        manager.callbacks = Self.callbacks(
            onFinishSubtitleBoundaryDrag: { _, _, _, targetFrame in
                finishedTargetFrame = targetFrame
            },
            onRequestSubtitleMergeProposal: { _ in
                didRequestMergeProposal = true
            }
        )
        let previous = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "Previous")
        let current = SubtitleSegment(index: 2, start: 1.0, end: 2.0, text: "Current")
        let subtitles = [previous, current]
        let videoState = VideoPresentationState(
            currentTime: 0,
            duration: 3,
            currentFrame: 0,
            totalFrames: 90,
            fps: 30,
            resolution: .zero,
            sourceName: "zero-gap-start.mp4"
        )

        manager.beginBoundaryDrag(
            segmentID: current.id,
            edge: .start,
            behavior: .singleEdge,
            subtitles: subtitles,
            videoState: videoState
        )
        for targetFrame in [40, 40] {
            manager.updateBoundaryDrag(
                segmentID: current.id,
                edge: .start,
                behavior: .singleEdge,
                targetFrame: targetFrame,
                subtitles: subtitles,
                videoState: videoState,
                totalFrames: 90
            )
        }
        #expect(manager.activeBoundaryDragFrame == 40)
        #expect(manager.activeBoundarySnapFeedback == nil)

        for targetFrame in [33, 33] {
            manager.updateBoundaryDrag(
                segmentID: current.id,
                edge: .start,
                behavior: .singleEdge,
                targetFrame: targetFrame,
                subtitles: subtitles,
                videoState: videoState,
                totalFrames: 90
            )
        }
        #expect(manager.activeBoundaryDragFrame == 30)
        #expect(manager.activeBoundarySnapFeedback?.snapFrame == 30)
        #expect(manager.activeBoundarySnapFeedback?.candidateKind == "subtitle")
        #expect(manager.activeBoundaryMergePreview == nil)

        for targetFrame in [40, 40, 32, 32] {
            manager.updateBoundaryDrag(
                segmentID: current.id,
                edge: .start,
                behavior: .singleEdge,
                targetFrame: targetFrame,
                subtitles: subtitles,
                videoState: videoState,
                totalFrames: 90
            )
        }
        #expect(manager.activeBoundaryDragFrame == 30)
        #expect(manager.activeBoundarySnapFeedback?.snapFrame == 30)

        manager.finishBoundaryDrag(
            segmentID: current.id,
            edge: .start,
            behavior: .singleEdge,
            targetFrame: 32,
            subtitles: subtitles,
            videoState: videoState,
            totalFrames: 90
        )

        #expect(finishedTargetFrame == 30)
        #expect(!didRequestMergeProposal)
    }

    @Test func zeroGapEndDragSnapsAgainWithoutLiftingAndFinishesWithoutMerge() {
        var finishedTargetFrame: Int?
        var didRequestMergeProposal = false
        let manager = SubtitleFrameTrackGestureManager()
        manager.callbacks = Self.callbacks(
            onFinishSubtitleBoundaryDrag: { _, _, _, targetFrame in
                finishedTargetFrame = targetFrame
            },
            onRequestSubtitleMergeProposal: { _ in
                didRequestMergeProposal = true
            }
        )
        let current = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "Current")
        let next = SubtitleSegment(index: 2, start: 1.0, end: 2.0, text: "Next")
        let subtitles = [current, next]
        let videoState = VideoPresentationState(
            currentTime: 0,
            duration: 3,
            currentFrame: 0,
            totalFrames: 90,
            fps: 30,
            resolution: .zero,
            sourceName: "zero-gap-end.mp4"
        )

        manager.beginBoundaryDrag(
            segmentID: current.id,
            edge: .end,
            behavior: .singleEdge,
            subtitles: subtitles,
            videoState: videoState
        )
        for targetFrame in [20, 20] {
            manager.updateBoundaryDrag(
                segmentID: current.id,
                edge: .end,
                behavior: .singleEdge,
                targetFrame: targetFrame,
                subtitles: subtitles,
                videoState: videoState,
                totalFrames: 90
            )
        }
        #expect(manager.activeBoundaryDragFrame == 20)
        #expect(manager.activeBoundarySnapFeedback == nil)

        for targetFrame in [27, 27] {
            manager.updateBoundaryDrag(
                segmentID: current.id,
                edge: .end,
                behavior: .singleEdge,
                targetFrame: targetFrame,
                subtitles: subtitles,
                videoState: videoState,
                totalFrames: 90
            )
        }
        #expect(manager.activeBoundaryDragFrame == 30)
        #expect(manager.activeBoundarySnapFeedback?.snapFrame == 30)
        #expect(manager.activeBoundarySnapFeedback?.candidateKind == "subtitle")
        #expect(manager.activeBoundaryMergePreview == nil)

        for targetFrame in [20, 20, 28, 28] {
            manager.updateBoundaryDrag(
                segmentID: current.id,
                edge: .end,
                behavior: .singleEdge,
                targetFrame: targetFrame,
                subtitles: subtitles,
                videoState: videoState,
                totalFrames: 90
            )
        }
        #expect(manager.activeBoundaryDragFrame == 30)
        #expect(manager.activeBoundarySnapFeedback?.snapFrame == 30)

        manager.finishBoundaryDrag(
            segmentID: current.id,
            edge: .end,
            behavior: .singleEdge,
            targetFrame: 28,
            subtitles: subtitles,
            videoState: videoState,
            totalFrames: 90
        )

        #expect(finishedTargetFrame == 30)
        #expect(!didRequestMergeProposal)
    }

    @Test func explicitGapEndDragFarFromBoundaryDoesNotSnapWithoutMergePopup() {
        var finishedTargetFrame: Int?
        var didRequestMergeProposal = false
        let manager = SubtitleFrameTrackGestureManager()
        manager.callbacks = Self.callbacks(
            onFinishSubtitleBoundaryDrag: { _, _, _, targetFrame in
                finishedTargetFrame = targetFrame
            },
            onRequestSubtitleMergeProposal: { _ in
                didRequestMergeProposal = true
            }
        )
        let current = SubtitleSegment(index: 1, start: 18.40, end: 19.60, text: "Current")
        let next = SubtitleSegment(index: 2, start: 20.57, end: 21.50, text: "Next")
        let timelineRows = SubtitleTimelineRows.rows(
            for: [current, next],
            duration: 23.0,
            fps: 100,
            includeLeading: false,
            includeTrailing: false
        )
        let videoState = VideoPresentationState(
            currentTime: 0,
            duration: 23,
            currentFrame: 0,
            totalFrames: 2300,
            fps: 100,
            resolution: .zero,
            sourceName: "single-gap-close.mp4"
        )

        manager.beginBoundaryDrag(
            segmentID: current.id,
            edge: .end,
            behavior: .singleEdge,
            subtitles: timelineRows,
            videoState: videoState
        )
        #expect(manager.boundaryDragContext?.rows.map(\.id) == timelineRows.map(\.id))
        #expect(manager.boundaryDragContext?.ranges.count == timelineRows.count)
        #expect(manager.boundaryDragRealRowsContext?.rows.allSatisfy { !$0.isGap } == true)
        manager.updateBoundaryDrag(
            segmentID: current.id,
            edge: .end,
            behavior: .singleEdge,
            targetFrame: 2100,
            subtitles: timelineRows,
            videoState: videoState,
            totalFrames: 2300,
            enableMagnetSnapping: true
        )

        #expect(manager.activeBoundaryMergePreview == nil)
        #expect(manager.activeBoundaryDragFrame == 2100)

        manager.finishBoundaryDrag(
            segmentID: current.id,
            edge: .end,
            behavior: .singleEdge,
            targetFrame: 2100,
            subtitles: timelineRows,
            videoState: videoState,
            totalFrames: 2300,
            enableMagnetSnapping: true
        )

        #expect(didRequestMergeProposal == false)
        #expect(finishedTargetFrame == 2100)
    }

    @Test func boundaryReleaseWithoutInlineCommitRestoresCanonicalImmediately() {
        var finishedTargetFrame: Int?
        let manager = SubtitleFrameTrackGestureManager()
        let coordinator = SubtitleTimelineCommittedPresentationCoordinator()
        let liveProbe = LivePresentationProbe()
        coordinator.register(liveProbe)
        manager.configureLivePresentationCoordinator(coordinator)
        manager.configureDragPreviewClock()
        manager.callbacks = Self.callbacks(
            onFinishSubtitleBoundaryDrag: { _, _, _, targetFrame in
                finishedTargetFrame = targetFrame
            }
        )
        let current = SubtitleSegment(index: 1, start: 0, end: 1, text: "Current")
        let videoState = VideoPresentationState(
            currentTime: 0,
            duration: 4,
            currentFrame: 0,
            totalFrames: 120,
            fps: 30,
            resolution: .zero,
            sourceName: "terminal-preview.mp4"
        )

        manager.beginBoundaryDrag(
            segmentID: current.id,
            edge: .end,
            behavior: .singleEdge,
            subtitles: [current],
            videoState: videoState
        )
        manager.updateBoundaryDrag(
            segmentID: current.id,
            edge: .end,
            behavior: .singleEdge,
            targetFrame: 45,
            subtitles: [current],
            videoState: videoState,
            totalFrames: 120,
            enableMagnetSnapping: false
        )
        // The delivered input sample must be visible before update returns;
        // a CADisplayLink tick or the terminal release cannot be the publisher.
        #expect(manager.boundaryDragPreviewFrameRanges?[current.id]?.endFrame == 45)
        manager.finishBoundaryDrag(
            segmentID: current.id,
            edge: .end,
            behavior: .singleEdge,
            targetFrame: 45,
            subtitles: [current],
            videoState: videoState,
            totalFrames: 120,
            enableMagnetSnapping: false
        )

        #expect(finishedTargetFrame == 45)
        #expect(manager.activeBoundaryDragKey == nil)
        #expect(!manager.boundaryCommitPreviewAwaitingModel)
        #expect(manager.boundaryDragPreviewFrameRanges == nil)
        #expect(coordinator.latestCommittedPresentation == nil)
    }

    @Test func boundaryReleaseDropsTerminalPreviewInsideInlineCommittedHandoff() {
        let manager = SubtitleFrameTrackGestureManager()
        let coordinator = SubtitleTimelineCommittedPresentationCoordinator()
        let liveProbe = LivePresentationProbe()
        coordinator.register(liveProbe)
        manager.configureLivePresentationCoordinator(coordinator)
        manager.configureDragPreviewClock()
        let current = SubtitleSegment(index: 1, start: 0, end: 1, text: "Current")
        let videoState = VideoPresentationState(
            currentTime: 0,
            duration: 4,
            currentFrame: 0,
            totalFrames: 120,
            fps: 30,
            resolution: .zero,
            sourceName: "inline-terminal-preview.mp4"
        )
        manager.callbacks = Self.callbacks(
            onFinishSubtitleBoundaryDrag: { _, _, _, targetFrame in
                _ = coordinator.publish(
                    SubtitleTimelineCommittedPresentationPacket(
                        revision: 1,
                        mutationID: "subtitle-r1",
                        mutationKind: "timing_only",
                        selectedSegmentID: current.id,
                        createdUptime: ProcessInfo.processInfo.systemUptime,
                        snapshot: TimelineSnapshot(
                            documentVersion: 1,
                            totalFrames: 120,
                            fps: 30,
                            segments: [
                                .init(
                                    id: current.id,
                                    startFrame: 0,
                                    endFrame: targetFrame,
                                    isGap: false,
                                    text: current.text
                                )
                            ],
                            clips: []
                        )
                    )
                )
            }
        )

        manager.beginBoundaryDrag(
            segmentID: current.id,
            edge: .end,
            behavior: .singleEdge,
            subtitles: [current],
            videoState: videoState
        )
        manager.updateBoundaryDrag(
            segmentID: current.id,
            edge: .end,
            behavior: .singleEdge,
            targetFrame: 45,
            subtitles: [current],
            videoState: videoState,
            totalFrames: 120,
            enableMagnetSnapping: false
        )
        manager.finishBoundaryDrag(
            segmentID: current.id,
            edge: .end,
            behavior: .singleEdge,
            targetFrame: 45,
            subtitles: [current],
            videoState: videoState,
            totalFrames: 120,
            enableMagnetSnapping: false
        )

        #expect(!manager.boundaryCommitPreviewAwaitingModel)
        #expect(manager.boundaryDragPreviewFrameRanges == nil)
        #expect(coordinator.latestCommittedPresentation?.revision == 1)
    }

    @Test func finishBoundaryDragAcrossSingleGapToNextSubtitleSnapsWithoutOverwritePopup() {
        // User scenario: extend a subtitle's end past the following silence gap
        // up to the next subtitle. The silence gap must be ignored and the edge
        // must snap-extend to the next subtitle's start — never a 덮치기/overwrite
        // popup. Regression for the release path not mirroring the preview path's
        // single-gap-attachment gating.
        var finishedTargetFrame: Int?
        var finishedEdge: SubtitleBoundaryEdge?
        var didRequestMergeProposal = false
        let manager = SubtitleFrameTrackGestureManager()
        manager.callbacks = Self.callbacks(
            onFinishSubtitleBoundaryDrag: { _, edge, _, targetFrame in
                finishedEdge = edge
                finishedTargetFrame = targetFrame
            },
            onRequestSubtitleMergeProposal: { _ in
                didRequestMergeProposal = true
            }
        )
        let current = SubtitleSegment(index: 1, start: 18.40, end: 19.60, text: "Current")
        let next = SubtitleSegment(index: 2, start: 20.57, end: 21.50, text: "Next")
        let timelineRows = SubtitleTimelineRows.rows(
            for: [current, next],
            duration: 23.0,
            fps: 100,
            includeLeading: false,
            includeTrailing: false
        )
        let videoState = VideoPresentationState(
            currentTime: 0,
            duration: 23,
            currentFrame: 0,
            totalFrames: 2300,
            fps: 100,
            resolution: .zero,
            sourceName: "single-gap-close.mp4"
        )

        manager.beginBoundaryDrag(
            segmentID: current.id,
            edge: .end,
            behavior: .singleEdge,
            subtitles: timelineRows,
            videoState: videoState
        )
        // Release one frame shy of the next subtitle's start (2057), inside the
        // single-gap attachment snap distance.
        manager.updateBoundaryDrag(
            segmentID: current.id,
            edge: .end,
            behavior: .singleEdge,
            targetFrame: 2056,
            subtitles: timelineRows,
            videoState: videoState,
            totalFrames: 2300,
            enableMagnetSnapping: true
        )
        manager.finishBoundaryDrag(
            segmentID: current.id,
            edge: .end,
            behavior: .singleEdge,
            targetFrame: 2056,
            subtitles: timelineRows,
            videoState: videoState,
            totalFrames: 2300,
            enableMagnetSnapping: true
        )

        #expect(didRequestMergeProposal == false)
        #expect(finishedEdge == .end)
        #expect(finishedTargetFrame == 2057)
    }

    @Test func finishBoundaryDragFullyCoveringSubtitleAcrossGapRequestsOverwritePopup() {
        var finishedTargetFrame: Int?
        var requestedProposal: SubtitleSegmentMergeProposal?
        let manager = SubtitleFrameTrackGestureManager()
        let coordinator = SubtitleTimelineCommittedPresentationCoordinator()
        let liveProbe = LivePresentationProbe()
        coordinator.register(liveProbe)
        manager.configureLivePresentationCoordinator(coordinator)
        manager.callbacks = Self.callbacks(
            onFinishSubtitleBoundaryDrag: { _, _, _, targetFrame in
                finishedTargetFrame = targetFrame
            },
            onRequestSubtitleMergeProposal: { proposal in
                requestedProposal = proposal
            }
        )
        let current = SubtitleSegment(index: 1, start: 0, end: 1, text: "Current")
        let next = SubtitleSegment(index: 2, start: 2, end: 3, text: "Next")
        let timelineRows = SubtitleTimelineRows.rows(
            for: [current, next],
            duration: 4,
            fps: 30,
            includeLeading: false,
            includeTrailing: false
        )
        let videoState = VideoPresentationState(
            currentTime: 0,
            duration: 4,
            currentFrame: 0,
            totalFrames: 120,
            fps: 30,
            resolution: .zero,
            sourceName: "overwrite-across-gap.mp4"
        )

        manager.beginBoundaryDrag(
            segmentID: current.id,
            edge: .end,
            behavior: .singleEdge,
            subtitles: timelineRows,
            videoState: videoState
        )
        manager.updateBoundaryDrag(
            segmentID: current.id,
            edge: .end,
            behavior: .singleEdge,
            targetFrame: 90,
            subtitles: timelineRows,
            videoState: videoState,
            totalFrames: 120,
            enableMagnetSnapping: false
        )
        manager.finishBoundaryDrag(
            segmentID: current.id,
            edge: .end,
            behavior: .singleEdge,
            targetFrame: 90,
            subtitles: timelineRows,
            videoState: videoState,
            totalFrames: 120,
            enableMagnetSnapping: false
        )

        #expect(finishedTargetFrame == nil)
        #expect(requestedProposal?.coveredSegmentIDs == [next.id])
        #expect(requestedProposal?.allowsOverwrite == true)
        #expect(liveProbe.phases.last == .mergeProposal)
        #expect(!liveProbe.phases.contains(.cancelled))
    }

    @Test func finishBoundaryDragDoesNotSnapOneFrameOvershootWhenMagnetSnappingIsDisabled() {
        let current = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "Current")
        let next = SubtitleSegment(index: 2, start: 2.0, end: 3.0, text: "Next")
        let timelineRows = SubtitleTimelineRows.rows(
            for: [current, next],
            duration: 3.0,
            fps: 30,
            includeLeading: false,
            includeTrailing: false
        )

        let finalTargetFrame = SubtitleFrameTrackGestureManager.correctedBoundaryDragFinishFrame(
            source: timelineRows,
            segmentID: current.id,
            edge: .end,
            behavior: .singleEdge,
            rawTargetFrame: 61,
            candidateTargetFrame: 62,
            fps: 30,
            totalFrames: 90,
            playheadFrame: 0,
            speechRanges: [],
            enableMagnetSnapping: false,
            magnetSnappingStrengthStep: 0
        )

        #expect(finalTargetFrame == 62)
    }

    @Test func finishBoundaryDragDoesNotAttachPartialNextOverlapWhenMagnetSnappingIsDisabled() {
        let current = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "Current")
        let next = SubtitleSegment(index: 2, start: 2.0, end: 3.0, text: "Next")
        let timelineRows = SubtitleTimelineRows.rows(
            for: [current, next],
            duration: 3.0,
            fps: 30,
            includeLeading: false,
            includeTrailing: false
        )

        let finalTargetFrame = SubtitleFrameTrackGestureManager.correctedBoundaryDragFinishFrame(
            source: timelineRows,
            segmentID: current.id,
            edge: .end,
            behavior: .singleEdge,
            rawTargetFrame: 75,
            candidateTargetFrame: 76,
            fps: 30,
            totalFrames: 90,
            playheadFrame: 0,
            speechRanges: [],
            enableMagnetSnapping: false,
            magnetSnappingStrengthStep: 0
        )

        #expect(finalTargetFrame == 76)
    }

    @Test func finishBoundaryDragDoesNotAttachPartialPreviousOverlapWhenMagnetSnappingIsDisabled() {
        let previous = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "Previous")
        let current = SubtitleSegment(index: 2, start: 2.0, end: 3.0, text: "Current")
        let timelineRows = SubtitleTimelineRows.rows(
            for: [previous, current],
            duration: 3.0,
            fps: 30,
            includeLeading: false,
            includeTrailing: false
        )

        let finalTargetFrame = SubtitleFrameTrackGestureManager.correctedBoundaryDragFinishFrame(
            source: timelineRows,
            segmentID: current.id,
            edge: .start,
            behavior: .singleEdge,
            rawTargetFrame: 15,
            candidateTargetFrame: 14,
            fps: 30,
            totalFrames: 90,
            playheadFrame: 0,
            speechRanges: [],
            enableMagnetSnapping: false,
            magnetSnappingStrengthStep: 0
        )

        #expect(finalTargetFrame == 14)
    }

    @Test func segmentMoveReordersBeforePreviousSubtitleAndPreviewsMovedBox() {
        let manager = SubtitleFrameTrackGestureManager()
        let previous = SubtitleSegment(index: 1, start: 0.0, end: 2.0, text: "Previous")
        let current = SubtitleSegment(index: 2, start: 3.0, end: 4.0, text: "Current")
        let videoState = VideoPresentationState(
            currentTime: 0,
            duration: 3,
            currentFrame: 0,
            totalFrames: 90,
            fps: 30,
            resolution: .zero,
            sourceName: "short.mp4"
        )

        manager.beginSegmentMove(segmentID: current.id, subtitles: [previous, current], videoState: videoState)
        let previewStart = manager.updateSegmentMove(
            segmentID: current.id,
            targetStartFrame: 30,
            subtitles: [previous, current],
            videoState: videoState,
            totalFrames: 90,
            enableMagnetSnapping: false
        )

        #expect(previewStart == 0)
        #expect(manager.segmentMoveInsertionCursorFrame == 30)
        #expect(manager.segmentMoveInsertionCursorRange?.startFrame == 30)
        #expect(manager.segmentMoveInsertionCursorRange?.endFrame == 60)

        manager.cancelSegmentMove()

        #expect(manager.segmentMoveInsertionCursorFrame == nil)
        #expect(manager.segmentMoveInsertionCursorRange == nil)
    }

    @Test func segmentMoveUsesTrailingInsertionCursorWhenDraggingRight() {
        let manager = SubtitleFrameTrackGestureManager()
        let current = SubtitleSegment(index: 1, start: 1.0, end: 2.0, text: "Current")
        let videoState = VideoPresentationState(
            currentTime: 0,
            duration: 4,
            currentFrame: 0,
            totalFrames: 120,
            fps: 30,
            resolution: .zero,
            sourceName: "short.mp4"
        )

        manager.beginSegmentMove(segmentID: current.id, subtitles: [current], videoState: videoState)
        let previewStart = manager.updateSegmentMove(
            segmentID: current.id,
            targetStartFrame: 60,
            subtitles: [current],
            videoState: videoState,
            totalFrames: 120,
            enableMagnetSnapping: false
        )

        #expect(previewStart == 60)
        #expect(manager.segmentMoveInsertionCursorFrame == 90)
        #expect(manager.segmentMoveInsertionCursorRange?.startFrame == 60)
        #expect(manager.segmentMoveInsertionCursorRange?.endFrame == 90)
    }

    @Test func segmentMoveShowsSubtitleSnapGuideWhenReorderingLeftWithMagnet() {
        let manager = SubtitleFrameTrackGestureManager()
        let previous = SubtitleSegment(index: 1, start: 0.0, end: 2.0, text: "Previous")
        let current = SubtitleSegment(index: 2, start: 3.0, end: 4.0, text: "Current")
        let videoState = VideoPresentationState(
            currentTime: 0,
            duration: 4,
            currentFrame: 0,
            totalFrames: 120,
            fps: 30,
            resolution: .zero,
            sourceName: "short.mp4"
        )

        manager.beginSegmentMove(segmentID: current.id, subtitles: [previous, current], videoState: videoState)
        _ = manager.updateSegmentMove(
            segmentID: current.id,
            targetStartFrame: 30,
            subtitles: [previous, current],
            videoState: videoState,
            totalFrames: 120,
            enableMagnetSnapping: true
        )

        #expect(manager.activeBoundarySnapFeedback?.candidateKind == "subtitle")
    }

    @Test func segmentMoveLeftGuideUsesImmediatePreviousSubtitleBoundary() {
        let manager = SubtitleFrameTrackGestureManager()
        let first = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "First")
        let second = SubtitleSegment(index: 2, start: 1.0, end: 2.0, text: "Second")
        let third = SubtitleSegment(index: 3, start: 2.0, end: 3.0, text: "Third")
        let moving = SubtitleSegment(index: 4, start: 3.0, end: 4.0, text: "Moving")
        let subtitles = [first, second, third, moving]
        let videoState = VideoPresentationState(
            currentTime: 0,
            duration: 6,
            currentFrame: 0,
            totalFrames: 180,
            fps: 30,
            resolution: .zero,
            sourceName: "short.mp4"
        )

        manager.beginSegmentMove(segmentID: moving.id, subtitles: subtitles, videoState: videoState)
        let previewStart = manager.updateSegmentMove(
            segmentID: moving.id,
            targetStartFrame: 59,
            subtitles: subtitles,
            videoState: videoState,
            totalFrames: 180,
            enableMagnetSnapping: true
        )

        let previewRanges = manager.boundaryDragPreviewFrameRanges ?? [:]
        #expect(previewStart == 60)
        #expect(previewRanges[moving.id]?.startFrame == 60)
        #expect(previewRanges[moving.id]?.endFrame == 90)
        #expect(previewRanges[third.id]?.startFrame == 90)
        #expect(manager.segmentMoveInsertionCursorFrame == 60)
        #expect(manager.segmentMoveInsertionCursorRange?.startFrame == 60)
        #expect(manager.segmentMoveInsertionCursorRange?.endFrame == 90)
        #expect(manager.activeBoundarySnapFeedback?.edge == .start)
        #expect(manager.activeBoundarySnapFeedback?.snapFrame == 60)
        #expect(manager.activeBoundarySnapFeedback?.candidateKind == "subtitle")
    }

    @Test func segmentMoveLeftGuideUsesCoveredRowEndInsteadOfNearestStartBoundary() {
        let manager = SubtitleFrameTrackGestureManager()
        let okay = SubtitleSegment(index: 1, start: 0.43, end: 1.50, text: "Okay")
        let here78 = SubtitleSegment(index: 2, start: 1.50, end: 2.77, text: "Here 78")
        let seventyEight = SubtitleSegment(index: 3, start: 2.77, end: 4.27, text: "78")
        let moving = SubtitleSegment(index: 4, start: 4.27, end: 6.71, text: "Moving")
        let subtitles = [okay, here78, seventyEight, moving]
        let videoState = VideoPresentationState(
            currentTime: 0,
            duration: 9,
            currentFrame: 0,
            totalFrames: 900,
            fps: 100,
            resolution: .zero,
            sourceName: "short.mp4"
        )

        manager.beginSegmentMove(segmentID: moving.id, subtitles: subtitles, videoState: videoState)
        _ = manager.updateSegmentMove(
            segmentID: moving.id,
            targetStartFrame: 200,
            subtitles: subtitles,
            videoState: videoState,
            totalFrames: 900,
            enableMagnetSnapping: true
        )

        #expect(manager.segmentMoveInsertionCursorFrame == 277)
        #expect(manager.segmentMoveInsertionCursorRange?.startFrame == 277)
        #expect(manager.activeBoundarySnapFeedback?.snapFrame == 277)
    }

    @Test func segmentMoveRightGuideUsesCoveredRowEndInsteadOfNearestStartBoundary() {
        let manager = SubtitleFrameTrackGestureManager()
        let previous = SubtitleSegment(index: 1, start: 8.21, end: 10.62, text: "Previous")
        let moving = SubtitleSegment(index: 2, start: 10.62, end: 11.89, text: "Moving")
        let next = SubtitleSegment(index: 3, start: 11.89, end: 14.19, text: "Next")
        let tail = SubtitleSegment(index: 4, start: 14.19, end: 16.36, text: "Tail")
        let subtitles = [previous, moving, next, tail]
        let videoState = VideoPresentationState(
            currentTime: 0,
            duration: 18,
            currentFrame: 0,
            totalFrames: 1800,
            fps: 100,
            resolution: .zero,
            sourceName: "short.mp4"
        )

        manager.beginSegmentMove(segmentID: moving.id, subtitles: subtitles, videoState: videoState)
        _ = manager.updateSegmentMove(
            segmentID: moving.id,
            targetStartFrame: 1103,
            subtitles: subtitles,
            videoState: videoState,
            totalFrames: 1800,
            enableMagnetSnapping: true
        )

        #expect(manager.segmentMoveInsertionCursorFrame == 1419)
        #expect(manager.segmentMoveInsertionCursorRange?.startFrame == 1292)
        #expect(manager.segmentMoveInsertionCursorRange?.endFrame == 1419)
        #expect(manager.activeBoundarySnapFeedback?.snapFrame == 1419)
    }

    @Test func boundaryArrowMoveRightGuideUsesCoveredRowEndInsteadOfInternalFrame() {
        let manager = SubtitleFrameTrackGestureManager()
        let previous = SubtitleSegment(index: 1, start: 8.21, end: 10.62, text: "Previous")
        let moving = SubtitleSegment(index: 2, start: 10.62, end: 11.89, text: "Moving")
        let next = SubtitleSegment(index: 3, start: 11.89, end: 14.19, text: "Next")
        let tail = SubtitleSegment(index: 4, start: 14.19, end: 16.36, text: "Tail")
        let subtitles = [previous, moving, next, tail]
        let videoState = VideoPresentationState(
            currentTime: 0,
            duration: 18,
            currentFrame: 0,
            totalFrames: 1800,
            fps: 100,
            resolution: .zero,
            sourceName: "short.mp4"
        )

        manager.beginBoundaryDrag(
            segmentID: moving.id,
            edge: .end,
            behavior: .singleEdgeMove,
            subtitles: subtitles,
            videoState: videoState
        )
        manager.updateBoundaryDrag(
            segmentID: moving.id,
            edge: .end,
            behavior: .singleEdgeMove,
            targetFrame: 1300,
            subtitles: subtitles,
            videoState: videoState,
            totalFrames: 1800,
            enableMagnetSnapping: true
        )

        #expect(manager.segmentMoveInsertionCursorFrame == 1419)
        #expect(manager.segmentMoveInsertionCursorRange?.startFrame == 1292)
        #expect(manager.segmentMoveInsertionCursorRange?.endFrame == 1419)
    }

    @Test func segmentMoveRightFinishCommitsDisplayedCursorStart() {
        let manager = SubtitleFrameTrackGestureManager()
        let moving = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "Moving")
        let next = SubtitleSegment(index: 2, start: 1.0, end: 2.0, text: "Next")
        let tail = SubtitleSegment(index: 3, start: 2.0, end: 3.0, text: "Tail")
        let subtitles = [moving, next, tail]
        let videoState = VideoPresentationState(
            currentTime: 0,
            duration: 5,
            currentFrame: 0,
            totalFrames: 150,
            fps: 30,
            resolution: .zero,
            sourceName: "short.mp4"
        )
        var finishedSegmentID: UUID?
        var finishedTargetStartFrame: Int?
        manager.configureCallbacks(Self.callbacks(
            onFinishSubtitleSegmentMove: { segmentID, targetStartFrame in
                finishedSegmentID = segmentID
                finishedTargetStartFrame = targetStartFrame
            }
        ))

        manager.beginSegmentMove(segmentID: moving.id, subtitles: subtitles, videoState: videoState)
        _ = manager.updateSegmentMove(
            segmentID: moving.id,
            targetStartFrame: 31,
            subtitles: subtitles,
            videoState: videoState,
            totalFrames: 150,
            enableMagnetSnapping: true
        )
        #expect(manager.segmentMoveInsertionCursorFrame == 60)
        manager.finishSegmentMove(
            segmentID: moving.id,
            targetStartFrame: 31,
            subtitles: subtitles,
            videoState: videoState,
            totalFrames: 150,
            enableMagnetSnapping: true
        )

        #expect(finishedSegmentID == moving.id)
        #expect(finishedTargetStartFrame == 30)
    }

    @Test func segmentMoveExactSelfSnapStaysAtCurrentRangeAndPublishesNoDelta() {
        let manager = SubtitleFrameTrackGestureManager()
        let previous = SubtitleSegment(
            index: 597,
            start: 92_700.0 / 60.0,
            end: 92_786.0 / 60.0,
            text: "Previous"
        )
        let moving = SubtitleSegment(
            index: 598,
            start: 92_786.0 / 60.0,
            end: 92_939.0 / 60.0,
            text: "Moving"
        )
        let next = SubtitleSegment(
            index: 599,
            start: 92_939.0 / 60.0,
            end: 93_060.0 / 60.0,
            text: "Next"
        )
        let subtitles = [previous, moving, next]
        let videoState = VideoPresentationState(
            currentTime: 0,
            duration: 203_110.0 / 60.0,
            currentFrame: 92_786,
            totalFrames: 203_110,
            fps: 60,
            resolution: .zero,
            sourceName: "device-log-183253.mp4"
        )
        var finishedTargetStartFrame: Int?
        manager.configureCallbacks(Self.callbacks(
            onFinishSubtitleSegmentMove: { _, targetStartFrame in
                finishedTargetStartFrame = targetStartFrame
            }
        ))

        manager.beginSegmentMove(
            segmentID: moving.id,
            subtitles: subtitles,
            videoState: videoState
        )
        let previewStart = manager.updateSegmentMove(
            segmentID: moving.id,
            targetStartFrame: 92_786,
            subtitles: subtitles,
            videoState: videoState,
            totalFrames: 203_110,
            enableMagnetSnapping: true
        )

        #expect(previewStart == 92_786)
        #expect(manager.boundaryDragPreviewFrameRanges?.isEmpty == true)
        #expect(manager.lastSegmentMoveResolution?.resolution.movedFrameRanges.count == 1)
        #expect(manager.lastSegmentMoveResolution?.resolution.movedFrameRanges[moving.id]?.startFrame == 92_786)

        manager.finishSegmentMove(
            segmentID: moving.id,
            targetStartFrame: 92_786,
            subtitles: subtitles,
            videoState: videoState,
            totalFrames: 203_110,
            enableMagnetSnapping: true
        )

        #expect(finishedTargetStartFrame == 92_786)
    }

    @Test func reorderMovedAwayThenBackRestoresOriginalPreviewBeforeNoOpRelease() throws {
        func verifyReturn(
            moving: SubtitleSegment,
            source: [SubtitleSegment],
            sourceName: String
        ) throws {
            let originalRange = FrameClockSync.segmentFrameRange(
                for: moving,
                fps: 30
            )
            let manager = SubtitleFrameTrackGestureManager()
            let coordinator = SubtitleTimelineCommittedPresentationCoordinator()
            let probe = LivePresentationProbe()
            coordinator.register(probe)
            manager.configureLivePresentationCoordinator(coordinator)
            var finishedTargets: [Int] = []
            var cancelledIDs: [UUID] = []
            manager.configureCallbacks(Self.callbacks(
                onFinishSubtitleSegmentMove: { _, frame in
                    finishedTargets.append(frame)
                },
                onCancelSubtitleSegmentMove: { id in
                    cancelledIDs.append(id)
                }
            ))
            let videoState = VideoPresentationState(
                currentTime: 0,
                duration: 4,
                currentFrame: originalRange.lowerBound,
                totalFrames: 120,
                fps: 30,
                resolution: .zero,
                sourceName: sourceName
            )

            manager.beginSegmentLongPressMerge(
                segmentID: moving.id,
                subtitles: source,
                videoState: videoState,
                inputRoute: "per_block_overlay"
            )
            _ = manager.updateSegmentLongPressMerge(
                segmentID: moving.id,
                translationX: 40,
                targetFrame: 60,
                subtitles: source,
                videoState: videoState,
                totalFrames: 120,
                enableMagnetSnapping: false
            )
            #expect(
                manager.boundaryDragPreviewFrameRanges?[moving.id]?
                    .startFrame == 60
            )

            _ = manager.updateSegmentLongPressMerge(
                segmentID: moving.id,
                translationX: 0,
                targetFrame: originalRange.lowerBound,
                subtitles: source,
                videoState: videoState,
                totalFrames: 120,
                enableMagnetSnapping: false
            )

            let returnedPacket = try #require(probe.livePackets.last)
            #expect(returnedPacket.phase == .changed)
            #expect(returnedPacket.visualKind == .segmentReorder)
            #expect(returnedPacket.selectedSegmentID == moving.id)
            #expect(returnedPacket.frameRanges.isEmpty)
            #expect(manager.boundaryDragPreviewFrameRanges?.isEmpty == true)

            manager.finishSegmentLongPressMerge(
                segmentID: moving.id,
                translationX: 0,
                targetFrame: originalRange.lowerBound,
                subtitles: source,
                videoState: videoState,
                totalFrames: 120,
                enableMagnetSnapping: false
            )

            #expect(finishedTargets.isEmpty)
            #expect(cancelledIDs == [moving.id])
            #expect(probe.livePackets.last?.phase == .cancelled)
            #expect(manager.activeSegmentLongPressSelectionAction == nil)
            #expect(manager.boundaryDragPreviewFrameRanges == nil)
            #expect(manager.liveWholeSegmentMoveReplacementSegmentIDs.isEmpty)
        }

        let first = SubtitleSegment(
            index: 1,
            start: 0,
            end: 1,
            text: "First"
        )
        let real = SubtitleSegment(
            index: 2,
            start: 1,
            end: 2,
            text: "Returning real subtitle"
        )
        let gap = SubtitleTimelineRows.silenceSegment(
            startFrame: 30,
            endFrame: 60,
            fps: 30,
            index: 2
        )
        let last = SubtitleSegment(
            index: 3,
            start: 2,
            end: 3,
            text: "Last"
        )

        try verifyReturn(
            moving: real,
            source: [first, real, last],
            sourceName: "real-return.mp4"
        )
        try verifyReturn(
            moving: gap,
            source: [first, gap, last],
            sourceName: "silence-return.mp4"
        )
    }

    @Test func segmentMoveFinishRecomputesWhenTerminalFrameDiffersFromCachedPreview() {
        let manager = SubtitleFrameTrackGestureManager()
        let okay = SubtitleSegment(index: 1, start: 0.43, end: 1.50, text: "Okay")
        let moving = SubtitleSegment(index: 2, start: 1.50, end: 3.77, text: "Moving")
        let here78 = SubtitleSegment(index: 3, start: 3.77, end: 5.04, text: "Here 78")
        let seventyEight = SubtitleSegment(index: 4, start: 5.04, end: 6.71, text: "78")
        let subtitles = [okay, moving, here78, seventyEight]
        let videoState = VideoPresentationState(
            currentTime: 0,
            duration: 8,
            currentFrame: 0,
            totalFrames: 800,
            fps: 100,
            resolution: .zero,
            sourceName: "move-finish.mp4"
        )
        var finishedTargetStartFrame: Int?
        manager.configureCallbacks(Self.callbacks(
            onFinishSubtitleSegmentMove: { _, targetStartFrame in
                finishedTargetStartFrame = targetStartFrame
            }
        ))

        manager.beginSegmentMove(segmentID: moving.id, subtitles: subtitles, videoState: videoState)
        let previewStart = manager.updateSegmentMove(
            segmentID: moving.id,
            targetStartFrame: 277,
            subtitles: subtitles,
            videoState: videoState,
            totalFrames: 800,
            enableMagnetSnapping: true
        )

        #expect(previewStart == 277)
        #expect(manager.segmentMoveInsertionCursorFrame == 504)

        manager.finishSegmentMove(
            segmentID: moving.id,
            targetStartFrame: 361,
            subtitles: subtitles,
            videoState: videoState,
            totalFrames: 800,
            enableMagnetSnapping: true
        )

        // The release frame is a new terminal sample. Its cache key differs
        // from the preview, so the exact release resolution is committed after
        // being synchronously published as the terminal preview.
        #expect(finishedTargetStartFrame == 444)
    }

    @Test func segmentMoveRejectsCoordinateSpaceJumpDuringPreviewAndRelease() {
        let manager = SubtitleFrameTrackGestureManager()
        let previous = SubtitleSegment(index: 637, start: 1_670.0, end: 1_672.0, text: "Previous")
        let moving = SubtitleSegment(
            index: 638,
            start: 100_376.0 / 60.0,
            end: 100_488.0 / 60.0,
            text: "Moving"
        )
        let next = SubtitleSegment(index: 639, start: 1_676.0, end: 1_678.0, text: "Next")
        let subtitles = [previous, moving, next]
        let videoState = VideoPresentationState(
            currentTime: 0,
            duration: 203_110.0 / 60.0,
            currentFrame: 0,
            totalFrames: 203_110,
            fps: 60,
            resolution: .zero,
            sourceName: "device-log-174720.mp4"
        )
        var finishedTargetStartFrame: Int?
        manager.configureCallbacks(Self.callbacks(
            onFinishSubtitleSegmentMove: { _, targetStartFrame in
                finishedTargetStartFrame = targetStartFrame
            }
        ))

        manager.beginSegmentMove(
            segmentID: moving.id,
            subtitles: subtitles,
            videoState: videoState
        )
        _ = manager.updateSegmentMove(
            segmentID: moving.id,
            targetStartFrame: 100_375,
            subtitles: subtitles,
            videoState: videoState,
            totalFrames: 203_110,
            enableMagnetSnapping: true
        )
        let acceptedPreviewRange = manager.segmentMoveInsertionCursorRange
        let previewAfterJump = manager.updateSegmentMove(
            segmentID: moving.id,
            targetStartFrame: 200_778,
            subtitles: subtitles,
            videoState: videoState,
            totalFrames: 203_110,
            enableMagnetSnapping: true
        )

        #expect(manager.lastSegmentMoveTargetStartFrame == 100_375)
        #expect(manager.segmentMoveTargetStartFrameSpan?.lowerBound == 100_375)
        #expect(manager.segmentMoveTargetStartFrameSpan?.upperBound == 100_376)
        #expect(manager.segmentMoveInsertionCursorRange == acceptedPreviewRange)
        #expect(previewAfterJump < 200_000)

        manager.finishSegmentMove(
            segmentID: moving.id,
            targetStartFrame: 301_110,
            subtitles: subtitles,
            videoState: videoState,
            totalFrames: 203_110,
            enableMagnetSnapping: true
        )

        #expect((finishedTargetStartFrame ?? Int.max) < 200_000)
    }

    @Test func segmentMoveSuppressesGapBoundarySnapAndKeepsDraggedPreview() {
        let manager = SubtitleFrameTrackGestureManager()
        let moving = SubtitleSegment(index: 1, start: 2.0, end: 3.0, text: "Moving")
        let gap = SubtitleTimelineRows.silenceSegment(
            startFrame: 90,
            endFrame: 150,
            fps: 30,
            index: 2
        )
        let videoState = VideoPresentationState(
            currentTime: 0,
            duration: 6,
            currentFrame: 0,
            totalFrames: 180,
            fps: 30,
            resolution: .zero,
            sourceName: "short.mp4"
        )

        manager.beginSegmentMove(segmentID: moving.id, subtitles: [moving, gap], videoState: videoState)
        let previewStart = manager.updateSegmentMove(
            segmentID: moving.id,
            targetStartFrame: 91,
            subtitles: [moving, gap],
            videoState: videoState,
            totalFrames: 180,
            enableMagnetSnapping: true
        )

        #expect(previewStart == 91)
        #expect(manager.activeBoundarySnapFeedback == nil)
        #expect(manager.segmentMoveSuppressesGapCandidateAttachment)
        #expect(manager.segmentMoveInsertionCursorFrame == 121)
        #expect(manager.segmentMoveInsertionCursorRange?.startFrame == 91)
        #expect(manager.segmentMoveInsertionCursorRange?.endFrame == 121)
    }

    @Test func directTouchSegmentMoveStaysFingerAnchoredAcrossSilenceAndInsertionSlots() {
        let manager = SubtitleFrameTrackGestureManager()
        let coordinator = SubtitleTimelineCommittedPresentationCoordinator()
        let probe = LivePresentationProbe()
        coordinator.register(probe)
        manager.configureLivePresentationCoordinator(coordinator)
        var committedTargets: [Int] = []
        manager.configureCallbacks(Self.callbacks(
            onFinishSubtitleSegmentMove: { _, frame in
                committedTargets.append(frame)
            }
        ))
        let moving = SubtitleSegment(index: 1, start: 2.0, end: 3.0, text: "Moving")
        let gap = SubtitleTimelineRows.silenceSegment(
            startFrame: 90,
            endFrame: 150,
            fps: 30,
            index: 2
        )
        let trailing = SubtitleSegment(index: 3, start: 5.0, end: 6.0, text: "Trailing")
        let rows = [moving, gap, trailing]
        let videoState = VideoPresentationState(
            currentTime: 0,
            duration: 7,
            currentFrame: 0,
            totalFrames: 210,
            fps: 30,
            resolution: .zero,
            sourceName: "finger-anchor-silence.mp4"
        )

        manager.beginSegmentLongPressMerge(
            segmentID: moving.id,
            subtitles: rows,
            videoState: videoState,
            inputRoute: "test",
            dragScreenX: 70,
            contentWidth: 210,
            totalFrames: 210,
            contentOffsetX: 0,
            pinsMidpointToPlayhead: false
        )

        let silenceTarget = manager.updateSegmentLongPressMerge(
            segmentID: moving.id,
            translationX: 40,
            targetFrame: nil,
            subtitles: rows,
            videoState: videoState,
            totalFrames: 210,
            enableMagnetSnapping: true,
            contentOffsetX: 0
        )
        #expect(silenceTarget == 100)
        #expect(manager.boundaryDragPreviewFrameRanges?[moving.id]?.startFrame == 100)
        #expect(manager.boundaryDragPreviewFrameRanges?[moving.id]?.endFrame == 130)
        #expect(
            manager.segmentMoveInsertionCursorRange
                != manager.boundaryDragPreviewFrameRanges?[moving.id]
        )
        let silenceDiagnostic = manager.lastSegmentMoveInputDiagnostic
        #expect(silenceDiagnostic?.movingSegmentID == moving.id)
        #expect(silenceDiagnostic?.rawTargetStartFrame == 100)
        #expect(silenceDiagnostic?.acceptedTargetStartFrame == 100)
        #expect(silenceDiagnostic?.fingerScreenX == 110)
        #expect(silenceDiagnostic?.grabOffsetFrames == 10)
        #expect(silenceDiagnostic?.liftedRange == SubtitleBoundaryFrameRange(
            startFrame: 100,
            endFrame: 130
        ))
        #expect(silenceDiagnostic?.destinationIndex == 1)
        #expect(silenceDiagnostic?.crossedRowKind == "gap")
        #expect(silenceDiagnostic?.crossedSubtitleCount == 0)
        #expect(silenceDiagnostic?.crossedGapCount == 1)
        #expect(silenceDiagnostic?.presentationRevision == 2)
        #expect(silenceDiagnostic?.liveGeneration == probe.livePackets.last?.generation)

        let afterSilenceTarget = manager.updateSegmentLongPressMerge(
            segmentID: moving.id,
            translationX: 90,
            targetFrame: nil,
            subtitles: rows,
            videoState: videoState,
            totalFrames: 210,
            enableMagnetSnapping: true,
            contentOffsetX: 0
        )
        #expect(afterSilenceTarget == 150)
        #expect(manager.boundaryDragPreviewFrameRanges?[moving.id]?.startFrame == 150)
        #expect(manager.boundaryDragPreviewFrameRanges?[moving.id]?.endFrame == 180)

        manager.finishSegmentLongPressMerge(
            segmentID: moving.id,
            translationX: 90,
            targetFrame: nil,
            subtitles: rows,
            videoState: videoState,
            totalFrames: 210,
            contentOffsetX: 0
        )
        #expect(committedTargets == [150])
    }

    @Test func directTouchSegmentMoveKeepsItsGrabPointAcrossZoomAndReversal() throws {
        let moving = SubtitleSegment(
            index: 1,
            start: 2,
            end: 3,
            text: "Moving"
        )
        let gap = SubtitleTimelineRows.silenceSegment(
            startFrame: 90,
            endFrame: 150,
            fps: 30,
            index: 2
        )
        let trailing = SubtitleSegment(
            index: 3,
            start: 5,
            end: 6,
            text: "Trailing"
        )
        let rows = [moving, gap, trailing]
        let videoState = VideoPresentationState(
            currentTime: 0,
            duration: 8,
            currentFrame: 0,
            totalFrames: 240,
            fps: 30,
            resolution: .zero,
            sourceName: "finger-anchor-zoom.mp4"
        )

        for enablesMagnetSnapping in [false, true] {
            let manager = SubtitleFrameTrackGestureManager()
            let coordinator = SubtitleTimelineCommittedPresentationCoordinator()
            let probe = LivePresentationProbe()
            coordinator.register(probe)
            manager.configureLivePresentationCoordinator(coordinator)
            manager.beginSegmentLongPressMerge(
                segmentID: moving.id,
                subtitles: rows,
                videoState: videoState,
                inputRoute: "test",
                dragScreenX: 70,
                contentWidth: 240,
                totalFrames: 240,
                contentOffsetX: 0,
                pinsMidpointToPlayhead: false
            )
            #expect(manager.segmentMoveGrabOffsetFrames == 10)

            let zoomedRightWidth: CGFloat = 480
            let rightFingerX: CGFloat = 100
            let rightOffsetX: CGFloat = -100
            let rightTarget = manager.updateSegmentLongPressMerge(
                segmentID: moving.id,
                translationX: 30,
                targetFrame: nil,
                subtitles: rows,
                videoState: videoState,
                totalFrames: 240,
                enableMagnetSnapping: enablesMagnetSnapping,
                contentWidth: zoomedRightWidth,
                contentOffsetX: rightOffsetX
            )
            let rightRange = try #require(
                manager.boundaryDragPreviewFrameRanges?[moving.id]
            )
            #expect(rightTarget == 90)
            #expect(rightRange == SubtitleBoundaryFrameRange(
                startFrame: 90,
                endFrame: 120
            ))
            let rightPacket = try #require(probe.livePackets.last)
            #expect(rightPacket.selectedSegmentID == moving.id)
            #expect(rightPacket.frameRanges[moving.id] == rightRange)
            let rightGrabX = TimelineFrameXTransform(
                contentWidth: zoomedRightWidth,
                totalFrames: 240
            ).contentX(forFrame: rightRange.startFrame + 10) + rightOffsetX
            #expect(abs(rightGrabX - rightFingerX) < 0.001)

            let zoomedLeftWidth: CGFloat = 360
            let leftFingerX: CGFloat = 30
            let leftOffsetX: CGFloat = -30
            let leftTarget = manager.updateSegmentLongPressMerge(
                segmentID: moving.id,
                translationX: -40,
                targetFrame: nil,
                subtitles: rows,
                videoState: videoState,
                totalFrames: 240,
                enableMagnetSnapping: enablesMagnetSnapping,
                contentWidth: zoomedLeftWidth,
                contentOffsetX: leftOffsetX
            )
            let leftRange = try #require(
                manager.boundaryDragPreviewFrameRanges?[moving.id]
            )
            #expect(leftTarget == 30)
            #expect(leftRange == SubtitleBoundaryFrameRange(
                startFrame: 30,
                endFrame: 60
            ))
            let leftPacket = try #require(probe.livePackets.last)
            #expect(leftPacket.selectedSegmentID == moving.id)
            #expect(leftPacket.frameRanges[moving.id] == leftRange)
            let leftGrabX = TimelineFrameXTransform(
                contentWidth: zoomedLeftWidth,
                totalFrames: 240
            ).contentX(forFrame: leftRange.startFrame + 10) + leftOffsetX
            #expect(abs(leftGrabX - leftFingerX) < 0.001)
            #expect(manager.segmentMoveGrabOffsetFrames == 10)

            manager.cancelSegmentLongPressMerge(segmentID: moving.id)
            #expect(manager.boundaryDragPreviewFrameRanges == nil)
        }
    }

    @Test func wholeSegmentMoveIndexedDestinationMatchesPairedOracle() throws {
        let fps = 30.0
        let rows = [
            SubtitleTimelineRows.silenceSegment(
                startFrame: 0,
                endFrame: 15,
                fps: fps,
                index: 1
            ),
            SubtitleSegment(index: 2, start: 0.5, end: 1.5, text: "First"),
            SubtitleTimelineRows.silenceSegment(
                startFrame: 45,
                endFrame: 60,
                fps: fps,
                index: 3
            ),
            SubtitleSegment(index: 4, start: 2, end: 3, text: "Moving"),
            SubtitleSegment(index: 5, start: 3, end: 4, text: "Trailing"),
            SubtitleTimelineRows.silenceSegment(
                startFrame: 120,
                endFrame: 140,
                fps: fps,
                index: 6
            ),
            SubtitleSegment(
                index: 7,
                start: 140.0 / fps,
                end: 170.0 / fps,
                text: "Last"
            )
        ]
        let context = SubtitleBoundaryAdjustment.dragContext(
            from: rows,
            fps: fps,
            totalFrames: 180
        )
        let targetFrames = [0, 14, 15, 44, 45, 59, 60, 89, 90, 119, 120, 139, 140, 170, 180]

        for row in context.rows {
            let movingIndex = try #require(context.rowIndexByID[row.id])
            let movingRange = try #require(context.ranges[row.id])
            let index = SubtitleSegmentMoveBoundaryIndex(
                context: context,
                excluding: row.id
            )
            for targetFrame in targetFrames {
                let expectedDestination = SubtitleBoundaryAdjustment
                    .finishedWholeSegmentMoveInsertionIndex(
                        rows: context.rows,
                        ranges: context.ranges,
                        movingIndex: movingIndex,
                        targetStartFrame: targetFrame
                    )
                #expect(
                    index.destinationIndex(
                        targetStartFrame: targetFrame,
                        originalStartFrame: movingRange.startFrame
                    ) == expectedDestination
                )
                #expect(
                    index.suppressesGapAttachment(
                        targetStartFrame: targetFrame,
                        originalStartFrame: movingRange.startFrame
                    ) == SubtitleBoundaryAdjustment.shouldSuppressGapCandidateSnap(
                        from: context.rows,
                        ranges: context.ranges,
                        segmentID: row.id,
                        targetStartFrame: targetFrame
                    )
                )
            }
        }
    }

    @Test func directTouchSegmentMoveKeepsItsAnchorThroughZoomAndEdgeScroll() throws {
        let moving = SubtitleSegment(
            index: 1,
            start: 2,
            end: 3,
            text: "Zoomed edge scroll"
        )
        let videoState = VideoPresentationState(
            currentTime: 2,
            duration: 20,
            currentFrame: 20,
            totalFrames: 200,
            fps: 10,
            resolution: .zero,
            sourceName: "zoomed-edge-scroll.mp4"
        )
        let manager = SubtitleFrameTrackGestureManager()
        var finishedTargetFrame: Int?
        manager.configureCallbacks(
            Self.callbacks(
                onFinishSubtitleSegmentMove: { _, frame in
                    finishedTargetFrame = frame
                }
            )
        )
        manager.beginSegmentLongPressMerge(
            segmentID: moving.id,
            subtitles: [moving],
            videoState: videoState,
            dragScreenX: 250,
            contentWidth: 1_000,
            totalFrames: 200,
            contentOffsetX: 0,
            pinsMidpointToPlayhead: false
        )
        #expect(manager.segmentMoveGrabOffsetFrames == 30)

        #expect(manager.updateSegmentLongPressMerge(
            segmentID: moving.id,
            translationX: 100,
            targetFrame: nil,
            subtitles: [moving],
            videoState: videoState,
            totalFrames: 200,
            enableMagnetSnapping: false,
            contentWidth: 1_000,
            contentOffsetX: 0
        ) == 40)

        manager.consumeWholeSegmentMoveAutoScroll(
            -100,
            contentWidth: 1_000,
            subtitles: [moving],
            videoState: videoState,
            totalFrames: 200,
            enableMagnetSnapping: false,
            magnetSnappingStrengthStep: 0
        )
        #expect(manager.wholeSegmentMoveAutoScrollFrameDelta == 20)
        #expect(
            manager.boundaryDragPreviewFrameRanges?[moving.id]?.startFrame
                == 60
        )

        // A zoom-only snapshot has not reflected the pending edge distance,
        // so the compensation remains active at the new scale.
        #expect(manager.updateSegmentLongPressMerge(
            segmentID: moving.id,
            translationX: 100,
            targetFrame: nil,
            subtitles: [moving],
            videoState: videoState,
            totalFrames: 200,
            enableMagnetSnapping: false,
            contentWidth: 2_000,
            contentOffsetX: -350
        ) == 60)
        #expect(manager.wholeSegmentMoveAutoScrollFrameDelta == 20)

        // The next layout reflects that edge distance. The held point remains
        // frame 30 inside the moving block without applying it twice.
        #expect(manager.updateSegmentLongPressMerge(
            segmentID: moving.id,
            translationX: 100,
            targetFrame: nil,
            subtitles: [moving],
            videoState: videoState,
            totalFrames: 200,
            enableMagnetSnapping: false,
            contentWidth: 2_000,
            contentOffsetX: -550
        ) == 60)
        #expect(manager.wholeSegmentMoveAutoScrollFrameDelta == 0)

        manager.consumeWholeSegmentMoveAutoScroll(
            -200,
            contentWidth: 2_000,
            subtitles: [moving],
            videoState: videoState,
            totalFrames: 200,
            enableMagnetSnapping: false,
            magnetSnappingStrengthStep: 0
        )
        #expect(manager.wholeSegmentMoveAutoScrollFrameDelta == 20)
        #expect(
            manager.boundaryDragPreviewFrameRanges?[moving.id]?.startFrame
                == 80
        )

        // A stale closure still carries the previous offset, so the edge
        // distance remains pending. The following reflected layout consumes
        // it exactly once at the zoomed scale.
        #expect(manager.updateSegmentLongPressMerge(
            segmentID: moving.id,
            translationX: 100,
            targetFrame: nil,
            subtitles: [moving],
            videoState: videoState,
            totalFrames: 200,
            enableMagnetSnapping: false,
            contentWidth: 2_000,
            contentOffsetX: -550
        ) == 80)
        #expect(manager.wholeSegmentMoveAutoScrollFrameDelta == 20)
        #expect(manager.updateSegmentLongPressMerge(
            segmentID: moving.id,
            translationX: 100,
            targetFrame: nil,
            subtitles: [moving],
            videoState: videoState,
            totalFrames: 200,
            enableMagnetSnapping: false,
            contentWidth: 2_000,
            contentOffsetX: -750
        ) == 80)
        #expect(manager.wholeSegmentMoveAutoScrollFrameDelta == 0)

        manager.finishSegmentLongPressMerge(
            segmentID: moving.id,
            translationX: 100,
            targetFrame: nil,
            subtitles: [moving],
            videoState: videoState,
            totalFrames: 200,
            enableMagnetSnapping: false,
            contentWidth: 2_000,
            contentOffsetX: -750
        )
        #expect(finishedTargetFrame == 80)
    }

    @Test func denseDirectTouchMove240SamplesStayInsideInputBudget() throws {
        let fps = 30.0
        let realSegmentCount = 644
        var rows: [SubtitleSegment] = []
        rows.reserveCapacity(realSegmentCount * 2)
        for slot in 0..<realSegmentCount {
            let startFrame = slot * 4
            rows.append(SubtitleSegment(
                index: rows.count + 1,
                start: FrameClockSync.time(for: startFrame, fps: fps),
                end: FrameClockSync.time(for: startFrame + 2, fps: fps),
                text: "Dense \(slot)"
            ))
            rows.append(SubtitleTimelineRows.silenceSegment(
                startFrame: startFrame + 2,
                endFrame: startFrame + 4,
                fps: fps,
                index: rows.count + 1
            ))
        }
        let totalFrames = realSegmentCount * 4
        let moving = rows[realSegmentCount]
        let movingRange = FrameClockSync.segmentFrameRange(
            for: moving,
            fps: fps
        )
        let videoState = VideoPresentationState(
            currentTime: 0,
            duration: FrameClockSync.time(for: totalFrames, fps: fps),
            currentFrame: 0,
            totalFrames: totalFrames,
            fps: fps,
            resolution: .zero,
            sourceName: "dense-direct-touch.mp4"
        )
        let contentWidth = CGFloat(totalFrames * 2)
        let transform = TimelineFrameXTransform(
            contentWidth: contentWidth,
            totalFrames: totalFrames
        )
        let touchedFrame = movingRange.lowerBound + 1
        let touchContentX = transform.contentX(forFrame: touchedFrame)
        let initialViewportX: CGFloat = 200
        let contentOffsetX = initialViewportX - touchContentX
        let manager = SubtitleFrameTrackGestureManager()
        let coordinator = SubtitleTimelineCommittedPresentationCoordinator()
        let probe = LivePresentationProbe()
        coordinator.register(probe)
        manager.configureLivePresentationCoordinator(coordinator)
        manager.beginSegmentLongPressMerge(
            segmentID: moving.id,
            subtitles: rows,
            videoState: videoState,
            inputRoute: "dense_direct_touch",
            dragScreenX: touchContentX,
            contentWidth: contentWidth,
            totalFrames: totalFrames,
            contentOffsetX: contentOffsetX,
            pinsMidpointToPlayhead: false
        )
        #expect(rows.count == 1_288)
        #expect(manager.segmentMoveGrabOffsetFrames == 1)

        var samples: [Double] = []
        samples.reserveCapacity(240)
        var priorPacketCount = probe.livePackets.count
        for sample in 0..<240 {
            let cycle = sample / 119
            let phase = sample % 119
            let ramp = phase < 60 ? phase : 118 - phase
            let magnitude = Int(
                SubtitleSegmentLongPressMergeGesturePolicy
                    .minimumHorizontalTranslation
            ) + 4 + ramp * 4
            let direction = cycle.isMultiple(of: 2) ? 1 : -1
            let translationX = CGFloat(direction * magnitude)
            let startedAt = ProcessInfo.processInfo.systemUptime
            let previewStartFrame = manager.updateSegmentLongPressMerge(
                segmentID: moving.id,
                translationX: translationX,
                targetFrame: nil,
                subtitles: rows,
                videoState: videoState,
                totalFrames: totalFrames,
                enableMagnetSnapping: cycle.isMultiple(of: 2),
                contentWidth: contentWidth,
                contentOffsetX: contentOffsetX
            )
            samples.append(
                (ProcessInfo.processInfo.systemUptime - startedAt) * 1_000
            )

            let packet = try #require(probe.livePackets.last)
            let movingPacketRange = try #require(
                packet.frameRanges[moving.id]
            )
            #expect(previewStartFrame == movingPacketRange.startFrame)
            #expect(packet.movingSegmentID == moving.id)
            #expect(packet.selectedSegmentID == moving.id)
            #expect(probe.livePackets.count == priorPacketCount + 1)
            priorPacketCount = probe.livePackets.count
            let diagnostic = try #require(
                manager.lastSegmentMoveInputDiagnostic
            )
            #expect(diagnostic.movingSegmentID == moving.id)
            #expect(diagnostic.liftedRange == movingPacketRange)
            #expect(diagnostic.grabOffsetFrames == 1)
            #expect(diagnostic.destinationIndex != nil)
            #expect(diagnostic.presentationRevision == priorPacketCount)
            #expect(diagnostic.liveGeneration == packet.generation)
            let presentedGrabX = transform.contentX(
                forFrame: movingPacketRange.startFrame + 1
            ) + contentOffsetX
            #expect(
                abs(
                    presentedGrabX
                        - (initialViewportX + translationX)
                ) < 0.001
            )
        }

        let sorted = samples.sorted()
        let p50 = sorted[Int(
            (Double(sorted.count - 1) * 0.50).rounded()
        )]
        let p95 = sorted[Int(
            (Double(sorted.count - 1) * 0.95).rounded()
        )]
        let maximum = samples.max() ?? 0
        print(
            "subtitle_direct_move_dense_240hz"
                + " rows=\(rows.count)"
                + " samples=\(samples.count)"
                + " p50_ms=\(p50)"
                + " p95_ms=\(p95)"
                + " max_ms=\(maximum)"
        )
        #expect(samples.count == 240)
        #expect(p95 <= 4.167)
        manager.cancelSegmentLongPressMerge(segmentID: moving.id)
        #expect(manager.boundaryDragPreviewFrameRanges == nil)
    }

    @Test func segmentMoveMovesCrossedRightSideGapWithInsertionCursor() {
        let manager = SubtitleFrameTrackGestureManager()
        let leadingSubtitle = SubtitleSegment(index: 1, start: 1.0, end: 2.0, text: "Leading")
        let moving = SubtitleSegment(index: 2, start: 2.0, end: 3.0, text: "Moving")
        let gap = SubtitleTimelineRows.silenceSegment(
            startFrame: 90,
            endFrame: 150,
            fps: 30,
            index: 3
        )
        let videoState = VideoPresentationState(
            currentTime: 0,
            duration: 6,
            currentFrame: 0,
            totalFrames: 180,
            fps: 30,
            resolution: .zero,
            sourceName: "short.mp4"
        )

        manager.beginSegmentMove(
            segmentID: moving.id,
            subtitles: [leadingSubtitle, moving, gap],
            videoState: videoState
        )
        _ = manager.updateSegmentMove(
            segmentID: moving.id,
            targetStartFrame: 91,
            subtitles: [leadingSubtitle, moving, gap],
            videoState: videoState,
            totalFrames: 180,
            enableMagnetSnapping: true
        )

        let previewRanges = manager.boundaryDragPreviewFrameRanges ?? [:]
        #expect(previewRanges[gap.id] == SubtitleBoundaryFrameRange(startFrame: 60, endFrame: 120))
        #expect(manager.dragPreviewSourceFrameRanges?[gap.id]?.startFrame == 90)
        #expect(previewRanges[moving.id]?.startFrame == 91)
        #expect(manager.segmentMoveSuppressesGapCandidateAttachment)
        #expect(manager.segmentMoveInsertionCursorFrame == 121)
        #expect(manager.segmentMoveInsertionCursorRange?.startFrame == 91)
        #expect(manager.segmentMoveInsertionCursorRange?.endFrame == 121)
        #expect(manager.activeBoundarySnapFeedback == nil)
    }

    @Test func selectionMoveUpdatesPreviewRangesWithoutDocumentUpdateCallbackUntilRelease() {
        var finishedTargetStartFrame: Int?
        let manager = SubtitleFrameTrackGestureManager()
        manager.callbacks = Self.callbacks(
            onFinishSubtitleSelectionMove: { _, targetStartFrame in
                finishedTargetStartFrame = targetStartFrame
            }
        )
        let previous = SubtitleSegment(index: 1, start: 1.0, end: 2.0, text: "Previous")
        let current = SubtitleSegment(index: 2, start: 3.0, end: 4.0, text: "Current")
        let next = SubtitleSegment(index: 3, start: 5.0, end: 6.0, text: "Next")
        let subtitles = [previous, current, next]
        let videoState = VideoPresentationState(
            currentTime: 0,
            duration: 8,
            currentFrame: 0,
            totalFrames: 240,
            fps: 30,
            resolution: .zero,
            sourceName: "selection-move.mp4"
        )
        let selection = SubtitleSegmentSelectionActionState(
            anchorSegmentID: current.id,
            selectedSegmentIDs: [current.id, next.id],
            targetSegmentID: nil,
            direction: nil,
            startFrame: 90,
            endFrame: 180
        )

        manager.beginSelectionMove(
            selection,
            subtitles: subtitles,
            videoState: videoState,
            totalFrames: 240
        )
        let previewStartFrame = manager.updateSelectionMove(
            selection,
            targetStartFrame: 120,
            subtitles: subtitles,
            videoState: videoState,
            totalFrames: 240,
            enableMagnetSnapping: false
        )

        #expect(previewStartFrame == 120)
        #expect(manager.boundaryDragPreviewFrameRanges?[previous.id] == nil)
        #expect(manager.boundaryDragPreviewFrameRanges?[current.id]?.startFrame == 120)
        #expect(manager.boundaryDragPreviewFrameRanges?[next.id]?.startFrame == 180)
        #expect(manager.boundaryDragPreviewFrameRanges?[current.id] != nil)
        #expect(manager.boundaryDragPreviewFrameRanges?[next.id] != nil)
        #expect(manager.segmentMoveInsertionCursorRange?.startFrame == previewStartFrame)
        #expect(manager.segmentMoveInsertionCursorRange?.endFrame == 210)

        manager.finishSelectionMove(
            selection,
            targetStartFrame: 120,
            subtitles: subtitles,
            videoState: videoState,
            totalFrames: 240,
            enableMagnetSnapping: false
        )

        #expect(finishedTargetStartFrame == 120)
        #expect(manager.boundaryDragPreviewFrameRanges == nil)
        #expect(manager.segmentMoveInsertionCursorRange == nil)
    }

    @Test func selectionMoveReversesDirectionOnTheFirstOppositeFingerSample() {
        let manager = SubtitleFrameTrackGestureManager()
        let previous = SubtitleSegment(index: 1, start: 0, end: 1, text: "Previous")
        let current = SubtitleSegment(index: 2, start: 2, end: 3, text: "Current")
        let next = SubtitleSegment(index: 3, start: 4, end: 5, text: "Next")
        let subtitles = [previous, current, next]
        let videoState = VideoPresentationState(
            currentTime: 0,
            duration: 8,
            currentFrame: 0,
            totalFrames: 240,
            fps: 30,
            resolution: .zero,
            sourceName: "selection-direction-reversal.mp4"
        )
        let selection = SubtitleSegmentSelectionActionState(
            anchorSegmentID: current.id,
            selectedSegmentIDs: [current.id],
            targetSegmentID: nil,
            direction: nil,
            startFrame: 60,
            endFrame: 90
        )

        manager.beginSelectionMove(
            selection,
            subtitles: subtitles,
            videoState: videoState,
            totalFrames: 240
        )
        #expect(manager.updateSelectionMove(
            selection,
            targetStartFrame: 100,
            subtitles: subtitles,
            videoState: videoState,
            totalFrames: 240,
            enableMagnetSnapping: false
        ) == 100)
        #expect(manager.updateSelectionMove(
            selection,
            targetStartFrame: 99,
            subtitles: subtitles,
            videoState: videoState,
            totalFrames: 240,
            enableMagnetSnapping: false
        ) == 99)
        #expect(manager.boundaryDragPreviewFrameRanges?[current.id]?.startFrame == 99)
        manager.cancelSelectionMove()
    }

    @Test func selectionMovePreparesForEditableTimelineLongerThanVideoPresentation() throws {
        let manager = SubtitleFrameTrackGestureManager()
        let previous = SubtitleSegment(index: 1, start: 1.0, end: 2.0, text: "Previous")
        let current = SubtitleSegment(index: 2, start: 3.0, end: 4.0, text: "Current")
        let next = SubtitleSegment(index: 3, start: 5.0, end: 6.0, text: "Next")
        let subtitles = [previous, current, next]
        let videoState = VideoPresentationState(
            currentTime: 0,
            duration: 8,
            currentFrame: 0,
            totalFrames: 240,
            fps: 30,
            resolution: .zero,
            sourceName: "selection-move-short-presentation.mp4"
        )
        let selection = SubtitleSegmentSelectionActionState(
            anchorSegmentID: current.id,
            selectedSegmentIDs: [current.id, next.id],
            targetSegmentID: nil,
            direction: nil,
            startFrame: 90,
            endFrame: 180
        )

        manager.beginSelectionMove(
            selection,
            subtitles: subtitles,
            videoState: videoState,
            totalFrames: 900
        )

        let previewContext = try #require(manager.selectionMovePreviewContext)
        #expect(manager.selectionMoveContext?.totalFrames == 900)
        #expect(previewContext.resolvedTotalFrames == 900)
        #expect(previewContext.matches(selection: selection, totalFrames: 900))

        let previewStartFrame = manager.updateSelectionMove(
            selection,
            targetStartFrame: 600,
            subtitles: subtitles,
            videoState: videoState,
            totalFrames: 900,
            enableMagnetSnapping: false
        )

        #expect(previewStartFrame == 600)
        #expect(manager.boundaryDragPreviewFrameRanges?[current.id]?.startFrame == 600)
        #expect(manager.boundaryDragPreviewFrameRanges?[next.id]?.startFrame == 660)
        manager.cancelSelectionMove()
    }

    @Test func beginBoundaryDragInvokesPreservationCallbackBeforeUserNavigation() {
        var callbackOrder: [String] = []
        let manager = SubtitleFrameTrackGestureManager()
        manager.callbacks = Self.callbacks(
            onBeginSubtitleBoundaryDrag: { _, _, _ in
                callbackOrder.append("begin_boundary")
            },
            onUserNavigationStarted: {
                callbackOrder.append("user_navigation")
            }
        )
        let current = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "Current")
        let next = SubtitleSegment(index: 2, start: 1.0, end: 2.0, text: "Next")
        let timelineRows = SubtitleTimelineRows.rows(
            for: [current, next],
            duration: 2.0,
            fps: 30,
            includeLeading: false,
            includeTrailing: false
        )
        let videoState = VideoPresentationState(
            currentTime: 0,
            duration: 2,
            currentFrame: 0,
            totalFrames: 60,
            fps: 30,
            resolution: .zero,
            sourceName: "boundary-order.mp4"
        )

        manager.beginBoundaryDrag(
            segmentID: current.id,
            edge: .end,
            behavior: .singleEdge,
            subtitles: timelineRows,
            videoState: videoState
        )

        #expect(callbackOrder == ["begin_boundary", "user_navigation"])
    }

    @Test func beginBoundaryDragPublishesSelectedDiamondBeforeMovement() {
        var callbackOrder: [String] = []
        let manager = SubtitleFrameTrackGestureManager()
        let coordinator = SubtitleTimelineCommittedPresentationCoordinator()
        let liveProbe = LivePresentationProbe()
        coordinator.register(liveProbe)
        manager.configureLivePresentationCoordinator(coordinator)
        manager.callbacks = Self.callbacks(
            onBeginSubtitleBoundaryDrag: { _, _, _ in
                callbackOrder.append("begin_boundary")
            },
            onUserNavigationStarted: {
                callbackOrder.append("user_navigation")
            }
        )
        let current = SubtitleSegment(
            index: 1,
            start: 0.0,
            end: 1.0,
            text: "Current"
        )
        let next = SubtitleSegment(
            index: 2,
            start: 1.0,
            end: 2.0,
            text: "Next"
        )
        let timelineRows = SubtitleTimelineRows.rows(
            for: [current, next],
            duration: 2.0,
            fps: 30,
            includeLeading: false,
            includeTrailing: false
        )
        let videoState = VideoPresentationState(
            currentTime: 0,
            duration: 2,
            currentFrame: 0,
            totalFrames: 60,
            fps: 30,
            resolution: .zero,
            sourceName: "boundary-live-selected.mp4"
        )

        manager.beginBoundaryDrag(
            segmentID: current.id,
            edge: .end,
            behavior: .singleEdge,
            subtitles: timelineRows,
            videoState: videoState
        )

        #expect(callbackOrder == ["begin_boundary", "user_navigation"])
        #expect(liveProbe.phases == [.changed])
        #expect(liveProbe.visualKinds == [.boundaryTrim])
        #expect(liveProbe.selectedSegmentIDs == [current.id])
    }

    @Test func segmentMoveKeepsSubtitleBoundarySnapWhenSubtitleExistsBeyondGap() {
        let manager = SubtitleFrameTrackGestureManager()
        let moving = SubtitleSegment(index: 1, start: 2.0, end: 3.0, text: "Moving")
        let gap = SubtitleTimelineRows.silenceSegment(
            startFrame: 90,
            endFrame: 120,
            fps: 30,
            index: 2
        )
        let trailingSubtitle = SubtitleSegment(index: 3, start: 4.0, end: 5.0, text: "Trailing")
        let videoState = VideoPresentationState(
            currentTime: 0,
            duration: 6,
            currentFrame: 0,
            totalFrames: 180,
            fps: 30,
            resolution: .zero,
            sourceName: "short.mp4"
        )

        manager.beginSegmentMove(
            segmentID: moving.id,
            subtitles: [moving, gap, trailingSubtitle],
            videoState: videoState
        )
        _ = manager.updateSegmentMove(
            segmentID: moving.id,
            targetStartFrame: 120,
            subtitles: [moving, gap, trailingSubtitle],
            videoState: videoState,
            totalFrames: 180,
            enableMagnetSnapping: true
        )

        #expect(manager.activeBoundarySnapFeedback?.candidateKind == "subtitle")
        let previewRanges = manager.boundaryDragPreviewFrameRanges ?? [:]
        #expect(previewRanges[moving.id]?.startFrame == 120)
        #expect(previewRanges[moving.id]?.endFrame == 150)
        #expect(manager.segmentMoveInsertionCursorFrame == 150)
        #expect(manager.segmentMoveInsertionCursorRange?.startFrame == 120)
        #expect(manager.segmentMoveInsertionCursorRange?.endFrame == 150)
    }

    @Test func segmentMoveWithMagnetDisabledStillSuppressesGapCandidate() {
        let manager = SubtitleFrameTrackGestureManager()
        let moving = SubtitleSegment(index: 1, start: 2.0, end: 3.0, text: "Moving")
        let gap = SubtitleTimelineRows.silenceSegment(
            startFrame: 90,
            endFrame: 120,
            fps: 30,
            index: 2
        )
        let videoState = VideoPresentationState(
            currentTime: 0,
            duration: 6,
            currentFrame: 0,
            totalFrames: 180,
            fps: 30,
            resolution: .zero,
            sourceName: "short.mp4"
        )

        manager.beginSegmentMove(segmentID: moving.id, subtitles: [moving, gap], videoState: videoState)
        _ = manager.updateSegmentMove(
            segmentID: moving.id,
            targetStartFrame: 150,
            subtitles: [moving, gap],
            videoState: videoState,
            totalFrames: 180,
            enableMagnetSnapping: false
        )

        #expect(manager.activeBoundarySnapFeedback == nil)
        #expect(manager.segmentMoveSuppressesGapCandidateAttachment)
    }

    @Test func segmentMoveWithMagnetDisabledKeepsPreviewBeforeGapUntilCursorCrossesGap() {
        let manager = SubtitleFrameTrackGestureManager()
        let moving = SubtitleSegment(index: 1, start: 2.0, end: 3.0, text: "Moving")
        let gap = SubtitleTimelineRows.silenceSegment(
            startFrame: 90,
            endFrame: 150,
            fps: 30,
            index: 2
        )
        let videoState = VideoPresentationState(
            currentTime: 0,
            duration: 6,
            currentFrame: 0,
            totalFrames: 180,
            fps: 30,
            resolution: .zero,
            sourceName: "short.mp4"
        )

        manager.beginSegmentMove(segmentID: moving.id, subtitles: [moving, gap], videoState: videoState)
        let previewStart = manager.updateSegmentMove(
            segmentID: moving.id,
            targetStartFrame: 91,
            subtitles: [moving, gap],
            videoState: videoState,
            totalFrames: 180,
            enableMagnetSnapping: false
        )

        #expect(previewStart == 91)
        #expect(manager.activeBoundarySnapFeedback == nil)
        #expect(manager.segmentMoveSuppressesGapCandidateAttachment)
        #expect(manager.segmentMoveInsertionCursorRange?.startFrame == 91)
        #expect(manager.segmentMoveInsertionCursorRange?.endFrame == 121)
    }

    @Test func segmentMoveReordersAcrossAdjacentSubtitleAndPreviewsNeighborsImmediately() {
        let manager = SubtitleFrameTrackGestureManager()
        let first = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "First")
        let moving = SubtitleSegment(index: 2, start: 1.0, end: 2.0, text: "Moving")
        let third = SubtitleSegment(index: 3, start: 2.0, end: 3.0, text: "Third")
        let videoState = VideoPresentationState(
            currentTime: 0,
            duration: 4,
            currentFrame: 0,
            totalFrames: 180,
            fps: 30,
            resolution: .zero,
            sourceName: "short.mp4"
        )

        manager.beginSegmentMove(
            segmentID: moving.id,
            subtitles: [first, moving, third],
            videoState: videoState
        )
        let previewStart = manager.updateSegmentMove(
            segmentID: moving.id,
            targetStartFrame: 120,
            subtitles: [first, moving, third],
            videoState: videoState,
            totalFrames: 180,
            enableMagnetSnapping: true
        )

        let previewRanges = manager.boundaryDragPreviewFrameRanges ?? [:]
        #expect(manager.boundaryDragPreviewFrameRanges != nil)
        #expect(previewStart == 60)
        #expect(previewRanges[third.id]?.startFrame == 30)
        #expect(previewRanges[moving.id]?.startFrame == 60)
        #expect(manager.activeBoundarySnapFeedback == nil)
        #expect(manager.segmentMoveInsertionCursorFrame == 180)
        #expect(manager.segmentMoveInsertionCursorRange?.startFrame == 150)
        #expect(manager.segmentMoveInsertionCursorRange?.endFrame == 180)
    }

    @Test func wholeSegmentMovePreviewUsesTheSameResolverAsTheFinalCommit() throws {
        let first = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "First")
        let moving = SubtitleSegment(index: 2, start: 1.0, end: 2.0, text: "Moving")
        let crossed = SubtitleSegment(index: 3, start: 2.0, end: 3.0, text: "Crossed")
        let tail = SubtitleSegment(index: 4, start: 3.0, end: 4.0, text: "Tail")
        let subtitles = [first, moving, crossed, tail]
        let videoState = VideoPresentationState(
            currentTime: 0,
            duration: 4,
            currentFrame: 0,
            totalFrames: 120,
            fps: 30,
            resolution: .zero,
            sourceName: "whole-segment-commit-parity.mp4"
        )
        let manager = SubtitleFrameTrackGestureManager()
        let coordinator = SubtitleTimelineCommittedPresentationCoordinator()
        let liveProbe = LivePresentationProbe()
        coordinator.register(liveProbe)
        manager.configureLivePresentationCoordinator(coordinator)

        manager.beginSegmentMove(
            segmentID: moving.id,
            subtitles: subtitles,
            videoState: videoState
        )
        _ = manager.updateSegmentMove(
            segmentID: moving.id,
            targetStartFrame: 90,
            subtitles: subtitles,
            videoState: videoState,
            totalFrames: 120,
            enableMagnetSnapping: false
        )

        let resolution = try #require(manager.lastSegmentMoveResolution?.resolution)
        let expected = SubtitleBoundaryAdjustment.resolvedFinishedWholeSegmentMove(
            from: subtitles,
            segmentID: moving.id,
            targetStartFrame: resolution.commitTargetStartFrame,
            fps: 30,
            totalFrames: 120,
            context: manager.segmentMoveContext,
            enableMagnetSnapping: false,
            materializeReorderedRows: false
        )
        let packet = try #require(liveProbe.livePackets.last)

        #expect(expected.affectedSegmentIDs.count > 1)
        #expect(resolution.movedFrameRanges == expected.changedRanges)
        #expect(resolution.affectedSegmentIDs == expected.affectedSegmentIDs)
        #expect(packet.frameRanges == expected.changedRanges)
        #expect(
            packet.wholeSegmentMoveReplacementSegmentIDs
                .isSuperset(of: expected.affectedSegmentIDs)
        )
    }

    @Test func segmentMoveReordersAcrossAdjacentSubtitleWithoutMagnetAndPreviewsNeighborsImmediately() {
        let manager = SubtitleFrameTrackGestureManager()
        let first = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "First")
        let moving = SubtitleSegment(index: 2, start: 1.0, end: 2.0, text: "Moving")
        let third = SubtitleSegment(index: 3, start: 2.0, end: 3.0, text: "Third")
        let videoState = VideoPresentationState(
            currentTime: 0,
            duration: 4,
            currentFrame: 0,
            totalFrames: 180,
            fps: 30,
            resolution: .zero,
            sourceName: "short.mp4"
        )

        manager.beginSegmentMove(
            segmentID: moving.id,
            subtitles: [first, moving, third],
            videoState: videoState
        )
        let previewStart = manager.updateSegmentMove(
            segmentID: moving.id,
            targetStartFrame: 120,
            subtitles: [first, moving, third],
            videoState: videoState,
            totalFrames: 180,
            enableMagnetSnapping: false
        )

        let previewRanges = manager.boundaryDragPreviewFrameRanges ?? [:]
        #expect(previewStart == 60)
        #expect(previewRanges[third.id]?.startFrame == 30)
        #expect(previewRanges[moving.id]?.startFrame == 60)
        #expect(manager.segmentMoveInsertionCursorFrame == 150)
        #expect(manager.segmentMoveInsertionCursorRange?.startFrame == 120)
        #expect(manager.segmentMoveInsertionCursorRange?.endFrame == 150)
    }

    @Test func segmentMovePreviewsNeighborReorderBeforePassingTrailingBoundary() {
        let manager = SubtitleFrameTrackGestureManager()
        let first = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "First")
        let moving = SubtitleSegment(index: 2, start: 1.0, end: 2.0, text: "Moving")
        let third = SubtitleSegment(index: 3, start: 2.0, end: 3.0, text: "Third")
        let videoState = VideoPresentationState(
            currentTime: 0,
            duration: 4,
            currentFrame: 0,
            totalFrames: 180,
            fps: 30,
            resolution: .zero,
            sourceName: "short.mp4"
        )

        manager.beginSegmentMove(
            segmentID: moving.id,
            subtitles: [first, moving, third],
            videoState: videoState
        )
        let previewStart = manager.updateSegmentMove(
            segmentID: moving.id,
            targetStartFrame: 59,
            subtitles: [first, moving, third],
            videoState: videoState,
            totalFrames: 180,
            enableMagnetSnapping: true
        )

        let previewRanges = manager.boundaryDragPreviewFrameRanges ?? [:]
        #expect(previewStart == 60)
        #expect(previewRanges[first.id] == nil)
        #expect(manager.dragPreviewSourceFrameRanges?[first.id]?.startFrame == 0)
        #expect(previewRanges[third.id]?.startFrame == 30)
        #expect(previewRanges[moving.id]?.startFrame == 60)
        #expect(manager.activeBoundarySnapFeedback?.candidateKind == "subtitle")
        #expect(manager.activeBoundarySnapFeedback?.edge == .end)
        #expect(manager.activeBoundarySnapFeedback?.snapFrame == 90)
        #expect(manager.segmentMoveInsertionCursorRange?.startFrame == 60)
        #expect(manager.segmentMoveInsertionCursorRange?.endFrame == 90)
    }

    @Test func boundaryMoveUsesTrailingInsertionCursorWhenEndHandleDragsRight() {
        let manager = SubtitleFrameTrackGestureManager()
        let current = SubtitleSegment(index: 1, start: 1.0, end: 2.0, text: "Current")
        let videoState = VideoPresentationState(
            currentTime: 0,
            duration: 4,
            currentFrame: 0,
            totalFrames: 120,
            fps: 30,
            resolution: .zero,
            sourceName: "short.mp4"
        )

        manager.beginBoundaryDrag(
            segmentID: current.id,
            edge: .end,
            behavior: .singleEdgeMove,
            subtitles: [current],
            videoState: videoState
        )
        manager.updateBoundaryDrag(
            segmentID: current.id,
            edge: .end,
            behavior: .singleEdgeMove,
            targetFrame: 90,
            subtitles: [current],
            videoState: videoState,
            totalFrames: 120,
            enableMagnetSnapping: false
        )

        #expect(manager.segmentMoveInsertionCursorFrame == 90)
        #expect(manager.segmentMoveInsertionCursorRange?.startFrame == 60)
        #expect(manager.segmentMoveInsertionCursorRange?.endFrame == 90)
    }

    @Test func boundaryDragPublishesOnlyLocalizedPreviewOverlayForLargeDocument() {
        let manager = SubtitleFrameTrackGestureManager()
        let subtitles = (0..<100).map { index in
            SubtitleSegment(
                index: index + 1,
                start: Double(index),
                end: Double(index + 1),
                text: "Row \(index + 1)"
            )
        }
        let current = subtitles[49]
        let videoState = VideoPresentationState(
            currentTime: 0,
            duration: 100,
            currentFrame: 0,
            totalFrames: 3_000,
            fps: 30,
            resolution: .zero,
            sourceName: "large-preview.mp4"
        )

        manager.beginBoundaryDrag(
            segmentID: current.id,
            edge: .end,
            behavior: .pairedBoundary,
            subtitles: subtitles,
            videoState: videoState
        )
        manager.updateBoundaryDrag(
            segmentID: current.id,
            edge: .end,
            behavior: .pairedBoundary,
            targetFrame: 1_515,
            subtitles: subtitles,
            videoState: videoState,
            totalFrames: 3_000,
            enableMagnetSnapping: false
        )

        #expect(manager.dragPreviewSourceFrameRanges?.count == 100)
        #expect(manager.boundaryDragAdjustmentSummary?.dragPreviewScheduleCount == 1)
        #expect(manager.boundaryDragAdjustmentSummary?.dragPreviewScheduledRangeCountMax == 2)
    }

    @Test func boundaryMoveUsesLeadingInsertionCursorWhenStartHandleDragsLeft() {
        let manager = SubtitleFrameTrackGestureManager()
        let current = SubtitleSegment(index: 1, start: 1.0, end: 2.0, text: "Current")
        let videoState = VideoPresentationState(
            currentTime: 0,
            duration: 4,
            currentFrame: 0,
            totalFrames: 120,
            fps: 30,
            resolution: .zero,
            sourceName: "short.mp4"
        )

        manager.beginBoundaryDrag(
            segmentID: current.id,
            edge: .start,
            behavior: .singleEdgeMove,
            subtitles: [current],
            videoState: videoState
        )
        manager.updateBoundaryDrag(
            segmentID: current.id,
            edge: .start,
            behavior: .singleEdgeMove,
            targetFrame: 0,
            subtitles: [current],
            videoState: videoState,
            totalFrames: 120,
            enableMagnetSnapping: false
        )

        #expect(manager.segmentMoveInsertionCursorFrame == 0)
        #expect(manager.segmentMoveInsertionCursorRange?.startFrame == 0)
        #expect(manager.segmentMoveInsertionCursorRange?.endFrame == 30)
    }

    @Test func boundaryMoveUsesNearestLeftSubtitleBoundaryForGuide() {
        let manager = SubtitleFrameTrackGestureManager()
        let okay = SubtitleSegment(index: 1, start: 0.43, end: 1.50, text: "Okay")
        let here78 = SubtitleSegment(index: 2, start: 1.50, end: 2.77, text: "Here 78")
        let moving = SubtitleSegment(index: 3, start: 2.77, end: 5.04, text: "Moving")
        let trailing = SubtitleSegment(index: 4, start: 5.04, end: 6.71, text: "78")
        let videoState = VideoPresentationState(
            currentTime: 0,
            duration: 8,
            currentFrame: 0,
            totalFrames: 800,
            fps: 100,
            resolution: .zero,
            sourceName: "short.mp4"
        )

        manager.beginBoundaryDrag(
            segmentID: moving.id,
            edge: .start,
            behavior: .singleEdgeMove,
            subtitles: [okay, here78, moving, trailing],
            videoState: videoState
        )
        manager.updateBoundaryDrag(
            segmentID: moving.id,
            edge: .start,
            behavior: .singleEdgeMove,
            targetFrame: 132,
            subtitles: [okay, here78, moving, trailing],
            videoState: videoState,
            totalFrames: 800,
            enableMagnetSnapping: true
        )

        #expect(manager.activeBoundaryDragFrame == 150)
        #expect(manager.activeBoundarySnapFeedback?.snapFrame == 150)
        #expect(manager.segmentMoveInsertionCursorRange?.startFrame == 150)
        #expect(manager.segmentMoveInsertionCursorRange?.endFrame == 377)
    }

    @Test func boundaryMoveFinishUsesVisibleLeftInsertionCursorInsteadOfRawFingerFrame() {
        var commitPlan: SubtitleSegmentUXCommitPlan?
        var commitEdge: SubtitleBoundaryEdge?
        let manager = SubtitleFrameTrackGestureManager()
        manager.callbacks = Self.callbacks(
            onApplySubtitleSegmentUXCommitPlan: { plan, edge in
                commitPlan = plan
                commitEdge = edge
            }
        )
        let previous = SubtitleSegment(index: 1, start: 0.0, end: 0.30, text: "78")
        let covered = SubtitleSegment(index: 2, start: 0.30, end: 0.60, text: "Middle")
        let moving = SubtitleSegment(index: 3, start: 0.60, end: 0.90, text: "Moving")
        let videoState = VideoPresentationState(
            currentTime: 0,
            duration: 2,
            currentFrame: 0,
            totalFrames: 200,
            fps: 100,
            resolution: .zero,
            sourceName: "short.mp4"
        )

        manager.beginBoundaryDrag(
            segmentID: moving.id,
            edge: .start,
            behavior: .singleEdgeMove,
            subtitles: [previous, covered, moving],
            videoState: videoState
        )
        manager.updateBoundaryDrag(
            segmentID: moving.id,
            edge: .start,
            behavior: .singleEdgeMove,
            targetFrame: 15,
            subtitles: [previous, covered, moving],
            videoState: videoState,
            totalFrames: 200,
            enableMagnetSnapping: true
        )

        #expect(manager.segmentMoveInsertionCursorFrame == 30)

        manager.finishBoundaryDrag(
            segmentID: moving.id,
            edge: .start,
            behavior: .singleEdgeMove,
            targetFrame: 15,
            subtitles: [previous, covered, moving],
            videoState: videoState,
            totalFrames: 200,
            enableMagnetSnapping: true
        )

        guard case let .requestOverwriteConfirmation(
            proposal,
            dashedBoundaryFrames,
            _
        )? = commitPlan else {
            Issue.record("Expected overwrite confirmation commit plan")
            return
        }
        #expect(proposal.draggedSegmentID == moving.id)
        #expect(proposal.proposedStartFrame == 30)
        #expect(proposal.proposedEndFrame == 60)
        #expect(proposal.coveredSegmentIDs == [covered.id])
        #expect(dashedBoundaryFrames == [60])
        #expect(commitEdge == .start)
    }

    @Test func boundaryMoveUsesTrailingInsertionCursorWhenStartHandleDragsRight() {
        let manager = SubtitleFrameTrackGestureManager()
        let current = SubtitleSegment(index: 1, start: 1.0, end: 2.0, text: "Current")
        let videoState = VideoPresentationState(
            currentTime: 0,
            duration: 5,
            currentFrame: 0,
            totalFrames: 150,
            fps: 30,
            resolution: .zero,
            sourceName: "short.mp4"
        )

        manager.beginBoundaryDrag(
            segmentID: current.id,
            edge: .start,
            behavior: .singleEdgeMove,
            subtitles: [current],
            videoState: videoState
        )
        manager.updateBoundaryDrag(
            segmentID: current.id,
            edge: .start,
            behavior: .singleEdgeMove,
            targetFrame: 60,
            subtitles: [current],
            videoState: videoState,
            totalFrames: 150,
            enableMagnetSnapping: false
        )

        #expect(manager.activeBoundaryDragFrame == 90)
        #expect(manager.segmentMoveInsertionCursorFrame == 90)
        #expect(manager.segmentMoveInsertionCursorRange?.startFrame == 60)
        #expect(manager.segmentMoveInsertionCursorRange?.endFrame == 90)
    }

    @Test func boundaryMoveUsesLeadingInsertionCursorWhenEndHandleDragsLeft() {
        let manager = SubtitleFrameTrackGestureManager()
        let current = SubtitleSegment(index: 1, start: 1.0, end: 2.0, text: "Current")
        let videoState = VideoPresentationState(
            currentTime: 0,
            duration: 4,
            currentFrame: 0,
            totalFrames: 120,
            fps: 30,
            resolution: .zero,
            sourceName: "short.mp4"
        )

        manager.beginBoundaryDrag(
            segmentID: current.id,
            edge: .end,
            behavior: .singleEdgeMove,
            subtitles: [current],
            videoState: videoState
        )
        manager.updateBoundaryDrag(
            segmentID: current.id,
            edge: .end,
            behavior: .singleEdgeMove,
            targetFrame: 30,
            subtitles: [current],
            videoState: videoState,
            totalFrames: 120,
            enableMagnetSnapping: false
        )

        #expect(manager.activeBoundaryDragFrame == 0)
        #expect(manager.segmentMoveInsertionCursorFrame == 0)
        #expect(manager.segmentMoveInsertionCursorRange?.startFrame == 0)
        #expect(manager.segmentMoveInsertionCursorRange?.endFrame == 30)
    }

    @Test func boundaryMoveFinishUsesStartFrameWhenStartHandleDragsRight() {
        let manager = SubtitleFrameTrackGestureManager()
        let current = SubtitleSegment(index: 1, start: 1.0, end: 2.0, text: "Current")
        let videoState = VideoPresentationState(
            currentTime: 0,
            duration: 5,
            currentFrame: 0,
            totalFrames: 150,
            fps: 30,
            resolution: .zero,
            sourceName: "short.mp4"
        )

        var commitPlan: SubtitleSegmentUXCommitPlan?
        var commitEdge: SubtitleBoundaryEdge?
        manager.callbacks = Self.callbacks(
            onApplySubtitleSegmentUXCommitPlan: { plan, edge in
                commitPlan = plan
                commitEdge = edge
            }
        )

        manager.beginBoundaryDrag(
            segmentID: current.id,
            edge: .start,
            behavior: .singleEdgeMove,
            subtitles: [current],
            videoState: videoState
        )
        manager.updateBoundaryDrag(
            segmentID: current.id,
            edge: .start,
            behavior: .singleEdgeMove,
            targetFrame: 60,
            subtitles: [current],
            videoState: videoState,
            totalFrames: 150,
            enableMagnetSnapping: false
        )

        manager.finishBoundaryDrag(
            segmentID: current.id,
            edge: .start,
            behavior: .singleEdgeMove,
            targetFrame: 60,
            subtitles: [current],
            videoState: videoState,
            totalFrames: 150,
            enableMagnetSnapping: false
        )

        guard case let .applyMove(segmentID, targetRange, _)? = commitPlan else {
            Issue.record("Expected move commit plan")
            return
        }
        #expect(segmentID == current.id)
        #expect(targetRange.startFrame == 60)
        #expect(targetRange.endFrame == 90)
        #expect(commitEdge == .start)
    }

    @Test func boundaryMoveFinishUsesEndFrameWhenEndHandleDragsLeft() {
        let manager = SubtitleFrameTrackGestureManager()
        let current = SubtitleSegment(index: 1, start: 1.0, end: 2.0, text: "Current")
        let videoState = VideoPresentationState(
            currentTime: 0,
            duration: 4,
            currentFrame: 0,
            totalFrames: 120,
            fps: 30,
            resolution: .zero,
            sourceName: "short.mp4"
        )

        var commitPlan: SubtitleSegmentUXCommitPlan?
        var commitEdge: SubtitleBoundaryEdge?
        manager.callbacks = Self.callbacks(
            onApplySubtitleSegmentUXCommitPlan: { plan, edge in
                commitPlan = plan
                commitEdge = edge
            }
        )

        manager.beginBoundaryDrag(
            segmentID: current.id,
            edge: .end,
            behavior: .singleEdgeMove,
            subtitles: [current],
            videoState: videoState
        )
        manager.updateBoundaryDrag(
            segmentID: current.id,
            edge: .end,
            behavior: .singleEdgeMove,
            targetFrame: 30,
            subtitles: [current],
            videoState: videoState,
            totalFrames: 120,
            enableMagnetSnapping: false
        )

        manager.finishBoundaryDrag(
            segmentID: current.id,
            edge: .end,
            behavior: .singleEdgeMove,
            targetFrame: 30,
            subtitles: [current],
            videoState: videoState,
            totalFrames: 120,
            enableMagnetSnapping: false
        )

        guard case let .applyMove(segmentID, targetRange, _)? = commitPlan else {
            Issue.record("Expected move commit plan")
            return
        }
        #expect(segmentID == current.id)
        #expect(targetRange.startFrame == 0)
        #expect(targetRange.endFrame == 30)
        #expect(commitEdge == .end)
    }

    @Test func boundaryMoveDoesNotAttachAcrossSingleGapWhenMagnetSnappingIsDisabled() {
        let manager = SubtitleFrameTrackGestureManager()
        let current = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "Current")
        let next = SubtitleSegment(index: 2, start: 2.0, end: 3.0, text: "Next")
        let timelineRows = SubtitleTimelineRows.rows(
            for: [current, next],
            duration: 3.0,
            fps: 30,
            includeLeading: false,
            includeTrailing: false
        )
        let videoState = VideoPresentationState(
            currentTime: 0,
            duration: 3,
            currentFrame: 0,
            totalFrames: 90,
            fps: 30,
            resolution: .zero,
            sourceName: "short.mp4"
        )
        var commitPlan: SubtitleSegmentUXCommitPlan?
        var commitEdge: SubtitleBoundaryEdge?
        manager.callbacks = Self.callbacks(
            onApplySubtitleSegmentUXCommitPlan: { plan, edge in
                commitPlan = plan
                commitEdge = edge
            }
        )

        manager.beginBoundaryDrag(
            segmentID: current.id,
            edge: .end,
            behavior: .singleEdgeMove,
            subtitles: timelineRows,
            videoState: videoState
        )
        manager.updateBoundaryDrag(
            segmentID: current.id,
            edge: .end,
            behavior: .singleEdgeMove,
            targetFrame: 45,
            subtitles: timelineRows,
            videoState: videoState,
            totalFrames: 90,
            enableMagnetSnapping: false
        )

        #expect(manager.activeBoundaryDragFrame == 45)
        #expect(manager.segmentMoveInsertionCursorFrame == 45)
        #expect(manager.segmentMoveInsertionCursorRange?.startFrame == 15)
        #expect(manager.segmentMoveInsertionCursorRange?.endFrame == 45)
        #expect(manager.activeBoundarySnapFeedback == nil)

        manager.finishBoundaryDrag(
            segmentID: current.id,
            edge: .end,
            behavior: .singleEdgeMove,
            targetFrame: 45,
            subtitles: timelineRows,
            videoState: videoState,
            totalFrames: 90,
            enableMagnetSnapping: false
        )

        guard case let .applyMove(segmentID, targetRange, _)? = commitPlan else {
            Issue.record("Expected move commit plan")
            return
        }
        #expect(segmentID == current.id)
        #expect(targetRange.startFrame == 15)
        #expect(targetRange.endFrame == 45)
        #expect(commitEdge == .end)
        #expect(manager.boundaryDragContext == nil)
        #expect(manager.boundaryDragRealRowsContext == nil)
    }

    @Test func boundaryDragReusesSessionSnapCandidateCacheAcrossPreviewAndRelease() {
        let manager = SubtitleFrameTrackGestureManager()
        let current = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "Current")
        let next = SubtitleSegment(index: 2, start: 2.0, end: 3.0, text: "Next")
        let timelineRows = SubtitleTimelineRows.rows(
            for: [current, next],
            duration: 4.0,
            fps: 30,
            includeLeading: false,
            includeTrailing: false
        )
        let videoState = VideoPresentationState(
            currentTime: 0,
            duration: 4,
            currentFrame: 0,
            totalFrames: 120,
            fps: 30,
            resolution: .zero,
            sourceName: "short.mp4"
        )
        var finishedTargetFrame: Int?
        manager.callbacks = Self.callbacks(
            onFinishSubtitleBoundaryDrag: { _, _, _, targetFrame in
                finishedTargetFrame = targetFrame
            }
        )

        manager.beginBoundaryDrag(
            segmentID: current.id,
            edge: .end,
            behavior: .singleEdge,
            subtitles: timelineRows,
            videoState: videoState
        )
        manager.updateBoundaryDrag(
            segmentID: current.id,
            edge: .end,
            behavior: .singleEdge,
            targetFrame: 44,
            subtitles: timelineRows,
            videoState: videoState,
            totalFrames: 120,
            cutCandidates: .exact(frames: [45], totalFrames: 120),
            enableMagnetSnapping: true
        )

        #expect(manager.activeBoundarySnapFeedback?.snapFrame == 45)
        #expect(manager.activeBoundarySnapFeedback?.candidateKind == "cut_exact")
        #expect(manager.boundaryDragAdjustmentSummary?.snapCandidateCacheBuildCount == 1)
        #expect(manager.boundaryDragAdjustmentSummary?.snapCandidateCacheReuseCount == 0)

        manager.updateBoundaryDrag(
            segmentID: current.id,
            edge: .end,
            behavior: .singleEdge,
            targetFrame: 44,
            subtitles: timelineRows,
            videoState: videoState,
            totalFrames: 120,
            cutCandidates: .empty,
            enableMagnetSnapping: true
        )

        #expect(manager.activeBoundarySnapFeedback?.snapFrame == 45)
        #expect(manager.activeBoundarySnapFeedback?.candidateKind == "cut_exact")
        #expect(manager.boundaryDragAdjustmentSummary?.snapCandidateCacheBuildCount == 1)
        #expect(manager.boundaryDragAdjustmentSummary?.snapCandidateCacheReuseCount == 1)
        #expect(manager.boundaryDragAdjustmentSummary?.snapCandidateCacheCutCandidateCount == 1)

        manager.finishBoundaryDrag(
            segmentID: current.id,
            edge: .end,
            behavior: .singleEdge,
            targetFrame: 44,
            subtitles: timelineRows,
            videoState: videoState,
            totalFrames: 120,
            cutCandidates: .empty,
            enableMagnetSnapping: true
        )

        #expect(finishedTargetFrame == 45)
        #expect(manager.boundaryDragSnapCandidateCache == nil)
    }

    private static func callbacks(
        onBeginSubtitleBoundaryDrag: @escaping (UUID, SubtitleBoundaryEdge, SubtitleBoundaryDragBehavior) -> Void = { _, _, _ in },
        onFinishSubtitleBoundaryDrag: @escaping (UUID, SubtitleBoundaryEdge, SubtitleBoundaryDragBehavior, Int) -> Void = { _, _, _, _ in },
        onCancelSubtitleBoundaryDrag: @escaping () -> Void = {},
        onRequestSubtitleMergeProposal: @escaping (SubtitleSegmentMergeProposal) -> Void = { _ in },
        onApplySubtitleSegmentUXCommitPlan: @escaping (SubtitleSegmentUXCommitPlan, SubtitleBoundaryEdge) -> Void = { _, _ in },
        onBeginSubtitleSegmentMove: @escaping (UUID) -> Void = { _ in },
        onFinishSubtitleSegmentMove: @escaping (UUID, Int) -> Void = { _, _ in },
        committedSubtitleStartFrame: @escaping (UUID, Int) -> Int? = { _, targetStartFrame in
            targetStartFrame
        },
        onCancelSubtitleSegmentMove: @escaping (UUID) -> Void = { _ in },
        onFinishSubtitleSelectionMove: @escaping (SubtitleSegmentSelectionActionState, Int) -> Void = { _, _ in },
        onUserNavigationStarted: @escaping () -> Void = {},
        onScrubToFrame: @escaping (Int, Bool) -> Void = { _, _ in },
        onCommitSubtitleMoveToFrame: ((Int) -> Void)? = nil
    ) -> SubtitleFrameTrackGestureCallbacks {
        SubtitleFrameTrackGestureCallbacks(
            onCancelSubtitleSelectionMove: {},
            onBeginSubtitleBoundaryDrag: onBeginSubtitleBoundaryDrag,
            onFinishSubtitleBoundaryDrag: onFinishSubtitleBoundaryDrag,
            onCancelSubtitleBoundaryDrag: onCancelSubtitleBoundaryDrag,
            onRequestSubtitleMergeProposal: onRequestSubtitleMergeProposal,
            onApplySubtitleSegmentUXCommitPlan: onApplySubtitleSegmentUXCommitPlan,
            onBeginSubtitleSelectionMove: { _ in },
            onFinishSubtitleSelectionMove: onFinishSubtitleSelectionMove,
            onBeginSubtitleSegmentMove: onBeginSubtitleSegmentMove,
            onFinishSubtitleSegmentMove: { segmentID, targetStartFrame in
                onFinishSubtitleSegmentMove(segmentID, targetStartFrame)
                return committedSubtitleStartFrame(
                    segmentID,
                    targetStartFrame
                )
            },
            onCancelSubtitleSegmentMove: onCancelSubtitleSegmentMove,
            onTouchSelectSubtitleSegment: { _ in },
            onCancelSubtitleSelectionAction: {},
            onUserNavigationStarted: onUserNavigationStarted,
            onScrubToFrame: onScrubToFrame,
            onCommitSubtitleMoveToFrame:
                onCommitSubtitleMoveToFrame
                ?? { frame in onScrubToFrame(frame, true) }
        )
    }
}
