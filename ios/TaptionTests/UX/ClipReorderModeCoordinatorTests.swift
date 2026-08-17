import CoreGraphics
import Combine
import Foundation
import Testing
@testable import Taption

struct ClipReorderModeCoordinatorTests {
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
            preferredClipID: "clip_2"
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
        coordinator.recordExpectedTimelineRevision(1)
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
        let cancellable = coordinator.objectWillChange.sink {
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

    @Test func targetResolverUsesBinarySlotsAndAdjacentHysteresis() {
        let centers: [CGFloat] = [50, 150, 300, 520]
        #expect(ClipReorderTargetIndexResolver.completeOrderedCenters(
            clipIDs: ["a", "b"],
            framesByClipID: [
                "a": CGRect(x: 200, y: 0, width: 100, height: 50),
                "b": CGRect(x: 20, y: 0, width: 100, height: 50)
            ]
        ) == [70, 250])
        #expect(ClipReorderTargetIndexResolver.completeOrderedCenters(
            clipIDs: ["a", "b"],
            framesByClipID: [
                "a": CGRect(x: 200, y: 0, width: 100, height: 50)
            ]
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
            aspectRatio: ratio
        )
        #expect(abs(normalSize.width - 160) < 0.000_001)
        #expect(abs(normalSize.height - 90) < 0.000_001)

        let malformedInputs: [(CGFloat, CGFloat)] = [
            (CGFloat.nan, CGFloat.nan),
            (CGFloat.infinity, ratio),
            (90, CGFloat.infinity),
            (90, CGFloat.greatestFiniteMagnitude),
            (90, CGFloat.leastNonzeroMagnitude)
        ]
        for (height, aspectRatio) in malformedInputs {
            let size = ClipReorderThumbnailLayoutPolicy.displaySize(
                proposedHeight: height,
                aspectRatio: aspectRatio
            )
            #expect(size.width.isFinite)
            #expect(size.height.isFinite)
            #expect(size.width > 0)
            #expect(size.height > 0)
        }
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

    @Test func touchDownHighlightImmediatelyReplacesThePreviouslyActiveThumbnail() {
        #expect(ClipReorderSelectionHighlightPolicy.isHighlighted(
            clipID: "b",
            activeClipID: "a",
            touchDownClipID: "b"
        ))
        #expect(!ClipReorderSelectionHighlightPolicy.isHighlighted(
            clipID: "a",
            activeClipID: "a",
            touchDownClipID: "b"
        ))
        #expect(ClipReorderSelectionHighlightPolicy.isHighlighted(
            clipID: "a",
            activeClipID: "a",
            touchDownClipID: nil
        ))
    }

    @Test func selectedThumbnailPromotesToDragWithoutTheLongPressWindow() {
        #expect(ClipReorderDragActivationPolicy.minimumPressDuration == 0)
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
        #expect(ClipReorderDragGestureLifecyclePolicy.shouldSettleBeforeSelection(
            locallyDraggedClipID: "b",
            presentedDraggedClipID: nil
        ))
        #expect(ClipReorderDragGestureLifecyclePolicy.shouldSettleBeforeSelection(
            locallyDraggedClipID: nil,
            presentedDraggedClipID: "b"
        ))
        #expect(!ClipReorderDragGestureLifecyclePolicy.shouldSettleBeforeSelection(
            locallyDraggedClipID: nil,
            presentedDraggedClipID: nil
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
        _ = try #require(coordinator.move(clipID: "clip_150", to: 0))
        coordinator.scheduleDocumentPreview {}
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
            let order = coordinator.move(clipID: "clip_150", to: target)
            coordinator.scheduleDocumentPreview {}
            samples.append(
                (ProcessInfo.processInfo.systemUptime - startedAt) * 1_000
            )
            _ = try #require(order)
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
        )
        #expect(sorted[p95Index] <= 4.167)
    }

    @MainActor
    @Test func coalescedDocumentPreviewWorkFitsTwoHundredFortyHertzBudget() throws {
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
        let snapshot = model.makeNLEClipReorderDocumentSnapshot()
        model.beginNLEClipReorderPreviewSession(from: snapshot)
        defer { model.endNLEClipReorderPreviewSession() }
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
        var samples: [Double] = []
        var didSetSamples: [Double] = []
        var timelineSpliceSamples: [Double] = []
        var presentationPublishSamples: [Double] = []
        var followUpSamples: [Double] = []
        samples.reserveCapacity(60)
        didSetSamples.reserveCapacity(60)
        timelineSpliceSamples.reserveCapacity(60)
        presentationPublishSamples.reserveCapacity(60)
        followUpSamples.reserveCapacity(60)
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
            if let profile = model.latestSubtitleTimingCommitProfile {
                didSetSamples.append(profile.didSetMilliseconds)
                timelineSpliceSamples.append(profile.timelineSpliceMilliseconds)
                presentationPublishSamples.append(
                    profile.presentationPublishMilliseconds
                )
                followUpSamples.append(profile.followUpMilliseconds)
            }
            #expect(didPreview)
        }
        let sorted = samples.sorted()
        let p95Index = min(
            sorted.count - 1,
            max(0, Int(ceil(Double(sorted.count) * 0.95)) - 1)
        )
        print(
            "clip_reorder_document_work_240hz"
                + " p50_ms=\(sorted[sorted.count / 2])"
                + " p95_ms=\(sorted[p95Index])"
                + " max_ms=\(sorted.last ?? 0)"
        )
        if !didSetSamples.isEmpty {
            func percentile95(_ values: [Double]) -> Double {
                let sortedValues = values.sorted()
                let index = min(
                    sortedValues.count - 1,
                    max(0, Int(ceil(Double(sortedValues.count) * 0.95)) - 1)
                )
                return sortedValues[index]
            }
            print(
                "clip_reorder_display_preview_stages"
                    + " did_set_p95_ms=\(percentile95(didSetSamples))"
                    + " splice_p95_ms=\(percentile95(timelineSpliceSamples))"
                    + " publish_p95_ms=\(percentile95(presentationPublishSamples))"
                    + " follow_up_p95_ms=\(percentile95(followUpSamples))"
            )
        }
        #expect(sorted[p95Index] <= 4.167)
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

    private static func documentSnapshot(
        clips: [AISSProjectMappedClip]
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
            subtitles: [],
            subtitleSourceRevision: 0,
            subtitleAuthority: .visibleTimeline,
            selectedSubtitleID: nil,
            playheadFrame: 0
        )
    }

    private static func clip(
        id: String,
        order: Int,
        sourceSize: CGSize,
        timelineTrackType: String = "video",
        timelineTrackID: String = "video_track_0",
        timelineTrackOrder: Int = 0,
        timelineStartFrame: Int? = nil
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
            sourceInstanceID: "source_\(id)"
        )
    }
}
