import CoreGraphics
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
        coordinator.recordExpectedTimelineSignature(["initial"])
        #expect(coordinator.expectedTimelineSignature == ["initial"])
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
        #expect(coordinator.expectedTimelineSignature == nil)
        #expect(coordinator.expectedSubtitleSourceRevision == nil)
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
        coordinator.recordExpectedTimelineSignature(["timeline-v1"])
        coordinator.recordExpectedSubtitleSourceRevision(3)

        #expect(!coordinator.hasDocumentConflict(
            currentDocumentIdentity: snapshot.documentIdentity,
            timelineSignature: ["timeline-v1"],
            subtitleSourceRevision: 3
        ))
        #expect(coordinator.hasDocumentConflict(
            currentDocumentIdentity: ClipReorderDocumentIdentity(
                loadedProjectURL: URL(fileURLWithPath: "/tmp/new.aiss"),
                editableFinalTrackURL: nil,
                selectedVideoURL: nil,
                photoLibraryIdentifier: nil
            ),
            timelineSignature: ["timeline-v1"],
            subtitleSourceRevision: 3
        ))
        #expect(coordinator.hasDocumentConflict(
            currentDocumentIdentity: snapshot.documentIdentity,
            timelineSignature: ["timeline-v2"],
            subtitleSourceRevision: 3
        ))
        #expect(coordinator.hasDocumentConflict(
            currentDocumentIdentity: snapshot.documentIdentity,
            timelineSignature: ["timeline-v1"],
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
        timelineTrackOrder: Int = 0
    ) -> AISSProjectMappedClip {
        let start = order * 30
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
