import CoreGraphics
import Combine
import Foundation
import Testing
import UIKit
@testable import Taption

struct ClipReorderModeCoordinatorTests {
    @Test func filmstripAnchorsUseTheRenderedCardLayoutAfterResize() {
        for width: CGFloat in [320, 599, 600, 1024] {
            let layout = ClipReorderCardSlotLayoutPolicy.resolve(
                viewportWidth: width,
                isCompact: width < 600
            )
            for index in [0, 7, 19] {
                for anchor: CGFloat in [0, 0.5, 1] {
                    let offset = layout.scrollOffset(
                        cardIndex: index, viewportWidth: width, anchorX: anchor
                    )
                    let cardStart = layout.horizontalInset
                        + CGFloat(index) * (layout.slotWidth + layout.interCardSpacing)
                    #expect(abs(cardStart + layout.slotWidth * anchor - offset - width * anchor) < 0.0001)
                }
            }
        }
    }

    @MainActor
    @Test func playbackFramesKeepSelectionStableAndStoppedScrubPublishesOnce() {
        let clips = (0..<3).map {
            Self.clip(id: "clip_\($0)", order: $0, sourceSize: CGSize(width: 16, height: 9))
        }
        let model = ContentViewModel(previewMode: false)
        model.nleTimelinePrimaryFPS = 30
        model.nleTimelineClips = clips
        let coordinator = ClipReorderModeCoordinator()
        #expect(coordinator.begin(
            documentSnapshot: Self.documentSnapshot(clips: clips),
            clips: clips, preferredClipID: "clip_0"
        ))
        coordinator.followSelection(from: model)
        var targets: [String] = []
        let subscription = coordinator.navigationTargets.sink { targets.append($0) }
        defer { subscription.cancel(); coordinator.finish() }
        model.isPlaying = true
        let frame = clips[2].timelineStartFrame
        model.playTimePublisher.send((currentTime: Double(frame) / 30, currentFrame: frame))
        #expect(coordinator.presentation.activeClipID == "clip_0")
        #expect(targets.isEmpty)
        model.isPlaying = false
        model.playTimePublisher.send((currentTime: Double(frame) / 30, currentFrame: frame))
        #expect(coordinator.presentation.activeClipID == "clip_2")
        #expect(targets == ["clip_2"])
        #expect(coordinator.select(clipID: "clip_2"))
        #expect(targets == ["clip_2", "clip_2"])
        #expect(!coordinator.select(clipID: "missing"))
        #expect(targets.count == 2)
    }

    @MainActor
    @Test func coordinatorRetainsTheEntryWaveformSnapshotForTheSession() {
        let clips = (0..<2).map {
            Self.clip(id: "clip_\($0)", order: $0, sourceSize: CGSize(width: 16, height: 9))
        }
        let cache = WaveformLowResolutionCache.build(
            peaks: Array(repeating: Float(0.5), count: 60),
            duration: 2,
            fps: 30,
            sourceID: "coordinator-entry-waveform"
        )
        let snapshot = Self.documentSnapshot(
            clips: clips,
            waveformSourceID: cache.descriptor.sourceID,
            waveformRevision: 91,
            waveformCache: cache,
            waveformSourceTotalFrames: 60
        )
        let coordinator = ClipReorderModeCoordinator()

        #expect(coordinator.begin(
            documentSnapshot: snapshot,
            clips: clips,
            preferredClipID: "clip_0"
        ))
        #expect(coordinator.documentSnapshot?.waveformSourceID == cache.descriptor.sourceID)
        #expect(coordinator.documentSnapshot?.waveformRevision == 91)
        #expect(coordinator.documentSnapshot?.waveformCache?.descriptor.sourceID
            == cache.descriptor.sourceID)
        #expect(coordinator.documentSnapshot?.waveformSourceTotalFrames == 60)
        coordinator.finish()
    }

    @MainActor
    @Test func filmstripOffsetsApplySynchronouslyAndClampAtBothEnds() {
        let scrollView = UIScrollView(frame: CGRect(x: 0, y: 0, width: 320, height: 200))
        scrollView.contentSize = CGSize(width: 2000, height: 400)
        scrollView.contentOffset.y = 17
        let driver = ClipReorderFilmstripScrollDriver()
        driver.scrollView = scrollView
        for sample in 0..<240 {
            let requested = CGFloat(sample % 2 == 0 ? sample * 10 : -sample)
            let expected = min(1680, max(0, requested))
            #expect(driver.scroll(to: requested) == expected)
            #expect(scrollView.contentOffset == CGPoint(x: expected, y: 17))
        }
        let previous = scrollView.contentOffset
        #expect(driver.scroll(to: .nan) == nil)
        #expect(scrollView.contentOffset == previous)
        driver.scrollView = nil
        #expect(driver.scroll(to: 200) == nil)
    }

    @MainActor
    @Test func scrubPositionBusSelectsClipInsideEveryInputWithoutSeekingBack() {
        let clips = (0..<3).map {
            Self.clip(id: "clip_\($0)", order: $0, sourceSize: CGSize(width: 16, height: 9))
        }
        let model = ContentViewModel(previewMode: false)
        model.nleTimelinePrimaryFPS = 30
        model.nleTimelineClips = clips
        let coordinator = ClipReorderModeCoordinator()
        #expect(coordinator.begin(
            documentSnapshot: Self.documentSnapshot(clips: clips),
            clips: clips,
            preferredClipID: "clip_0"
        ))
        coordinator.followSelection(from: model)
        let canonicalFrame = model.videoState.currentFrame
        var navigationEventCount = 0
        let subscription = coordinator.navigationTargets.sink { clipID in
            navigationEventCount += 1
            #expect(coordinator.presentation.activeClipID == clipID)
        }
        defer { subscription.cancel() }
        for sample in 0..<240 {
            let clip = clips[sample % clips.count]
            model.playTimePublisher.send((
                currentTime: Double(clip.timelineStartFrame) / 30,
                currentFrame: clip.timelineStartFrame
            ))
            #expect(coordinator.presentation.activeClipID == clip.id)
            #expect(model.videoState.currentFrame == canonicalFrame)
        }
        let revision = coordinator.navigationRevision
        #expect(navigationEventCount == 239)
        model.playTimePublisher.send((currentTime: 0, currentFrame: clips[2].timelineStartFrame + 1))
        #expect(coordinator.navigationRevision == revision)
        coordinator.finish()
        model.playTimePublisher.send((currentTime: 0, currentFrame: 0))
        #expect(coordinator.presentation == .idle)
    }

    @MainActor
    @Test func externalSelectionAndPlayheadFollowWithoutSeekingBack() {
        let clips = (0..<3).map {
            Self.clip(id: "clip_\($0)", order: $0, sourceSize: CGSize(width: 16, height: 9))
        }
        let model = ContentViewModel(previewMode: false)
        model.nleTimelinePrimaryFPS = 30
        model.nleTimelineClips = clips
        let coordinator = ClipReorderModeCoordinator()
        #expect(coordinator.begin(
            documentSnapshot: Self.documentSnapshot(clips: clips),
            clips: clips,
            preferredClipID: "clip_0"
        ))
        coordinator.followSelection(from: model)
        let initialFrame = model.videoState.currentFrame
        model.selectedNLEClipID = "clip_2"
        #expect(coordinator.presentation.activeClipID == "clip_2")
        #expect(model.videoState.currentFrame == initialFrame)
        model.videoState.currentFrame = clips[1].timelineStartFrame
        #expect(coordinator.presentation.activeClipID == "clip_1")
        #expect(model.videoState.currentFrame == clips[1].timelineStartFrame)
        let navigationRevision = coordinator.navigationRevision
        model.videoState.currentFrame += 1
        #expect(coordinator.navigationRevision == navigationRevision)
        coordinator.finish()
        model.selectedNLEClipID = "clip_0"
        #expect(coordinator.presentation == .idle)
    }

    @MainActor
    private final class SubtitlePreviewProbe:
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
            return .init(
                applied: true,
                revision: packet.revision,
                elapsedMilliseconds: 0,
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
                elapsedMilliseconds: 0,
                visibleNodeCount: packet.effectiveFrameRangeCount
            )
        }
    }

    @MainActor
    private final class SubtitlePreviewCountingProbe:
        SubtitleTimelineCommittedPresentationConsumer {
        private(set) var livePacketCount = 0
        private(set) var allLivePacketsChanged = true
        private(set) var lastFrameRangeCount = 0

        func applyCommittedSubtitlePresentation(
            _ packet: SubtitleTimelineCommittedPresentationPacket
        ) -> SubtitleTimelineCommittedPresentationReceipt {
            .init(
                applied: true,
                revision: packet.revision,
                elapsedMilliseconds: 0,
                visibleNodeCount: packet.snapshot.segments.count
            )
        }

        func applyLiveSubtitlePresentation(
            _ packet: SubtitleTimelineLivePresentationPacket
        ) -> SubtitleTimelineLivePresentationReceipt {
            livePacketCount += 1
            allLivePacketsChanged = allLivePacketsChanged
                && packet.phase == .changed
            lastFrameRangeCount = packet.effectiveFrameRangeCount
            return .init(
                applied: true,
                generation: packet.generation,
                elapsedMilliseconds: 0,
                visibleNodeCount: packet.effectiveFrameRangeCount
            )
        }
    }

    @MainActor
    @Test func fiveClipsPublishFiveAspectRatioThumbnailsAndStableMoves() {
        let clips = (0..<5).map { index in
            Self.clip(
                id: "clip_\(index)",
                order: index,
                sourceSize: index == 2
                    ? CGSize(width: 1080, height: 1920)
                    : index == 4
                        ? CGSize(width: 4096, height: 1024)
                        : CGSize(width: 1920, height: 1080)
            )
        }
        let coordinator = ClipReorderModeCoordinator()
        let snapshot = Self.documentSnapshot(clips: clips)

        #expect(coordinator.begin(
            documentSnapshot: snapshot,
            clips: clips,
            preferredClipID: "clip_2",
            expectedTimelineRevision: 1
        ))
        #expect(coordinator.presentation.isActive)
        #expect(coordinator.presentation.orderedThumbnails.count == 5)
        #expect(coordinator.presentation.activeClipID == "clip_2")
        #expect(coordinator.presentation.orderedThumbnails[2].aspectRatio == 0.5625)
        #expect(coordinator.presentation.orderedThumbnails[4].aspectRatio == 4)
        #expect(coordinator.select(clipID: "clip_4"))
        #expect(coordinator.presentation.activeClipID == "clip_4")
        #expect(coordinator.presentation.draggedClipID == nil)
        #expect(!coordinator.select(clipID: "missing"))
        #expect(coordinator.expectedTimelineRevision == 1)
        #expect(coordinator.expectedSubtitleSourceRevision == 0)
        coordinator.recordExpectedSubtitleSourceRevision(4)
        #expect(coordinator.expectedSubtitleSourceRevision == 4)

        let order = coordinator.move(clipID: "clip_2", to: 0)
        #expect(order == ["clip_2", "clip_0", "clip_1", "clip_3", "clip_4"])
        #expect(coordinator.presentation.hasChanges)
        #expect(coordinator.presentation.draggedClipID == "clip_2")
        coordinator.endDrag()
        #expect(coordinator.presentation.draggedClipID == nil)
        #expect(coordinator.documentSnapshot == snapshot)

        coordinator.finish()
        #expect(coordinator.presentation == .idle)
        #expect(coordinator.documentSnapshot == nil)
        #expect(coordinator.expectedTimelineRevision == nil)
        #expect(coordinator.expectedSubtitleSourceRevision == nil)
    }

    @MainActor
    @Test func presentationSubtitlesAffectOnlyClipThumbnailText() {
        let clips = [
            Self.clip(
                id: "clip_0",
                order: 0,
                sourceSize: CGSize(width: 16, height: 9)
            ),
            Self.clip(
                id: "clip_1",
                order: 1,
                sourceSize: CGSize(width: 16, height: 9)
            )
        ]
        let source = SubtitleSegment(
            index: 1,
            start: 0,
            end: 0.5,
            text: "Original"
        )
        let presentation = source.updatingText("Translation")
        let documentSnapshot = Self.documentSnapshot(
            clips: clips,
            subtitles: [source]
        )
        let coordinator = ClipReorderModeCoordinator()

        #expect(coordinator.begin(
            documentSnapshot: documentSnapshot,
            clips: clips,
            preferredClipID: "clip_0",
            presentationSubtitles: [presentation]
        ))
        #expect(
            coordinator.presentation.orderedThumbnails[0].subtitleTexts
                == ["Translation"]
        )
        #expect(coordinator.documentSnapshot?.subtitles == [source])
        coordinator.finish()
    }

    @MainActor
    @Test func successiveDragAndButtonMovesPublishOneStableIDPermutation() {
        let clips = (0..<4).map {
            Self.clip(
                id: "clip_\($0)",
                order: $0,
                sourceSize: CGSize(width: 16, height: 9)
            )
        }
        let coordinator = ClipReorderModeCoordinator()
        #expect(coordinator.begin(
            documentSnapshot: Self.documentSnapshot(clips: clips),
            clips: clips,
            preferredClipID: "clip_1"
        ))

        // Long-press drag and arrow buttons share the stable-ID coordinator
        // path; each callback publishes before the next input sample.
        #expect(coordinator.move(clipID: "clip_1", to: 3) == [
            "clip_0", "clip_2", "clip_3", "clip_1"
        ])
        #expect(coordinator.presentation.orderedThumbnails.map(\.id) == [
            "clip_0", "clip_2", "clip_3", "clip_1"
        ])
        #expect(coordinator.presentation.draggedClipID == "clip_1")
        #expect(coordinator.move(clipID: "clip_1", to: 2) == [
            "clip_0", "clip_2", "clip_1", "clip_3"
        ])
        #expect(coordinator.presentation.revision == 2)
        #expect(coordinator.presentation.orderedThumbnails.map(\.id) == [
            "clip_0", "clip_2", "clip_1", "clip_3"
        ])
        #expect(coordinator.presentation.draggedClipID == "clip_1")
        coordinator.endDrag()
        #expect(coordinator.presentation.draggedClipID == nil)
    }

    @MainActor
    @Test func productionCoordinatorConsumesValidatedProjectionCache() throws {
        let clips = (0..<3).map {
            Self.clip(
                id: "clip_\($0)",
                order: $0,
                sourceSize: CGSize(width: 16, height: 9)
            )
        }
        let snapshot = Self.documentSnapshot(clips: clips)
        let projectionCache = try #require(
            NLEClipEditSessionEngineAdapter.makeProjectionCache(
                clips: clips,
                subtitles: [],
                transitions: [],
                timelineFPS: 30
            )
        )
        let coordinator = ClipReorderModeCoordinator()
        #expect(coordinator.begin(
            documentSnapshot: snapshot,
            clips: clips,
            preferredClipID: "clip_1",
            projectionCache: projectionCache
        ))
        #expect(coordinator.usedProjectionCache)
        #expect(coordinator.moveForLivePreview(clipID: "clip_1", to: 2))
        #expect(coordinator.presentation.orderedThumbnails.map(\.id) == [
            "clip_0", "clip_2", "clip_1"
        ])
        coordinator.finish()
    }

    @MainActor
    @Test func duplicateSubtitleIdentityFailsClosedWithoutDictionaryTrap() {
        let clips = (0..<2).map {
            Self.clip(
                id: "clip_\($0)",
                order: $0,
                sourceSize: CGSize(width: 16, height: 9)
            )
        }
        let duplicateID = UUID()
        let subtitles = [
            SubtitleSegment(
                id: duplicateID,
                index: 1,
                start: 0,
                end: 0.5,
                text: "first"
            ),
            SubtitleSegment(
                id: duplicateID,
                index: 2,
                start: 0.5,
                end: 1,
                text: "second"
            )
        ]
        #expect(NLEClipEditSessionEngineAdapter.makeProjectionCache(
            clips: clips,
            subtitles: subtitles,
            transitions: [],
            timelineFPS: 30
        ) == nil)
        #expect(NLEClipEditSessionEngineAdapter.begin(
            clips: clips,
            subtitles: subtitles,
            transitions: [],
            selectedClipID: clips[0].id,
            timelineFPS: 30
        ) == nil)
    }

    @MainActor
    @Test func oneDragCanMoveMiddleThenContinueToFinalSlot() {
        let clips = (0..<4).map {
            Self.clip(
                id: "clip_\($0)",
                order: $0,
                sourceSize: CGSize(width: 16, height: 9)
            )
        }
        let coordinator = ClipReorderModeCoordinator()
        #expect(coordinator.begin(
            documentSnapshot: Self.documentSnapshot(clips: clips),
            clips: clips,
            preferredClipID: "clip_1"
        ))

        #expect(coordinator.move(clipID: "clip_1", to: 2) == [
            "clip_0", "clip_2", "clip_1", "clip_3"
        ])
        #expect(coordinator.move(clipID: "clip_1", to: 3) == [
            "clip_0", "clip_2", "clip_3", "clip_1"
        ])
        #expect(coordinator.presentation.orderedThumbnails.map(\.id).last == "clip_1")
        #expect(coordinator.presentation.draggedClipID == "clip_1")
    }

    @MainActor
    @Test func selectingAlreadyActiveClipDoesNotRepublishPresentation() {
        let clips = (0..<2).map {
            Self.clip(
                id: "clip_\($0)",
                order: $0,
                sourceSize: CGSize(width: 16, height: 9)
            )
        }
        let coordinator = ClipReorderModeCoordinator()
        #expect(coordinator.begin(
            documentSnapshot: Self.documentSnapshot(clips: clips),
            clips: clips,
            preferredClipID: "clip_0"
        ))
        var publicationCount = 0
        let cancellable = coordinator.$presentation.dropFirst().sink { _ in
            publicationCount += 1
        }

        #expect(coordinator.select(clipID: "clip_0"))
        #expect(publicationCount == 0)
        #expect(coordinator.select(clipID: "clip_1"))
        #expect(publicationCount == 1)
        withExtendedLifetime(cancellable) {}
    }

    @MainActor
    @Test func documentPreviewSchedulerKeepsOnlyNewestOrderUntilDisplayConsumption() {
        let clips = (0..<3).map {
            Self.clip(
                id: "clip_\($0)",
                order: $0,
                sourceSize: CGSize(width: 16, height: 9)
            )
        }
        let refreshCoordinator = SceneDisplayRefreshCoordinator(
            sceneID: .init(rawValue: "clip-reorder-scheduler-test")
        )
        let scheduler = ClipReorderDocumentPreviewScheduler(
            refreshCoordinator: refreshCoordinator
        )
        let coordinator = ClipReorderModeCoordinator(
            documentPreviewScheduler: scheduler
        )
        #expect(coordinator.begin(
            documentSnapshot: Self.documentSnapshot(clips: clips),
            clips: clips,
            preferredClipID: "clip_1"
        ))
        var consumed: [Int] = []
        coordinator.scheduleDocumentPreview { consumed.append(1) }
        coordinator.scheduleDocumentPreview { consumed.append(2) }

        #expect(consumed.isEmpty)
        refreshCoordinator.displayLinkTickForTesting()
        #expect(consumed == [2])
        #expect(!coordinator.flushScheduledDocumentPreview())
        coordinator.finish()
    }

    @MainActor
    @Test func currentDocumentPreviewConsumesOnlyTheLatestPermutation() {
        let clips = (0..<4).map {
            Self.clip(
                id: "clip_\($0)",
                order: $0,
                sourceSize: CGSize(width: 16, height: 9)
            )
        }
        let refreshCoordinator = SceneDisplayRefreshCoordinator(
            sceneID: .init(rawValue: "clip-reorder-current-preview-test")
        )
        let coordinator = ClipReorderModeCoordinator(
            documentPreviewScheduler: ClipReorderDocumentPreviewScheduler(
                refreshCoordinator: refreshCoordinator
            )
        )
        #expect(coordinator.begin(
            documentSnapshot: Self.documentSnapshot(clips: clips),
            clips: clips,
            preferredClipID: "clip_1"
        ))
        #expect(coordinator.moveForLivePreview(clipID: "clip_1", to: 2))
        coordinator.scheduleCurrentDocumentOrderPreview { _, _ in
            Issue.record("Superseded preview must not run")
        }
        #expect(coordinator.moveForLivePreview(clipID: "clip_1", to: 3))
        var consumedOrder: [String] = []
        var consumedActiveID: String?
        coordinator.scheduleCurrentDocumentOrderPreview { orderedClipIDs, activeClipID in
            consumedOrder = orderedClipIDs
            consumedActiveID = activeClipID
        }

        refreshCoordinator.displayLinkTickForTesting()
        #expect(consumedOrder == ["clip_0", "clip_2", "clip_3", "clip_1"])
        #expect(consumedActiveID == "clip_1")
        coordinator.finish()
    }

    @MainActor
    @Test func resetRestoresEntryOrderWithoutLeavingTheSession() {
        let clips = (0..<4).map {
            Self.clip(
                id: "clip_\($0)",
                order: $0,
                sourceSize: CGSize(width: 16, height: 9)
            )
        }
        let coordinator = ClipReorderModeCoordinator()
        #expect(coordinator.begin(
            documentSnapshot: Self.documentSnapshot(clips: clips),
            clips: clips,
            preferredClipID: "clip_2"
        ))
        #expect(coordinator.presentation.sourceClipIDs == [
            "clip_0", "clip_1", "clip_2", "clip_3"
        ])
        #expect(coordinator.reset() == nil)
        #expect(coordinator.move(clipID: "clip_2", to: 0) != nil)

        #expect(coordinator.reset() != nil)
        #expect(coordinator.presentation.isActive)
        #expect(coordinator.presentation.activeClipID == "clip_2")
        #expect(coordinator.presentation.orderedThumbnails.map(\.id) == [
            "clip_0", "clip_1", "clip_2", "clip_3"
        ])
        #expect(!coordinator.presentation.hasChanges)
        #expect(coordinator.presentation.draggedClipID == nil)
        #expect(coordinator.reset() == nil)
    }

    @Test func filmstripSeekPolicyClampsBothEndsAndReflectsViewportRatio() {
        #expect(ClipReorderFilmstripSeekPolicy.thumbWidth(
            trackWidth: 200,
            contentWidth: 1_000,
            viewportWidth: 250
        ) == 50)
        #expect(ClipReorderFilmstripSeekPolicy.thumbWidth(
            trackWidth: 200,
            contentWidth: 180,
            viewportWidth: 200
        ) == 200)
        #expect(ClipReorderFilmstripSeekPolicy.contentOffset(
            locationX: -20,
            trackWidth: 200,
            thumbWidth: 50,
            maximumOffsetX: 750
        ) == 0)
        #expect(ClipReorderFilmstripSeekPolicy.contentOffset(
            locationX: 220,
            trackWidth: 200,
            thumbWidth: 50,
            maximumOffsetX: 750
        ) == 750)
        #expect(ClipReorderFilmstripSeekPolicy.contentOffset(
            locationX: 100,
            trackWidth: 200,
            thumbWidth: 50,
            maximumOffsetX: 750
        ) == 375)
        #expect(ClipReorderFilmstripSeekPolicy.thumbWidth(
            trackWidth: .nan,
            contentWidth: 1_000,
            viewportWidth: 250
        ) == 0)
        #expect(ClipReorderFilmstripSeekPolicy.contentOffset(
            locationX: .nan,
            trackWidth: 200,
            thumbWidth: 50,
            maximumOffsetX: 750
        ) == 0)
    }

    @Test func filmstripPanTranslationUsesTheSameResponseAsTheSeekBar() {
        let translatedForward = ClipReorderFilmstripSeekPolicy.translatedContentOffset(
            startOffsetX: 375,
            translationX: 25,
            trackWidth: 200,
            thumbWidth: 50,
            maximumOffsetX: 750
        )
        let translatedBackward = ClipReorderFilmstripSeekPolicy.translatedContentOffset(
            startOffsetX: 375,
            translationX: -25,
            trackWidth: 200,
            thumbWidth: 50,
            maximumOffsetX: 750
        )

        #expect(abs(translatedForward - ClipReorderFilmstripSeekPolicy.contentOffset(
            locationX: 75,
            trackWidth: 200,
            thumbWidth: 50,
            maximumOffsetX: 750
        )) < 0.001)
        #expect(abs(translatedBackward - ClipReorderFilmstripSeekPolicy.contentOffset(
            locationX: 125,
            trackWidth: 200,
            thumbWidth: 50,
            maximumOffsetX: 750
        )) < 0.001)
    }

    @Test func targetResolverUsesBinarySlotsAndAdjacentHysteresis() {
        let centers: [CGFloat] = [50, 150, 300, 520]
        #expect(ClipReorderTargetIndexResolver.completeOrderedCenters(
            clipIDs: ["a", "b"],
            framesByClipID: [
                "a": CGRect(x: 200, y: 0, width: 100, height: 50),
                "b": CGRect(x: 20, y: 0, width: 100, height: 50)
            ],
            spacing: 12
        ) == [70, 182])
        #expect(ClipReorderTargetIndexResolver.completeOrderedCenters(
            clipIDs: ["a", "b"],
            framesByClipID: [
                "a": CGRect(x: 200, y: 0, width: 100, height: 50)
            ],
            spacing: 8
        ) == nil)
        #expect(ClipReorderTargetIndexResolver.targetIndex(
            pointerX: 12,
            orderedCenters: centers,
            currentIndex: nil,
            hysteresis: 8
        ) == 0)
        #expect(ClipReorderTargetIndexResolver.targetIndex(
            pointerX: 224,
            orderedCenters: centers,
            currentIndex: 1,
            hysteresis: 8
        ) == 1)
        #expect(ClipReorderTargetIndexResolver.targetIndex(
            pointerX: 234,
            orderedCenters: centers,
            currentIndex: 1,
            hysteresis: 8
        ) == 2)
        #expect(ClipReorderTargetIndexResolver.targetIndex(
            pointerX: 900,
            orderedCenters: centers,
            currentIndex: 2,
            hysteresis: 8
        ) == 3)
    }

    @Test func targetResolverKeepsResponsiveSpacingExactThroughClip233() throws {
        let clipIDs = (0..<233).map { "clip_\($0)" }
        let width: CGFloat = 100
        for spacing in [CGFloat(8), 12] {
            let framesByClipID = Dictionary(uniqueKeysWithValues: clipIDs.enumerated().map {
                index, clipID in
                (
                    clipID,
                    CGRect(
                        x: 16 + CGFloat(index) * (width + spacing),
                        y: 0,
                        width: width,
                        height: 50
                    )
                )
            })
            let centers = try #require(
                ClipReorderTargetIndexResolver.completeOrderedCenters(
                    clipIDs: clipIDs,
                    framesByClipID: framesByClipID,
                    spacing: spacing
                )
            )
            for index in [0, 116, 232] {
                #expect(centers[index] == framesByClipID[clipIDs[index]]?.midX)
            }
        }
    }

    @Test func dragGeometryRejectsTransientNonFiniteLayoutBeforeOffsetPublication() {
        let frame = CGRect(x: 120, y: 24, width: 160, height: 90)
        #expect(ClipReorderDragGeometryPolicy.isUsable(frame: frame))
        #expect(ClipReorderDragGeometryPolicy.grabOffset(
            startLocation: CGPoint(x: 190, y: 65),
            frame: frame
        ) == CGSize(width: -10, height: -4))
        #expect(ClipReorderDragGeometryPolicy.translation(
            pointer: CGPoint(x: 250, y: 80),
            grabOffset: CGSize(width: 10, height: 4),
            frame: frame
        ) == CGSize(width: 40, height: 7))

        #expect(!ClipReorderDragGeometryPolicy.isUsable(frame: .null))
        #expect(!ClipReorderDragGeometryPolicy.isUsable(
            frame: CGRect(x: 0, y: 0, width: 160, height: 0)
        ))
        #expect(ClipReorderDragGeometryPolicy.translation(
            pointer: CGPoint(x: CGFloat.nan, y: 80),
            grabOffset: .zero,
            frame: frame
        ) == nil)
        #expect(ClipReorderDragGeometryPolicy.translation(
            pointer: CGPoint(x: 250, y: 80),
            grabOffset: .zero,
            frame: CGRect(x: CGFloat.infinity, y: 0, width: 160, height: 90)
        ) == nil)
        let derivedCoordinateOverflow = CGRect(
            x: CGFloat.greatestFiniteMagnitude,
            y: 0,
            width: CGFloat.greatestFiniteMagnitude,
            height: 90
        )
        #expect(!ClipReorderDragGeometryPolicy.isUsable(
            frame: derivedCoordinateOverflow
        ))
        #expect(ClipReorderDragGeometryPolicy.grabOffset(
            startLocation: .zero,
            frame: derivedCoordinateOverflow
        ) == nil)
    }

    @MainActor
    @Test func pointerSamplesPublishOnlyThroughTheIsolatedLiftedThumbnailState() {
        let state = ClipReorderDragPointerState()
        var publicationCount = 0
        let cancellable = state.objectWillChange.sink {
            publicationCount += 1
        }
        let first = CGPoint(x: 120, y: 48)
        let second = CGPoint(x: 180, y: 52)

        state.publish(first)
        state.publish(first)
        state.publish(second)

        #expect(state.location == second)
        #expect(publicationCount == 2)

        let pendingFrames = [
            "clip_0": CGRect(x: 10, y: 0, width: 120, height: 68)
        ]
        state.retainPendingThumbnailFrames(pendingFrames)
        #expect(state.consumePendingThumbnailFrames() == pendingFrames)
        #expect(state.consumePendingThumbnailFrames() == nil)
        withExtendedLifetime(cancellable) {}
    }

    @Test func thumbnailLayoutAlwaysProducesFinitePositiveMaskGeometry() throws {
        let ratio = try #require(ClipReorderThumbnailLayoutPolicy.aspectRatio(
            width: 1920,
            height: 1080
        ))
        #expect(abs(ratio - (16.0 / 9.0)) < 0.000_001)
        #expect(ClipReorderThumbnailLayoutPolicy.aspectRatio(
            width: CGFloat.greatestFiniteMagnitude,
            height: CGFloat.leastNormalMagnitude
        ) == nil)

        let normalSize = ClipReorderThumbnailLayoutPolicy.displaySize(
            proposedHeight: 90,
            slotWidth: 160
        )
        #expect(abs(normalSize.width - 160) < 0.000_001)
        #expect(abs(normalSize.height - 90) < 0.000_001)

        let malformedInputs: [(CGFloat, CGFloat)] = [
            (CGFloat.nan, CGFloat.nan),
            (CGFloat.infinity, 160),
            (90, CGFloat.infinity),
            (90, CGFloat.greatestFiniteMagnitude),
            (90, CGFloat.leastNonzeroMagnitude)
        ]
        for (height, slotWidth) in malformedInputs {
            let size = ClipReorderThumbnailLayoutPolicy.displaySize(
                proposedHeight: height,
                slotWidth: slotWidth
            )
            #expect(size.width.isFinite)
            #expect(size.height.isFinite)
            #expect(size.width > 0)
            #expect(size.height > 0)
        }
    }

    @Test func touchpadLayoutReservesFooterAndClampsSpecialLineInset() {
        let zero = ClipReorderTouchpadLayout.resolve(
            containerHeight: 0,
            requestedTopInset: 40
        )
        #expect(zero == ClipReorderTouchpadLayout(
            topInset: 0,
            filmstripHeight: 0,
            thumbnailHeight: 0,
            columnHeight: 0
        ))

        let short = ClipReorderTouchpadLayout.resolve(
            containerHeight: 80,
            requestedTopInset: 40
        )
        #expect(short.topInset == 16)
        #expect(short.filmstripHeight == 0)
        #expect(short.thumbnailHeight == 0)
        #expect(short.columnHeight == 0)

        let regular = ClipReorderTouchpadLayout.resolve(
            containerHeight: 360,
            requestedTopInset: 72
        )
        #expect(regular.topInset == 72)
        #expect(regular.filmstripHeight == 224)
        #expect(regular.columnHeight == regular.filmstripHeight)
        #expect(abs(regular.thumbnailHeight - 67.2) < 0.000_001)
        #expect(
            regular.topInset + regular.filmstripHeight
                + ClipReorderTouchpadLayout.regularFooterHeight
                + ClipReorderTouchpadLayout.stackSpacing
                + ClipReorderTouchpadLayout.bottomPadding
            == 360
        )

        let compactComplete = ClipReorderTouchpadLayout.resolve(
            containerHeight: ClipReorderTouchpadLayout.minimumCompleteHeight,
            requestedTopInset: ClipReorderTouchpadLayout.compactTopInset,
            isCompact: true
        )
        #expect(compactComplete.topInset == 12)
        #expect(compactComplete.filmstripHeight == 162)
        #expect(compactComplete.thumbnailHeight == 54)
        #expect(ClipReorderTouchpadLayout.compactFooterHeight == 92)
        #expect(
            compactComplete.columnHeight
                - compactComplete.thumbnailHeight
                - ClipEditSubtitleViewportLayoutPolicy.cardSpacing
                - ClipEditSubtitleViewportLayoutPolicy.viewportHeight
                - ClipEditSubtitleViewportLayoutPolicy.cardSpacing
                == ClipEditSubtitleViewportLayoutPolicy.horizontalPanLaneHeight
        )
        #expect(
            ClipReorderTouchpadLayout.presentationHeight(
                containerHeight: 98.67,
                isCompact: true
            ) == ClipReorderTouchpadLayout.minimumCompleteHeight
        )
        #expect(
            ClipReorderTouchpadLayout.presentationHeight(
                containerHeight: 360,
                isCompact: false
            ) == 360
        )
    }

    @Test func touchpadThumbnailDisplaySizeCanCollapseWhenNoFilmstripSpaceRemains() {
        #expect(ClipReorderThumbnailLayoutPolicy.displaySize(
            proposedHeight: 0,
            slotWidth: 120
        ) == .zero)
        let shortSize = ClipReorderThumbnailLayoutPolicy.displaySize(
            proposedHeight: 20,
            slotWidth: 120
        )
        #expect(shortSize.height <= 20)
    }

    @Test func clipEditSubtitleViewportFillsAvailableHeightAndKeepsSemanticGroupSpacing() {
        #expect(ClipEditSubtitleViewportLayoutPolicy.rowHeight == 20)
        #expect(
            ClipEditSubtitleViewportLayoutPolicy.rowSpacing
                == TaptionDesignMetrics.compactSpacing
        )
        #expect(ClipEditSubtitleViewportLayoutPolicy.viewportHeight == 76)
        #expect(ClipEditSubtitleViewportLayoutPolicy.horizontalPanLaneHeight == 20)
        let rows = [
            ClipEditSubtitlePreviewRow(text: "First", startsNewGroup: false),
            ClipEditSubtitlePreviewRow(text: "Second", startsNewGroup: false),
            ClipEditSubtitlePreviewRow(text: "Third", startsNewGroup: true)
        ]
        #expect(
            ClipEditSubtitleViewportLayoutPolicy.naturalContentHeight(for: rows)
                == 3 * ClipEditSubtitleViewportLayoutPolicy.rowHeight
                    + ClipEditSubtitleViewportLayoutPolicy.cardSpacing
        )
        #expect(
            ClipEditSubtitleViewportLayoutPolicy.viewportHeight(
                for: rows,
                availableHeight: 100
            ) == 100
        )
        #expect(
            ClipEditSubtitleViewportLayoutPolicy.viewportHeight(
                for: rows,
                availableHeight: 40
            ) == 40
        )
        #expect(
            ClipEditSubtitleViewportLayoutPolicy.maximumScrollOffset(
                contentHeight: 100,
                viewportHeight: 40
            ) == 60
        )
        #expect(
            ClipEditSubtitleViewportLayoutPolicy.maximumScrollOffset(
                contentHeight: 40,
                viewportHeight: 100
            ) == 0
        )
    }

    @Test func clipEditPanLocksToTheInitialDominantAxis() {
        #expect(ClipEditPanAxisPolicy.lockedAxis(
            current: nil,
            translation: CGSize(width: 12, height: 2)
        ) == .horizontal)
        #expect(ClipEditPanAxisPolicy.lockedAxis(
            current: nil,
            translation: CGSize(width: 2, height: 12)
        ) == .vertical)
        #expect(ClipEditPanAxisPolicy.lockedAxis(
            current: nil,
            translation: CGSize(width: 8, height: 8)
        ) == .vertical)
        #expect(ClipEditPanAxisPolicy.lockedAxis(
            current: .horizontal,
            translation: CGSize(width: 1, height: 100)
        ) == .horizontal)
        #expect(ClipEditPanAxisPolicy.lockedAxis(
            current: .vertical,
            translation: CGSize(width: 100, height: 1)
        ) == .vertical)
        #expect(ClipEditPanAxisPolicy.lockedAxis(
            current: nil,
            translation: .zero
        ) == nil)
    }

    @Test func regularFilmstripUsesEightFixedSlotsWithoutStretching() {
        let viewportWidth: CGFloat = 960
        let layout = ClipReorderCardSlotLayoutPolicy.resolve(
            viewportWidth: viewportWidth,
            isCompact: false
        )

        #expect(layout.visibleSlotCount == 8)
        #expect(layout.slotWidth >= ClipReorderCardSlotLayoutPolicy.minimumHitWidth)
        #expect(layout.contentWidth(cardCount: 1) < viewportWidth)
        #expect(layout.contentWidth(cardCount: 7) < viewportWidth)
        #expect(abs(layout.contentWidth(cardCount: 8) - viewportWidth) < 0.000_001)
        #expect(layout.contentWidth(cardCount: 9) > viewportWidth)
        #expect(
            ClipReorderThumbnailLayoutPolicy.displaySize(
                proposedHeight: 69,
                slotWidth: layout.slotWidth
            ).width == layout.slotWidth
        )
    }

    @Test func compactFilmstripKeepsTheLargestWholeFortyFourPointCards() {
        let narrow = ClipReorderCardSlotLayoutPolicy.resolve(
            viewportWidth: 320,
            isCompact: true
        )
        #expect(narrow.visibleSlotCount == 6)
        #expect(narrow.slotWidth == 44)
        #expect(abs(narrow.contentWidth(cardCount: 6) - 320) < 0.000_001)
        #expect(narrow.contentWidth(cardCount: 7) > 320)

        let wider = ClipReorderCardSlotLayoutPolicy.resolve(
            viewportWidth: 390,
            isCompact: true
        )
        #expect(wider.visibleSlotCount == 7)
        #expect(wider.slotWidth >= 44)
        #expect(abs(wider.contentWidth(cardCount: 7) - 390) < 0.000_001)
        #expect(wider.contentWidth(cardCount: 8) > 390)

        let huge = ClipReorderCardSlotLayoutPolicy.resolve(
            viewportWidth: .greatestFiniteMagnitude,
            isCompact: true
        )
        #expect(huge.visibleSlotCount == 8)
        #expect(huge.slotWidth.isFinite)
    }

    @Test func compactFilmstripUsesEightSlotsAtTheFortyFourPointBoundary() {
        let inset = TaptionDesignMetrics.compactSpacing
        let spacing = TaptionDesignMetrics.compactSpacing
        let eightCardMinimumWidth = 2 * inset
            + CGFloat(ClipReorderCardSlotLayoutPolicy.regularVisibleSlotCount)
                * ClipReorderCardSlotLayoutPolicy.minimumHitWidth
            + CGFloat(ClipReorderCardSlotLayoutPolicy.regularVisibleSlotCount - 1)
                * spacing

        let boundaryViewportWidth = eightCardMinimumWidth
        let boundary = ClipReorderCardSlotLayoutPolicy.resolve(
            viewportWidth: boundaryViewportWidth,
            isCompact: true
        )
        #expect(boundary.visibleSlotCount == 8)
        #expect(boundary.slotWidth == 44)
        #expect(abs(boundary.contentWidth(cardCount: 8) - boundaryViewportWidth) < 0.000_001)

        let fallback = ClipReorderCardSlotLayoutPolicy.resolve(
            viewportWidth: boundaryViewportWidth - 1,
            isCompact: true
        )
        #expect(fallback.visibleSlotCount == 7)
        #expect(fallback.slotWidth >= ClipReorderCardSlotLayoutPolicy.minimumHitWidth)
        #expect(fallback.contentWidth(cardCount: fallback.visibleSlotCount)
            <= boundaryViewportWidth - 1)
    }

    @Test func oneSevenEightAndOverflowCountsKeepOneSharedSlotWidth() {
        let viewportWidth: CGFloat = 1_024
        let layout = ClipReorderCardSlotLayoutPolicy.resolve(
            viewportWidth: viewportWidth,
            isCompact: false
        )
        let widths = [1, 7, 8, 9, 12].map { count in
            layout.contentWidth(cardCount: count)
        }

        #expect(widths[0] < viewportWidth)
        #expect(widths[1] < viewportWidth)
        #expect(abs(widths[2] - viewportWidth) < 0.000_001)
        #expect(widths[3] > viewportWidth)
        #expect(widths[4] > widths[3])
        #expect(
            abs(
                (widths[4] - widths[3])
                    - (layout.slotWidth + layout.interCardSpacing) * 3
            ) < 0.000_001
        )

    }

    @Test func resizeAndMixedAspectSourcesKeepStationaryAndLiftedGeometry() throws {
        let portraitAspect: CGFloat = 9.0 / 16.0
        let landscapeAspect: CGFloat = 16.0 / 9.0
        let original = ClipReorderCardSlotLayoutPolicy.resolve(
            viewportWidth: 800,
            isCompact: false
        )
        let resized = ClipReorderCardSlotLayoutPolicy.resolve(
            viewportWidth: 1_200,
            isCompact: false
        )
        let portraitSize = ClipReorderThumbnailLayoutPolicy.displaySize(
            proposedHeight: 72,
            slotWidth: resized.slotWidth
        )
        let landscapeSize = ClipReorderThumbnailLayoutPolicy.displaySize(
            proposedHeight: 72,
            slotWidth: resized.slotWidth
        )

        #expect(ClipReorderThumbnailLayoutPolicy.isUsable(aspectRatio: portraitAspect))
        #expect(ClipReorderThumbnailLayoutPolicy.isUsable(aspectRatio: landscapeAspect))
        #expect(original.visibleSlotCount == 8)
        #expect(resized.visibleSlotCount == 8)
        #expect(resized.slotWidth > original.slotWidth)
        #expect(portraitSize == landscapeSize)
        #expect(portraitSize.width == resized.slotWidth)

        let iosRoot = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let source = try String(
            contentsOf: iosRoot.appendingPathComponent(
                "Taption/UI/Release/Features/ClipReorderMode/ClipReorderThumbnailProvider.swift"
            ),
            encoding: .utf8
        )
        #expect(source.contains(".scrollPosition($filmstripScrollPosition)"))
        #expect(source.contains("slotWidth: cardLayout.slotWidth"))
        #expect(source.contains(".scaledToFit()"))
        #expect(source.contains("to: presentation.activeClipID"))
        #expect(source.contains("animated: false"))
        #expect(!source.contains(".scaleEffect(1.04)"))
    }

    @Test func selectedThumbnailEnablesOnlyAvailableArrowMoves() {
        #expect(ClipReorderSelectionMoveAvailability.resolve(
            selectedIndex: 0,
            clipCount: 3,
            isDragActive: false
        ) == ClipReorderSelectionMoveAvailability(
            canMoveLeft: false,
            canMoveRight: true
        ))
        #expect(ClipReorderSelectionMoveAvailability.resolve(
            selectedIndex: 1,
            clipCount: 3,
            isDragActive: false
        ) == ClipReorderSelectionMoveAvailability(
            canMoveLeft: true,
            canMoveRight: true
        ))
        #expect(ClipReorderSelectionMoveAvailability.resolve(
            selectedIndex: 2,
            clipCount: 3,
            isDragActive: false
        ) == ClipReorderSelectionMoveAvailability(
            canMoveLeft: true,
            canMoveRight: false
        ))
        #expect(ClipReorderSelectionMoveAvailability.resolve(
            selectedIndex: 1,
            clipCount: 3,
            isDragActive: true
        ) == ClipReorderSelectionMoveAvailability(
            canMoveLeft: false,
            canMoveRight: false
        ))
        #expect(ClipReorderSelectionMoveAvailability.resolve(
            selectedIndex: nil,
            clipCount: 3,
            isDragActive: false
        ) == ClipReorderSelectionMoveAvailability(
            canMoveLeft: false,
            canMoveRight: false
        ))
        #expect(ClipReorderSelectionMoveAvailability.resolve(
            selectedIndex: 3,
            clipCount: 3,
            isDragActive: false
        ) == ClipReorderSelectionMoveAvailability(
            canMoveLeft: false,
            canMoveRight: false
        ))
    }

    @Test func selectedThumbnailPromotesToDragAtEightPoints() {
        #expect(ClipReorderDragActivationPolicy.promotionDistance == 8)
        #expect(!ClipReorderDragActivationPolicy.reachesPromotionThreshold(
            CGSize(width: 7.99, height: 0)
        ))
        #expect(ClipReorderDragActivationPolicy.reachesPromotionThreshold(
            CGSize(width: 8, height: 0)
        ))
    }

    @MainActor
    @Test func inputLatencyRecorderReportsBoundedPercentilesAndResets() {
        let recorder = ClipReorderLatencyRecorder()
        recorder.begin()
        [1.0, 3.0, 2.0, 4.0].forEach {
            recorder.record(milliseconds: $0)
        }
        let summary = recorder.finish()
        #expect(summary.sampleCount == 4)
        #expect(summary.retainedSampleCount == 4)
        #expect(summary.p50Milliseconds == 2)
        #expect(summary.p95Milliseconds == 4)
        #expect(summary.maximumMilliseconds == 4)
        #expect(recorder.finish().sampleCount == 0)
    }

    @Test func cancelledLongPressEndsStaleLocalDragState() {
        #expect(ClipReorderDragGestureLifecyclePolicy.shouldEndLocalDrag(
            previousGestureClipID: "b",
            currentGestureClipID: nil,
            locallyDraggedClipID: "b"
        ))
        #expect(!ClipReorderDragGestureLifecyclePolicy.shouldEndLocalDrag(
            previousGestureClipID: nil,
            currentGestureClipID: nil,
            locallyDraggedClipID: "b"
        ))
        #expect(!ClipReorderDragGestureLifecyclePolicy.shouldEndLocalDrag(
            previousGestureClipID: "b",
            currentGestureClipID: "b",
            locallyDraggedClipID: "b"
        ))
        #expect(!ClipReorderDragGestureLifecyclePolicy.shouldEndLocalDrag(
            previousGestureClipID: "b",
            currentGestureClipID: nil,
            locallyDraggedClipID: nil
        ))
    }

    @Test func overlappingSubtitlesUseTimelineOverlapAndStableOrdering() throws {
        let clip = Self.clip(
            id: "subtitle-owner",
            order: 0,
            sourceSize: CGSize(width: 16, height: 9)
        )
        let earlierID = UUID(uuidString: "00000000-0000-0000-0000-000000000001")!
        let laterID = UUID(uuidString: "00000000-0000-0000-0000-000000000002")!
        let subtitles = [
            SubtitleSegment(id: laterID, index: 2, start: 0.2, end: 0.8, text: "Second"),
            SubtitleSegment(id: earlierID, index: 1, start: 0.2, end: 0.7, text: "First\nline"),
            SubtitleSegment(index: 0, start: 0, end: 0.1, text: "", isGap: true)
        ]

        #expect(ClipEditSubtitlePreviewPolicy.texts(
            for: clip,
            subtitles: subtitles
        ) == ["First\nline", "Second"])
    }

    @Test func fiveOrMoreSubtitlesRemainCompleteAndStablePerClip() {
        let clip = Self.clip(
            id: "subtitle-owner",
            order: 0,
            sourceSize: CGSize(width: 16, height: 9)
        )
        let subtitles = [
            SubtitleSegment(
                id: UUID(uuidString: "00000000-0000-0000-0000-000000000006")!,
                index: 6,
                start: 0.7,
                end: 0.8,
                text: "Sixth"
            ),
            SubtitleSegment(
                id: UUID(uuidString: "00000000-0000-0000-0000-000000000002")!,
                index: 2,
                start: 0.1,
                end: 0.2,
                text: "Second tie"
            ),
            SubtitleSegment(
                id: UUID(uuidString: "00000000-0000-0000-0000-000000000001")!,
                index: 2,
                start: 0.1,
                end: 0.2,
                text: "First tie"
            ),
            SubtitleSegment(index: 3, start: 0.3, end: 0.4, text: "Third"),
            SubtitleSegment(index: 4, start: 0.5, end: 0.6, text: "Fourth"),
            SubtitleSegment(index: 5, start: 0.6, end: 0.7, text: "Fifth"),
            SubtitleSegment(index: 7, start: 0.8, end: 0.9, text: "   "),
            SubtitleSegment(index: 8, start: 0.9, end: 1, text: "Gap", isGap: true)
        ]

        #expect(ClipEditSubtitlePreviewPolicy.texts(
            for: clip,
            subtitles: subtitles
        ) == [
            "First tie",
            "Second tie",
            "Third",
            "Fourth",
            "Fifth",
            "Sixth"
        ])
    }

    @Test func subtitlePreviewRowsKeepOrderAndMarkOnlyTimelineGaps() {
        let clip = Self.clip(
            id: "subtitle-owner",
            order: 0,
            sourceSize: CGSize(width: 16, height: 9)
        )
        let subtitles = [
            SubtitleSegment(index: 1, start: 0.0, end: 0.2, text: "First"),
            SubtitleSegment(index: 2, start: 0.2, end: 0.4, text: "Second"),
            SubtitleSegment(index: 3, start: 0.7, end: 0.9, text: "Third"),
            SubtitleSegment(index: 4, start: 0.9, end: 1.0, text: "   "),
            SubtitleSegment(index: 5, start: 1.0, end: 1.2, text: "Gap", isGap: true)
        ]

        #expect(ClipEditSubtitlePreviewPolicy.rowsByClipID(
            clips: [clip],
            subtitles: subtitles
        )[clip.id] == [
            ClipEditSubtitlePreviewRow(text: "First", startsNewGroup: false, subtitleID: subtitles[0].id),
            ClipEditSubtitlePreviewRow(text: "Second", startsNewGroup: false, subtitleID: subtitles[1].id),
            ClipEditSubtitlePreviewRow(text: "Third", startsNewGroup: true, subtitleID: subtitles[2].id)
        ])
    }

    @Test func clipFocusPlanUsesExactStartAndClearsWhenNoCaptionIsActive() {
        let clips = [
            Self.clip(
                id: "first",
                order: 0,
                sourceSize: CGSize(width: 16, height: 9),
                timelineStartFrame: 0
            ),
            Self.clip(
                id: "second",
                order: 1,
                sourceSize: CGSize(width: 16, height: 9),
                timelineStartFrame: 30
            )
        ]
        let active = SubtitleSegment(index: 1, start: 1, end: 1.5, text: "Active")

        #expect(ClipReorderClipFocusPlan.resolve(
            clipID: "second",
            clips: clips,
            subtitles: [active],
            fps: 30
        ) == ClipReorderClipFocusPlan(
            clipID: "second",
            targetFrame: 30,
            subtitleID: active.id
        ))
        #expect(ClipReorderClipFocusPlan.resolve(
            clipID: "first",
            clips: clips,
            subtitles: [active],
            fps: 30
        ) == ClipReorderClipFocusPlan(
            clipID: "first",
            targetFrame: 0,
            subtitleID: nil
        ))
    }

    @Test func cachedLayoutPlanMatchesDurableSingleTrackMove() throws {
        let clips = (0..<5).map {
            Self.clip(
                id: "clip_\($0)",
                order: $0,
                sourceSize: CGSize(width: 16, height: 9)
            )
        }
        let plan = try #require(NLEClipReorderPreviewLayoutPlan(
            clips: clips,
            timelineFPS: 30
        ))
        let preview = try #require(plan.reorderedClips(
            orderedClipIDs: ["clip_2", "clip_0", "clip_1", "clip_3", "clip_4"]
        ))
        guard case let .success(.moved(durable)) = NLESingleVideoTrackEditor.apply(
            .moveToIndex(clipID: "clip_2", sameTrackIndex: 0),
            to: clips,
            timelineFPS: 30
        ) else {
            Issue.record("durable move failed")
            return
        }

        #expect(preview == durable.clips)
    }

    @MainActor
    @Test func cachedSpeechPlanMatchesGeneralRemapIncludingTimelineGaps() throws {
        let clips = [
            Self.clip(
                id: "a",
                order: 0,
                sourceSize: CGSize(width: 16, height: 9),
                timelineStartFrame: 0
            ),
            Self.clip(
                id: "b",
                order: 1,
                sourceSize: CGSize(width: 16, height: 9),
                timelineStartFrame: 40
            ),
            Self.clip(
                id: "c",
                order: 2,
                sourceSize: CGSize(width: 16, height: 9),
                timelineStartFrame: 80
            )
        ]
        let layoutPlan = try #require(NLEClipReorderPreviewLayoutPlan(
            clips: clips,
            timelineFPS: 30
        ))
        let updated = try #require(layoutPlan.reorderedClips(
            orderedClipIDs: ["c", "a", "b"]
        ))
        let ranges = [
            WaveformSpeechRange(start: 0.2, end: 0.5),
            WaveformSpeechRange(start: 1.05, end: 1.2),
            WaveformSpeechRange(start: 1.5, end: 1.8),
            WaveformSpeechRange(start: 2.8, end: 3.1)
        ]
        let model = ContentViewModel(previewMode: false)
        model.nleTimelinePrimaryFPS = 30
        let reference = model.remappedSpeechRangesAfterNLETimelineClipMapping(
            previousClips: clips,
            updatedClips: updated,
            from: ranges
        ).ranges
        let speechPlan = try #require(NLEClipReorderSpeechPreviewPlan(
            previousClips: clips,
            ranges: ranges,
            fps: 30
        ))

        #expect(speechPlan.recomputedRanges(updatedClips: updated) == reference)
        #expect(
            speechPlan.recomputedRangesForValidatedClipReorder(
                updatedClips: updated
            ) == reference
        )
    }

    @MainActor
    @Test func threeHundredClipSynchronousMovePathFits240HzBudget() throws {
        let clips = (0..<300).map {
            Self.clip(
                id: "clip_\($0)",
                order: $0,
                sourceSize: CGSize(width: 16, height: 9)
            )
        }
        let refreshCoordinator = SceneDisplayRefreshCoordinator(
            sceneID: .init(rawValue: "clip-reorder-240hz-test")
        )
        let coordinator = ClipReorderModeCoordinator(
            documentPreviewScheduler: ClipReorderDocumentPreviewScheduler(
                refreshCoordinator: refreshCoordinator
            )
        )
        #expect(coordinator.begin(
            documentSnapshot: Self.documentSnapshot(clips: clips),
            clips: clips,
            preferredClipID: "clip_150"
        ))
        let coldStartedAt = ProcessInfo.processInfo.systemUptime
        #expect(coordinator.moveForLivePreview(clipID: "clip_150", to: 0))
        coordinator.scheduleCurrentDocumentOrderPreview { _, _ in }
        let coldMilliseconds = (
            ProcessInfo.processInfo.systemUptime - coldStartedAt
        ) * 1_000
        #expect(coldMilliseconds <= 4.167)
        // Keep the first lease pending so the measured region matches multiple
        // input samples delivered before one display refresh. Whole-document
        // preview work is deliberately not consumed inside this path.
        var samples: [Double] = []
        samples.reserveCapacity(240)
        for index in 0..<240 {
            let target = index.isMultiple(of: 2) ? 299 : 0
            let startedAt = ProcessInfo.processInfo.systemUptime
            let moved = coordinator.moveForLivePreview(
                clipID: "clip_150",
                to: target
            )
            coordinator.scheduleCurrentDocumentOrderPreview { _, _ in }
            samples.append(
                (ProcessInfo.processInfo.systemUptime - startedAt) * 1_000
            )
            #expect(moved)
        }
        coordinator.cancelScheduledDocumentPreview()
        let sorted = samples.sorted()
        let p95Index = min(
            sorted.count - 1,
            max(0, Int(ceil(Double(sorted.count) * 0.95)) - 1)
        )
        print(
            "clip_reorder_input_240hz"
                + " cold_ms=\(coldMilliseconds)"
                + " p50_ms=\(sorted[sorted.count / 2])"
                + " p95_ms=\(sorted[p95Index])"
                + " max_ms=\(sorted.last ?? 0)"
                + " count=\(samples.count)"
        )
        #expect(sorted[p95Index] <= 4.167)
        #expect((sorted.last ?? .infinity) <= 4.167)
    }

    @MainActor
    @Test func coalescedClipOrderPreviewFitsTwoHundredFortyHertzBudget() throws {
        let clipCount = 300
        let clips = (0..<clipCount).map {
            Self.clip(
                id: "clip_\($0)",
                order: $0,
                sourceSize: CGSize(width: 16, height: 9)
            )
        }
        let subtitles = (0..<1_000).map { cueIndex -> SubtitleSegment in
            let clipIndex = cueIndex % clipCount
            let localSlot = cueIndex / clipCount
            let startFrame = clipIndex * 30 + 2 + localSlot * 6
            return SubtitleSegment(
                index: cueIndex + 1,
                start: Double(startFrame) / 30,
                end: Double(startFrame + 3) / 30,
                text: "\(clipIndex):\(localSlot)"
            )
        }
        .sorted { $0.start < $1.start }
        let model = ContentViewModel(previewMode: false)
        model.nleTimelinePrimaryFPS = 30
        model.nleTimelineClips = clips
        model.subtitles = subtitles
        model.waveformSpeechRanges = subtitles.map {
            WaveformSpeechRange(start: $0.start, end: $0.end)
        }
        let canonicalTimeline = model.timelineDerivedState()
        let snapshot = model.makeNLEClipReorderDocumentSnapshot()
        let probe = SubtitlePreviewCountingProbe()
        model.committedSubtitlePresentationCoordinator.register(probe)
        let retainedHost = TimelineSegmentSurfaceHostUIView(
            frame: CGRect(x: 0, y: 0, width: 400, height: 80)
        )
        retainedHost.configure(Self.performanceRetainedSurfaceConfig())
        let retainedSnapshot = TimelineSnapshot(
            documentVersion: UInt64(max(1, model.subtitleSourceRevision)),
            totalFrames: canonicalTimeline.timelineTotalFrames,
            fps: 30,
            segments: canonicalTimeline.timelinePresentationSegments,
            clips: []
        )
        retainedHost.applyFrame(
            snapshot: retainedSnapshot,
            frameInput: TimelineFrameInput(
                playheadTime: 0,
                playheadFrame: 0,
                contentOffsetX: 0,
                contentWidth: CGFloat(max(1, canonicalTimeline.timelineTotalFrames)),
                viewportWidth: 400,
                isPlaying: false
            )
        )
        if !_isDebugAssertConfiguration() {
            retainedHost.bindCommittedSubtitlePresentationCoordinator(
                model.committedSubtitlePresentationCoordinator
            )
        }
        model.beginNLEClipReorderPreviewSession(from: snapshot)
        defer {
            model.betaDeviceTimelineBuildProfileRecorder = nil
            model.endNLEClipReorderPreviewSession()
            if !_isDebugAssertConfiguration() {
                retainedHost.bindCommittedSubtitlePresentationCoordinator(nil)
            }
            model.committedSubtitlePresentationCoordinator.unregister(probe)
        }
        let refreshCoordinator = SceneDisplayRefreshCoordinator(
            sceneID: .init(rawValue: "clip-reorder-display-test")
        )
        let scheduler = ClipReorderDocumentPreviewScheduler(
            refreshCoordinator: refreshCoordinator
        )
        let forward = clips.map(\.id)
        let reverse = forward.reversed()
        let orders = [Array(reverse), forward]

        for index in 0..<4 {
            scheduler.schedule {
                #expect(model.previewNLEClipReorder(
                    from: snapshot,
                    orderedClipIDs: orders[index % orders.count],
                    activeClipID: "clip_150"
                ))
            }
            refreshCoordinator.displayLinkTickForTesting()
        }
        let entrySubtitleRevision = model.subtitleSourceRevision
        let entrySpeechRanges = model.waveformSpeechRanges
        var timelineCacheBuildCount = 0
        model.betaDeviceTimelineBuildProfileRecorder = { _ in
            timelineCacheBuildCount += 1
        }
        var samples: [Double] = []
        samples.reserveCapacity(60)
        for index in 0..<60 {
            let startedAt = ProcessInfo.processInfo.systemUptime
            var didPreview = false
            scheduler.schedule {
                didPreview = model.previewNLEClipReorder(
                    from: snapshot,
                    orderedClipIDs: orders[index % orders.count],
                    activeClipID: "clip_150"
                )
            }
            refreshCoordinator.displayLinkTickForTesting()
            samples.append(
                (ProcessInfo.processInfo.systemUptime - startedAt) * 1_000
            )
            #expect(didPreview)
        }
        retainedHost.applyFrame(
            snapshot: retainedSnapshot,
            frameInput: TimelineFrameInput(
                playheadTime: 0,
                playheadFrame: 0,
                contentOffsetX: 0,
                contentWidth: 400,
                viewportWidth: 400,
                isPlaying: false
            )
        )
        var densitySamples: [Double] = []
        densitySamples.reserveCapacity(60)
        for index in 0..<60 {
            let startedAt = ProcessInfo.processInfo.systemUptime
            var didPreview = false
            scheduler.schedule {
                didPreview = model.previewNLEClipReorder(
                    from: snapshot,
                    orderedClipIDs: orders[index % orders.count],
                    activeClipID: "clip_150"
                )
            }
            refreshCoordinator.displayLinkTickForTesting()
            densitySamples.append(
                (ProcessInfo.processInfo.systemUptime - startedAt) * 1_000
            )
            #expect(didPreview)
        }
        let sorted = samples.sorted()
        let sortedDensitySamples = densitySamples.sorted()
        let p95Index = min(
            sorted.count - 1,
            max(0, Int(ceil(Double(sorted.count) * 0.95)) - 1)
        )
        let densityP95Index = min(
            sortedDensitySamples.count - 1,
            max(
                0,
                Int(ceil(Double(sortedDensitySamples.count) * 0.95)) - 1
            )
        )
        print(
            "clip_reorder_document_work_240hz"
                + " p50_ms=\(sorted[sorted.count / 2])"
                + " p95_ms=\(sorted[p95Index])"
                + " max_ms=\(sorted.last ?? 0)"
                + " density_p50_ms="
                + "\(sortedDensitySamples[sortedDensitySamples.count / 2])"
                + " density_p95_ms=\(sortedDensitySamples[densityP95Index])"
                + " density_max_ms=\(sortedDensitySamples.last ?? 0)"
                + " count=\(samples.count)"
                + " retained_consumer=\(_isDebugAssertConfiguration() ? 0 : 1)"
        )
        #expect(timelineCacheBuildCount == 0)
        #expect(model.subtitleSourceRevision == entrySubtitleRevision)
        #expect(model.subtitles == subtitles)
        #expect(model.waveformSpeechRanges == entrySpeechRanges)
        #expect(model.nleClipReorderPendingSubtitles == nil)
        // One entry packet pins the canonical waveform before 124 preview updates.
        #expect(probe.livePacketCount == 125)
        #expect(probe.allLivePacketsChanged)
        #expect(probe.lastFrameRangeCount == 0)
        #expect(sorted[p95Index] <= 4.167)
        #expect(sortedDensitySamples[densityP95Index] <= 4.167)
        #expect((sorted.last ?? .infinity) <= 4.167)
        #expect((sortedDensitySamples.last ?? .infinity) <= 4.167)
    }

    @MainActor
    @Test func documentPreviewDefersSubtitlesThenCommitsOnceOnSettle() throws {
        let clips = (0..<2).map {
            Self.clip(
                id: "clip_\($0)",
                order: $0,
                sourceSize: CGSize(width: 16, height: 9)
            )
        }
        let model = ContentViewModel(previewMode: false)
        model.nleTimelinePrimaryFPS = 30
        model.nleTimelineClips = clips
        model.subtitles = [
            SubtitleSegment(index: 1, start: 0.1, end: 0.2, text: "first"),
            SubtitleSegment(index: 2, start: 1.1, end: 1.2, text: "second")
        ]
        let snapshot = model.makeNLEClipReorderDocumentSnapshot()
        let entryRevision = model.subtitleSourceRevision
        let probe = SubtitlePreviewProbe()
        model.committedSubtitlePresentationCoordinator.register(probe)
        model.beginNLEClipReorderPreviewSession(from: snapshot)
        #expect(probe.livePackets.count == 1)
        #expect(probe.livePackets.first?.phase == .changed)
        #expect(probe.livePackets.first?.clipEditFrameMap?.spans.map(\.clipID) == ["clip_0", "clip_1"])
        defer {
            model.endNLEClipReorderPreviewSession()
            model.committedSubtitlePresentationCoordinator.unregister(probe)
        }

        #expect(model.previewNLEClipReorder(
            from: snapshot,
            orderedClipIDs: ["clip_1", "clip_0"],
            activeClipID: "clip_1"
        ))
        #expect(model.subtitles.map(\.text) == ["first", "second"])
        #expect(model.subtitleSourceRevision == entryRevision)
        #expect(model.nleClipReorderPendingSubtitles == nil)
        let previewPacket = try #require(probe.livePackets.last)
        #expect(probe.livePackets.count == 2)
        #expect(previewPacket.phase == .changed)
        #expect(previewPacket.clipEditFrameMap?.spans.map(\.clipID) == ["clip_1", "clip_0"])
        #expect(previewPacket.clipEditFrameMap?.totalFrames == 60)

        model.settleNLEClipReorderPreview(from: snapshot)

        #expect(model.nleClipReorderPendingSubtitles == nil)
        #expect(model.subtitles.map(\.text) == ["second", "first"])
        #expect(model.subtitleSourceRevision == entryRevision + 1)
        #expect(probe.committedPackets.count == 1)
        #expect(probe.committedPackets.last?.revision == model.subtitleSourceRevision)
    }

    @MainActor
    @Test func resetToEntryOrderMaterializesOriginalSubtitlesAfterSettledMove() throws {
        let clips = (0..<2).map {
            Self.clip(
                id: "clip_\($0)",
                order: $0,
                sourceSize: CGSize(width: 16, height: 9)
            )
        }
        let model = ContentViewModel(previewMode: false)
        model.nleTimelinePrimaryFPS = 30
        model.nleTimelineClips = clips
        model.subtitles = [
            SubtitleSegment(index: 1, start: 0.1, end: 0.2, text: "first"),
            SubtitleSegment(index: 2, start: 1.1, end: 1.2, text: "second")
        ]
        let snapshot = model.makeNLEClipReorderDocumentSnapshot()
        model.beginNLEClipReorderPreviewSession(from: snapshot)
        defer { model.endNLEClipReorderPreviewSession() }

        #expect(model.previewNLEClipReorder(
            from: snapshot,
            orderedClipIDs: ["clip_1", "clip_0"],
            activeClipID: "clip_1"
        ))
        model.settleNLEClipReorderPreview(from: snapshot)
        #expect(model.subtitles.map(\.text) == ["second", "first"])

        #expect(model.previewNLEClipReorder(
            from: snapshot,
            orderedClipIDs: ["clip_0", "clip_1"],
            activeClipID: "clip_0"
        ))
        model.settleNLEClipReorderPreview(from: snapshot)

        #expect(model.nleTimelineClips == snapshot.timeline.nleTimelineClips)
        #expect(model.nleClipReorderPendingSubtitles == nil)
        #expect(model.subtitles.map(\.text) == ["first", "second"])
    }

    @MainActor
    @Test func documentPreviewPreservesExplicitGapRowTopology() throws {
        let clips = (0..<2).map {
            Self.clip(
                id: "clip_\($0)",
                order: $0,
                sourceSize: CGSize(width: 16, height: 9)
            )
        }
        let explicitGapID = UUID()
        let model = ContentViewModel(previewMode: false)
        model.nleTimelinePrimaryFPS = 30
        model.nleTimelineClips = clips
        model.subtitles = [
            SubtitleSegment(index: 1, start: 0.1, end: 0.2, text: "first"),
            SubtitleSegment(
                id: explicitGapID,
                index: 2,
                start: 0.4,
                end: 0.6,
                text: "",
                isGap: true,
                source: SubtitleTimelineRows.silenceSource
            ),
            SubtitleSegment(index: 3, start: 1.1, end: 1.2, text: "second")
        ]
        let snapshot = model.makeNLEClipReorderDocumentSnapshot()
        let probe = SubtitlePreviewProbe()
        model.committedSubtitlePresentationCoordinator.register(probe)
        model.beginNLEClipReorderPreviewSession(from: snapshot)
        #expect(probe.livePackets.count == 1)
        #expect(probe.livePackets.first?.phase == .changed)
        #expect(probe.livePackets.first?.clipEditFrameMap?.spans.map(\.clipID) == ["clip_0", "clip_1"])
        defer {
            model.cancelNLEClipReorder(from: snapshot)
            model.endNLEClipReorderPreviewSession()
            model.committedSubtitlePresentationCoordinator.unregister(probe)
        }

        #expect(model.previewNLEClipReorder(
            from: snapshot,
            orderedClipIDs: ["clip_1", "clip_0"],
            activeClipID: "clip_1"
        ))
        #expect(model.nleClipReorderPendingSubtitles == nil)
        let previewPacket = try #require(probe.livePackets.last)
        #expect(probe.livePackets.count == 2)
        #expect(previewPacket.phase == .changed)
        #expect(previewPacket.clipEditFrameMap?.spans.map(\.clipID) == ["clip_1", "clip_0"])
        #expect(model.subtitles == snapshot.subtitles)

        model.settleNLEClipReorderPreview(from: snapshot)

        let movedSecond = try #require(
            model.subtitles.first(where: { $0.text == "second" })
        )
        let movedFirst = try #require(
            model.subtitles.first(where: { $0.text == "first" })
        )
        let explicitGap = try #require(
            model.subtitles.first(where: { $0.id == explicitGapID })
        )
        #expect(FrameClockSync.frame(for: explicitGap.start, fps: 30) == 12)
        #expect(FrameClockSync.frame(for: explicitGap.end, fps: 30) == 18)
        #expect(FrameClockSync.frame(for: movedSecond.start, fps: 30) == 3)
        #expect(FrameClockSync.frame(for: movedFirst.start, fps: 30) == 33)
    }

    @MainActor
    @Test func documentPreviewCancelKeepsCanonicalSubtitleRevision() {
        let clips = (0..<2).map {
            Self.clip(
                id: "clip_\($0)",
                order: $0,
                sourceSize: CGSize(width: 16, height: 9)
            )
        }
        let model = ContentViewModel(previewMode: false)
        model.nleTimelinePrimaryFPS = 30
        model.nleTimelineClips = clips
        model.subtitles = [
            SubtitleSegment(index: 1, start: 0.1, end: 0.2, text: "first"),
            SubtitleSegment(index: 2, start: 1.1, end: 1.2, text: "second")
        ]
        let snapshot = model.makeNLEClipReorderDocumentSnapshot()
        let entryRevision = model.subtitleSourceRevision
        let probe = SubtitlePreviewProbe()
        model.committedSubtitlePresentationCoordinator.register(probe)
        defer {
            model.committedSubtitlePresentationCoordinator.unregister(probe)
        }
        model.beginNLEClipReorderPreviewSession(from: snapshot)
        #expect(probe.livePackets.count == 1)
        #expect(probe.livePackets.first?.phase == .changed)
        #expect(probe.livePackets.first?.clipEditFrameMap?.spans.map(\.clipID) == ["clip_0", "clip_1"])

        #expect(model.previewNLEClipReorder(
            from: snapshot,
            orderedClipIDs: ["clip_1", "clip_0"],
            activeClipID: "clip_1"
        ))
        model.cancelNLEClipReorder(from: snapshot)
        model.endNLEClipReorderPreviewSession()

        #expect(model.subtitles.map(\.text) == ["first", "second"])
        #expect(model.subtitleSourceRevision == entryRevision)
        #expect(model.nleClipReorderPendingSubtitles == nil)
        #expect(probe.livePackets.map(\.phase) == [.changed, .changed, .cancelled])
        #expect(probe.livePackets.dropFirst().first?.clipEditFrameMap?.spans.map(\.clipID) == ["clip_1", "clip_0"])
    }

    @MainActor
    @Test func previewSessionFailSafeMaterializesPendingSubtitlesOnce() {
        let clips = (0..<2).map {
            Self.clip(
                id: "clip_\($0)",
                order: $0,
                sourceSize: CGSize(width: 16, height: 9)
            )
        }
        let model = ContentViewModel(previewMode: false)
        model.nleTimelinePrimaryFPS = 30
        model.nleTimelineClips = clips
        model.subtitles = [
            SubtitleSegment(index: 1, start: 0.1, end: 0.2, text: "first"),
            SubtitleSegment(index: 2, start: 1.1, end: 1.2, text: "second")
        ]
        let snapshot = model.makeNLEClipReorderDocumentSnapshot()
        let entryRevision = model.subtitleSourceRevision
        let probe = SubtitlePreviewProbe()
        model.committedSubtitlePresentationCoordinator.register(probe)
        defer {
            model.committedSubtitlePresentationCoordinator.unregister(probe)
        }
        model.beginNLEClipReorderPreviewSession(from: snapshot)
        #expect(probe.livePackets.count == 1)
        #expect(probe.livePackets.first?.phase == .changed)
        #expect(probe.livePackets.first?.clipEditFrameMap?.spans.map(\.clipID) == ["clip_0", "clip_1"])

        #expect(model.previewNLEClipReorder(
            from: snapshot,
            orderedClipIDs: ["clip_1", "clip_0"],
            activeClipID: "clip_1"
        ))
        model.endNLEClipReorderPreviewSession()

        #expect(model.subtitles.map(\.text) == ["second", "first"])
        #expect(model.subtitleSourceRevision == entryRevision + 1)
        #expect(probe.livePackets.map(\.phase) == [.changed, .changed, .cancelled])
        #expect(probe.livePackets.dropFirst().first?.clipEditFrameMap?.spans.map(\.clipID) == ["clip_1", "clip_0"])
        #expect(probe.committedPackets.count == 1)
        #expect(model.nleClipReorderPendingSubtitles == nil)
    }

    @MainActor
    @Test func oneClipDuplicateIdentifiersAndDuplicateBeginFailClosed() {
        let onlyClip = Self.clip(id: "only", order: 0, sourceSize: .init(width: 16, height: 9))
        let coordinator = ClipReorderModeCoordinator()
        #expect(!coordinator.begin(
            documentSnapshot: Self.documentSnapshot(clips: [onlyClip]),
            clips: [onlyClip],
            preferredClipID: nil
        ))

        let duplicateIdentifiers = [
            Self.clip(id: "duplicate", order: 0, sourceSize: .init(width: 16, height: 9)),
            Self.clip(id: "duplicate", order: 1, sourceSize: .init(width: 16, height: 9))
        ]
        #expect(!coordinator.begin(
            documentSnapshot: Self.documentSnapshot(clips: duplicateIdentifiers),
            clips: duplicateIdentifiers,
            preferredClipID: nil
        ))

        let pair = [
            Self.clip(id: "a", order: 0, sourceSize: .init(width: 16, height: 9)),
            Self.clip(id: "b", order: 1, sourceSize: .init(width: 16, height: 9))
        ]
        #expect(coordinator.begin(
            documentSnapshot: Self.documentSnapshot(clips: pair),
            clips: pair,
            preferredClipID: nil
        ))
        #expect(!coordinator.begin(
            documentSnapshot: Self.documentSnapshot(clips: pair),
            clips: pair,
            preferredClipID: "b"
        ))
    }

    @MainActor
    @Test func multipleVideoTracksFailBeforeStartingThePolicySession() {
        let clips = [
            Self.clip(
                id: "a",
                order: 0,
                sourceSize: .init(width: 16, height: 9),
                timelineTrackID: "video_track_0"
            ),
            Self.clip(
                id: "b",
                order: 1,
                sourceSize: .init(width: 16, height: 9),
                timelineTrackID: "video_track_1"
            )
        ]
        let coordinator = ClipReorderModeCoordinator()

        #expect(!coordinator.begin(
            documentSnapshot: Self.documentSnapshot(clips: clips),
            clips: clips,
            preferredClipID: nil
        ))
        #expect(coordinator.presentation == .idle)
    }

    @MainActor
    @Test func documentTimelineAndSubtitleConflictsFailClosed() {
        let clips = [
            Self.clip(id: "a", order: 0, sourceSize: .init(width: 16, height: 9)),
            Self.clip(id: "b", order: 1, sourceSize: .init(width: 16, height: 9))
        ]
        let coordinator = ClipReorderModeCoordinator()
        let snapshot = Self.documentSnapshot(clips: clips)
        #expect(coordinator.begin(
            documentSnapshot: snapshot,
            clips: clips,
            preferredClipID: nil
        ))
        coordinator.recordExpectedTimelineRevision(1)
        coordinator.recordExpectedSubtitleSourceRevision(3)

        #expect(!coordinator.hasDocumentConflict(
            currentDocumentIdentity: snapshot.documentIdentity,
            timelineRevision: 1,
            subtitleSourceRevision: 3
        ))
        #expect(coordinator.hasDocumentConflict(
            currentDocumentIdentity: ClipReorderDocumentIdentity(
                loadedProjectURL: URL(fileURLWithPath: "/tmp/new.aiss"),
                editableFinalTrackURL: nil,
                selectedVideoURL: nil,
                photoLibraryIdentifier: nil
            ),
            timelineRevision: 1,
            subtitleSourceRevision: 3
        ))
        #expect(coordinator.hasDocumentConflict(
            currentDocumentIdentity: snapshot.documentIdentity,
            timelineRevision: 2,
            subtitleSourceRevision: 3
        ))
        #expect(coordinator.hasDocumentConflict(
            currentDocumentIdentity: snapshot.documentIdentity,
            timelineRevision: 1,
            subtitleSourceRevision: 4
        ))
    }

    @Test func engineAdapterRejectsInvalidAndStaleMovesAndKeepsNoOpRevision() throws {
        let initial = try #require(NLEClipReorderModeEngineAdapter.begin(
            clipIDs: ["a", "b", "c"]
        ))
        #expect(NLEClipReorderModeEngineAdapter.moving(
            clipID: "missing",
            to: 0,
            expectedRevision: initial.revision,
            in: initial
        ) == nil)
        #expect(NLEClipReorderModeEngineAdapter.moving(
            clipID: "a",
            to: 3,
            expectedRevision: initial.revision,
            in: initial
        ) == nil)

        let noOp = try #require(NLEClipReorderModeEngineAdapter.moving(
            clipID: "a",
            to: 0,
            expectedRevision: initial.revision,
            in: initial
        ))
        #expect(noOp == initial)

        let moved = try #require(NLEClipReorderModeEngineAdapter.moving(
            clipID: "c",
            to: 0,
            expectedRevision: initial.revision,
            in: initial
        ))
        #expect(moved.orderedClipIDs == ["c", "a", "b"])
        #expect(NLEClipReorderModeEngineAdapter.moving(
            clipID: "b",
            to: 0,
            expectedRevision: initial.revision,
            in: moved
        ) == nil)
    }

    @MainActor
    @Test func kindOnlyVideoClipsUseTheCanonicalVideoPredicate() {
        let clips = [
            Self.clip(
                id: "a",
                order: 0,
                sourceSize: .init(width: 16, height: 9),
                timelineTrackType: "imported"
            ),
            Self.clip(
                id: "b",
                order: 1,
                sourceSize: .init(width: 16, height: 9),
                timelineTrackType: "imported"
            )
        ]
        let coordinator = ClipReorderModeCoordinator()
        #expect(coordinator.begin(
            documentSnapshot: Self.documentSnapshot(clips: clips),
            clips: clips,
            preferredClipID: nil
        ))
        #expect(coordinator.presentation.orderedThumbnails.map(\.id) == ["a", "b"])
    }

    @Test func thumbnailIdentityChangesWhenSamePathMediaIsReplaced() throws {
        let fileURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("clip-reorder-\(UUID().uuidString).mov")
        defer { try? FileManager.default.removeItem(at: fileURL) }
        try Data([0x01]).write(to: fileURL)
        let clip = Self.clip(
            id: "replaceable",
            order: 0,
            sourceSize: .init(width: 16, height: 9)
        )
        let before = ClipReorderThumbnailDescriptor(
            clip: clip,
            resolvedSourceURL: fileURL
        )

        try Data([0x01, 0x02]).write(to: fileURL)
        let after = ClipReorderThumbnailDescriptor(
            clip: clip,
            resolvedSourceURL: fileURL
        )

        #expect(before.cacheIdentity != after.cacheIdentity)
    }

    @MainActor
    @Test func sessionThumbnailsOfOneSourceMatchPerClipIdentity() throws {
        let fileURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("clip-reorder-\(UUID().uuidString).mov")
        defer { try? FileManager.default.removeItem(at: fileURL) }
        try Data([0x01, 0x02, 0x03]).write(to: fileURL)
        let clips = (0..<3).map { index in
            Self.clip(id: "c\(index)", order: index, sourceSize: .init(width: 16, height: 9))
        }
        let coordinator = ClipReorderModeCoordinator()
        #expect(coordinator.begin(
            documentSnapshot: Self.documentSnapshot(clips: clips),
            clips: clips,
            preferredClipID: nil,
            resolvedSourceURLByClipID: Dictionary(
                uniqueKeysWithValues: clips.map { ($0.id, fileURL) }
            )
        ))
        let expected = clips.map { clip in
            ClipReorderThumbnailDescriptor(clip: clip, resolvedSourceURL: fileURL)
        }
        #expect(coordinator.presentation.orderedThumbnails == expected)
    }

    @MainActor
    @Test func activeSessionRefreshesAChangedResolvedMediaURL() {
        let clips = [
            Self.clip(id: "a", order: 0, sourceSize: .init(width: 16, height: 9)),
            Self.clip(id: "b", order: 1, sourceSize: .init(width: 16, height: 9))
        ]
        let coordinator = ClipReorderModeCoordinator()
        #expect(coordinator.begin(
            documentSnapshot: Self.documentSnapshot(clips: clips),
            clips: clips,
            preferredClipID: nil,
            resolvedSourceURLByClipID: [
                "a": URL(fileURLWithPath: "/tmp/a-original.mov")
            ]
        ))

        #expect(coordinator.refreshThumbnails(
            clips: clips,
            resolvedSourceURLByClipID: [
                "a": URL(fileURLWithPath: "/tmp/a-relinked.mov")
            ]
        ))
        #expect(
            coordinator.presentation.orderedThumbnails.first?.sourceURL
                == URL(fileURLWithPath: "/tmp/a-relinked.mov")
        )
    }

    private static func performanceRetainedSurfaceConfig()
        -> TimelineSegmentSurfaceLayerConfig {
        TimelineSegmentSurfaceLayerConfig(
            topY: 10,
            height: 44,
            gapFillColor: .darkGray,
            subtitleFillColor: .systemBlue,
            selectedFillColor: .systemBlue,
            selectedGapFillColor: .systemPurple,
            inactiveStrokeColor: .gray,
            gapInactiveStrokeColor: .black,
            selectedStrokeColor: .cyan,
            textColor: .lightGray,
            gapTextColor: .systemRed,
            gapInactiveTextColor: .darkGray,
            warningTextColor: .systemYellow,
            recognizedVoiceTextColor: .systemGreen,
            arrowFillColor: .systemYellow,
            arrowIdleFillColor: .lightGray,
            arrowStrokeColor: UIColor.black.withAlphaComponent(0.92),
            fontSize: 15,
            arrowWidth: 36,
            arrowHeight: 24,
            arrowInset: 6,
            displayScale: 2,
            sourceName: "clip-reorder-performance",
            selectedSegmentID: nil,
            editorModeTransitionGenerationDiagnostic: 1
        )
    }

    /// FEAT-027: a hidden clip stays in the session's permutation, but it is
    /// never a thumbnail, and a thumbnail index is translated past it.
    @MainActor
    @Test func hiddenClipsAreNeverThumbnailsAndMovesSkipThem() {
        let size = CGSize(width: 16, height: 9)
        let clips = [
            Self.clip(id: "clip_0", order: 0, sourceSize: size),
            Self.clip(id: "clip_1", order: 1, sourceSize: size, isDeleted: true),
            Self.clip(id: "clip_2", order: 2, sourceSize: size),
            Self.clip(id: "clip_3", order: 3, sourceSize: size)
        ]
        let coordinator = ClipReorderModeCoordinator()
        #expect(coordinator.begin(
            documentSnapshot: Self.documentSnapshot(clips: clips),
            clips: clips, preferredClipID: "clip_1"
        ))
        defer { coordinator.finish() }
        #expect(
            coordinator.presentation.orderedThumbnails.map(\.id)
                == ["clip_0", "clip_2", "clip_3"]
        )
        #expect(coordinator.presentation.sourceClipIDs == ["clip_0", "clip_2", "clip_3"])
        #expect(coordinator.presentation.activeClipID == "clip_0")

        // Thumbnail index 1 is clip_2, which sits at session index 2.
        let ordered = coordinator.move(clipID: "clip_3", to: 1)
        #expect(ordered == ["clip_0", "clip_1", "clip_3", "clip_2"])
        #expect(
            coordinator.presentation.orderedThumbnails.map(\.id)
                == ["clip_0", "clip_3", "clip_2"]
        )
        #expect(coordinator.move(clipID: "clip_1", to: 0) == nil)
    }

    private static func documentSnapshot(
        clips: [AISSProjectMappedClip],
        subtitles: [SubtitleSegment] = [],
        waveformSourceID: String? = nil,
        waveformRevision: UInt64? = nil,
        waveformCache: WaveformLowResolutionCache? = nil,
        waveformSourceTotalFrames: Int? = nil
    ) -> ClipReorderDocumentSnapshot {
        ClipReorderDocumentSnapshot(
            documentIdentity: ClipReorderDocumentIdentity(
                loadedProjectURL: nil,
                editableFinalTrackURL: nil,
                selectedVideoURL: nil,
                photoLibraryIdentifier: nil
            ),
            timeline: NLETimelineEditSnapshot(
                nleTimelineClips: clips,
                selectedNLEClipID: clips.first?.id,
                nleTimelinePrimaryFPS: 30,
                waveformSpeechRanges: []
            ),
            subtitles: subtitles,
            subtitleSourceRevision: 0,
            subtitleAuthority: .visibleTimeline,
            selectedSubtitleID: nil,
            playheadFrame: 0,
            waveformSourceID: waveformSourceID,
            waveformRevision: waveformRevision,
            waveformCache: waveformCache,
            waveformSourceTotalFrames: waveformSourceTotalFrames
        )
    }

    private static func clip(
        id: String,
        order: Int,
        sourceSize: CGSize,
        timelineTrackType: String = "video",
        timelineTrackID: String = "video_track_0",
        timelineTrackOrder: Int = 0,
        timelineStartFrame: Int? = nil,
        isDeleted: Bool = false
    ) -> AISSProjectMappedClip {
        let start = timelineStartFrame ?? order * 30
        return AISSProjectMappedClip(
            id: id,
            timelineTrackID: timelineTrackID,
            timelineTrackType: timelineTrackType,
            timelineTrackOrder: timelineTrackOrder,
            order: order,
            kind: .video,
            sourceURL: URL(fileURLWithPath: "/tmp/\(id).mp4"),
            displayName: id,
            timelineStartFrame: start,
            timelineEndFrame: start + 30,
            timelineStart: Double(start) / 30,
            timelineEnd: Double(start + 30) / 30,
            sourceFrameCount: 30,
            sourceDuration: 1,
            sourceStartFrame: 0,
            sourceEndFrame: 30,
            sourceMediaFrameCount: 30,
            sourceMediaDuration: 1,
            fps: 30,
            sourceSize: sourceSize,
            sourceInstanceID: "source_\(id)",
            isDeleted: isDeleted
        )
    }
}
