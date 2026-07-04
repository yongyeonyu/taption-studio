import CoreGraphics
import Foundation
import Testing
@testable import Taption

struct NLEProjectGraphSnapshotTests {
    @Test func buildsGraphFromDesktopMappedFieldsWithStableClipTrackAndCutNodes() throws {
        let projectURL = URL(fileURLWithPath: "/tmp/Desktop Sample.aissproj")
        let document = try AISSProjectReader.read(data: Data(desktopProjectJSON.utf8), sourceURL: projectURL)
        let snapshot = NLEProjectGraphSnapshot.make(from: document.mappedFields())

        #expect(snapshot.project.title == "Desktop Sample")
        #expect(snapshot.project.primaryFPS == 30)
        #expect(snapshot.project.totalFrames == 600)
        #expect(snapshot.mediaNodes.count == 2)
        let timelineTrack = try #require(snapshot.timelineTrackNodes.first)
        #expect(snapshot.timelineTrackNodes.count == 1)
        #expect(timelineTrack.trackID == "video_track_0")
        #expect(timelineTrack.type == "video")
        #expect(timelineTrack.order == 0)
        #expect(timelineTrack.startFrame == 0)
        #expect(timelineTrack.endFrame == 600)
        #expect(timelineTrack.start == 0)
        #expect(timelineTrack.end == 20)
        #expect(timelineTrack.clipCount == 2)
        #expect(snapshot.clipNodes.map(\.clipID) == ["clip_a", "clip_b"])
        #expect(snapshot.clipNodes.map(\.timelineTrackNodeID) == [timelineTrack.id, timelineTrack.id])
        #expect(snapshot.clipNodes.map(\.timelineStartFrame) == [0, 300])
        #expect(snapshot.clipNodes.map(\.sourceStartFrame) == [0, 0])
        #expect(snapshot.clipNodes.map(\.sourceEndFrame) == [300, 300])
        #expect(snapshot.clipNodes.map(\.sourceMediaFrameCount) == [300, 300])
        #expect(snapshot.clipTrimHandleNodes.count == 4)
        #expect(snapshot.clipOperationCandidateNodes.count == 5)
        #expect(snapshot.captionTrackNodes.map(\.role) == [.editable, .reference])
        #expect(snapshot.captionTrackNodes.map(\.segmentCount) == [2, 3])
        #expect(snapshot.cutBoundaryNodes.map(\.frame) == [300])
        #expect(snapshot.cutBoundaryNodes.map(\.kind) == [.exact])
        let seam = try #require(snapshot.clipSeamNodes.first)
        let clipATrailingHandle = try #require(trimHandle(for: snapshot.clipNodes[0], edge: .trailing, in: snapshot))
        let clipBLeadingHandle = try #require(trimHandle(for: snapshot.clipNodes[1], edge: .leading, in: snapshot))
        let clipATrailingTrim = try #require(operationCandidate(trimHandleID: clipATrailingHandle.id, in: snapshot))
        let seamJoin = try #require(operationCandidate(seamID: seam.id, in: snapshot))
        #expect(snapshot.clipSeamNodes.count == 1)
        #expect(snapshot.timelineGapNodes.isEmpty)
        #expect(seam.frame == 300)
        #expect(seam.time == 10)
        #expect(seam.timelineTrackNodeID == timelineTrack.id)
        #expect(seam.leftClipNodeID == snapshot.clipNodes[0].id)
        #expect(seam.rightClipNodeID == snapshot.clipNodes[1].id)
        #expect(seam.cutBoundaryNodeID == snapshot.cutBoundaryNodes[0].id)
        #expect(snapshot.edges.contains {
            $0.kind == .clipUsesMedia && $0.sourceID == snapshot.clipNodes[0].id
        })
        #expect(projectContainedTimelineTrackIDs(in: snapshot) == [timelineTrack.id])
        #expect(timelineTrackContainedClipIDs(for: timelineTrack, in: snapshot) == snapshot.clipNodes.map(\.id).sorted())
        #expect(projectContainedClipTrimHandleIDs(in: snapshot) == snapshot.clipTrimHandleNodes.map(\.id).sorted())
        #expect(timelineTrackContainedClipTrimHandleIDs(for: timelineTrack, in: snapshot) == snapshot.clipTrimHandleNodes.map(\.id).sorted())
        #expect(clipOwnedTrimHandleIDs(for: snapshot.clipNodes[0], in: snapshot).count == 2)
        #expect(clipOwnedTrimHandleIDs(for: snapshot.clipNodes[1], in: snapshot).count == 2)
        #expect(projectContainedClipOperationCandidateIDs(in: snapshot) == snapshot.clipOperationCandidateNodes.map(\.id).sorted())
        #expect(timelineTrackContainedClipOperationCandidateIDs(for: timelineTrack, in: snapshot) == snapshot.clipOperationCandidateNodes.map(\.id).sorted())
        #expect(snapshot.edges.contains {
            $0.kind == .clipEndsAtCutBoundary && $0.sourceID == snapshot.clipNodes[0].id
        })
        #expect(snapshot.edges.contains {
            $0.kind == .clipStartsAtCutBoundary && $0.sourceID == snapshot.clipNodes[1].id
        })
        #expect(snapshot.edges.contains {
            $0.kind == .clipPrecedesClip
                && $0.sourceID == snapshot.clipNodes[0].id
                && $0.targetID == snapshot.clipNodes[1].id
        })
        #expect(projectContainedClipSeamIDs(in: snapshot) == [seam.id])
        #expect(timelineTrackContainedClipSeamIDs(for: timelineTrack, in: snapshot) == [seam.id])
        #expect(clipEndingSeamIDs(for: snapshot.clipNodes[0], in: snapshot) == [seam.id])
        #expect(clipStartingSeamIDs(for: snapshot.clipNodes[1], in: snapshot) == [seam.id])
        #expect(clipSeamCutIDs(for: seam, in: snapshot) == [snapshot.cutBoundaryNodes[0].id])
        #expect(trimHandleCutIDs(for: clipATrailingHandle, in: snapshot) == [snapshot.cutBoundaryNodes[0].id])
        #expect(trimHandleCutIDs(for: clipBLeadingHandle, in: snapshot) == [snapshot.cutBoundaryNodes[0].id])
        #expect(trimHandleSeamIDs(for: clipATrailingHandle, in: snapshot) == [seam.id])
        #expect(trimHandleSeamIDs(for: clipBLeadingHandle, in: snapshot) == [seam.id])
        #expect(trimHandleGapIDs(for: clipATrailingHandle, in: snapshot).isEmpty)
        #expect(clipATrailingTrim.kind == .trimTrailingEdge)
        #expect(operationCandidateTrimHandleIDs(for: clipATrailingTrim, in: snapshot) == [clipATrailingHandle.id])
        #expect(operationCandidateCutIDs(for: clipATrailingTrim, in: snapshot) == [snapshot.cutBoundaryNodes[0].id])
        #expect(seamJoin.kind == .joinAdjacentClips)
        #expect(operationCandidateSeamIDs(for: seamJoin, in: snapshot) == [seam.id])
        #expect(operationCandidateCutIDs(for: seamJoin, in: snapshot) == [snapshot.cutBoundaryNodes[0].id])
        #expect(clipOfferedOperationCandidateIDs(for: snapshot.clipNodes[0], in: snapshot).contains(seamJoin.id))
        #expect(clipOfferedOperationCandidateIDs(for: snapshot.clipNodes[1], in: snapshot).contains(seamJoin.id))
        #expect(snapshot.nodeCount == 1 + 2 + 1 + 2 + 4 + 5 + 2 + 1 + 1)
    }

    @Test func buildsGraphFromEditableTrackLoadResultWithoutMixingReferenceTracksIntoFinalTrack() throws {
        let temporaryDirectory = FileManager.default.temporaryDirectory
            .appendingPathComponent("nle-graph-\(UUID().uuidString)", isDirectory: true)
        let subtitlesDirectory = temporaryDirectory
            .appendingPathComponent("Desktop Sample.assets", isDirectory: true)
            .appendingPathComponent("subtitles", isDirectory: true)
        try FileManager.default.createDirectory(at: subtitlesDirectory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: temporaryDirectory) }

        let projectURL = temporaryDirectory.appendingPathComponent("Desktop Sample.aissproj")
        let finalURL = subtitlesDirectory.appendingPathComponent("final.srt")
        let sttURL = subtitlesDirectory.appendingPathComponent("stt1.srt")
        try Data(desktopProjectJSON.utf8).write(to: projectURL)
        try """
        1
        00:00:00,000 --> 00:00:01,000
        Final one

        2
        00:00:01,000 --> 00:00:02,000
        Final two

        """.write(to: finalURL, atomically: true, encoding: .utf8)
        try """
        1
        00:00:00,000 --> 00:00:01,000
        Reference one

        """.write(to: sttURL, atomically: true, encoding: .utf8)

        let loaded = try AISSProjectEditableTrackLoader.loadEditableFinalTrack(from: projectURL)
        let snapshot = NLEProjectGraphSnapshot.make(from: loaded)

        let editable = try #require(snapshot.captionTrackNodes.first { $0.role == .editable })
        let reference = try #require(snapshot.captionTrackNodes.first { $0.role == .reference })
        #expect(editable.segmentCount == 2)
        #expect(reference.segmentCount == 1)
        #expect(editable.path.hasSuffix("final.srt"))
        #expect(reference.path.hasSuffix("stt1.srt"))
        #expect(snapshot.captionSegmentNodes.count == 3)
        #expect(snapshot.captionSegmentNodes.filter { $0.role == .editable }.map(\.cueIndex) == [1, 2])
        #expect(snapshot.captionSegmentNodes.filter { $0.role == .reference }.map(\.cueIndex) == [1])
        #expect(snapshot.captionSegmentNodes.map(\.textCharacterCount).allSatisfy { $0 > 0 })
        #expect(snapshot.edges.contains {
            $0.kind == .trackContainsCaptionSegment && $0.sourceID == editable.id
        })
    }

    @Test func derivesInternalClipBoundaryCutNodesWhenNoExplicitCutExists() throws {
        let document = try AISSProjectReader.read(
            data: Data(desktopProjectWithoutExplicitCutsJSON.utf8),
            sourceURL: URL(fileURLWithPath: "/tmp/Desktop Sample.aissproj")
        )
        let snapshot = NLEProjectGraphSnapshot.make(from: document.mappedFields())

        let derivedCut = try #require(snapshot.cutBoundaryNodes.first { $0.frame == 300 })
        #expect(snapshot.cutBoundaryNodes.count == 1)
        #expect(derivedCut.kind == .exact)
        #expect(derivedCut.source == "timeline_clip_boundary")
        #expect(derivedCut.detector == "clip_boundary_derived")
        #expect(derivedCut.status == "derived")
        #expect(derivedCut.time == 10)
        #expect(snapshot.edges.contains {
            $0.kind == .clipEndsAtCutBoundary
                && $0.sourceID == snapshot.clipNodes[0].id
                && $0.targetID == derivedCut.id
        })
        #expect(snapshot.edges.contains {
            $0.kind == .clipStartsAtCutBoundary
                && $0.sourceID == snapshot.clipNodes[1].id
                && $0.targetID == derivedCut.id
        })
        let seam = try #require(snapshot.clipSeamNodes.first)
        #expect(snapshot.clipSeamNodes.count == 1)
        #expect(seam.frame == derivedCut.frame)
        #expect(seam.cutBoundaryNodeID == derivedCut.id)
        #expect(clipSeamCutIDs(for: seam, in: snapshot) == [derivedCut.id])
    }

    @Test func doesNotDuplicateExplicitCutBoundaryAtClipSeam() throws {
        let document = try AISSProjectReader.read(
            data: Data(desktopProjectJSON.utf8),
            sourceURL: URL(fileURLWithPath: "/tmp/Desktop Sample.aissproj")
        )
        let snapshot = NLEProjectGraphSnapshot.make(from: document.mappedFields())

        let seamCuts = snapshot.cutBoundaryNodes.filter { $0.frame == 300 }
        let explicitCut = try #require(seamCuts.first)
        #expect(seamCuts.count == 1)
        #expect(explicitCut.source == "fixture")
        #expect(explicitCut.detector == "manual")
        #expect(explicitCut.status == "accepted")
        #expect(snapshot.edges.contains {
            $0.kind == .clipEndsAtCutBoundary
                && $0.sourceID == snapshot.clipNodes[0].id
                && $0.targetID == explicitCut.id
        })
        #expect(snapshot.edges.contains {
            $0.kind == .clipStartsAtCutBoundary
                && $0.sourceID == snapshot.clipNodes[1].id
                && $0.targetID == explicitCut.id
        })
        let seam = try #require(snapshot.clipSeamNodes.first)
        #expect(snapshot.clipSeamNodes.count == 1)
        #expect(seam.cutBoundaryNodeID == explicitCut.id)
    }

    @Test func timelineGapDoesNotCreateAdjacentClipSeamNode() throws {
        let document = try AISSProjectReader.read(
            data: Data(desktopProjectWithTimelineGapJSON.utf8),
            sourceURL: URL(fileURLWithPath: "/tmp/Desktop Sample.aissproj")
        )
        let snapshot = NLEProjectGraphSnapshot.make(from: document.mappedFields())

        #expect(snapshot.clipNodes.map(\.timelineStartFrame) == [0, 360])
        #expect(snapshot.cutBoundaryNodes.map(\.frame).contains(300))
        #expect(snapshot.cutBoundaryNodes.map(\.frame).contains(360))
        #expect(snapshot.clipSeamNodes.isEmpty)
        let gap = try #require(snapshot.timelineGapNodes.first)
        let timelineTrack = try #require(snapshot.timelineTrackNodes.first)
        #expect(snapshot.timelineGapNodes.count == 1)
        #expect(gap.startFrame == 300)
        #expect(gap.endFrame == 360)
        #expect(gap.start == 10)
        #expect(gap.end == 12)
        #expect(gap.timelineTrackNodeID == timelineTrack.id)
        #expect(gap.leftClipNodeID == snapshot.clipNodes[0].id)
        #expect(gap.rightClipNodeID == snapshot.clipNodes[1].id)
        #expect(projectContainedTimelineGapIDs(in: snapshot) == [gap.id])
        #expect(timelineTrackContainedTimelineGapIDs(for: timelineTrack, in: snapshot) == [gap.id])
        #expect(clipPrecededTimelineGapIDs(for: snapshot.clipNodes[0], in: snapshot) == [gap.id])
        #expect(timelineGapPrecededClipIDs(for: gap, in: snapshot) == [snapshot.clipNodes[1].id])
        #expect(timelineGapStartCutIDs(for: gap, in: snapshot) == [gap.leftCutBoundaryNodeID])
        #expect(timelineGapEndCutIDs(for: gap, in: snapshot) == [gap.rightCutBoundaryNodeID])
        let clipATrailingHandle = try #require(trimHandle(for: snapshot.clipNodes[0], edge: .trailing, in: snapshot))
        let clipBLeadingHandle = try #require(trimHandle(for: snapshot.clipNodes[1], edge: .leading, in: snapshot))
        let gapClose = try #require(operationCandidate(gapID: gap.id, in: snapshot))
        #expect(trimHandleCutIDs(for: clipATrailingHandle, in: snapshot) == [gap.leftCutBoundaryNodeID])
        #expect(trimHandleCutIDs(for: clipBLeadingHandle, in: snapshot) == [gap.rightCutBoundaryNodeID])
        #expect(trimHandleGapIDs(for: clipATrailingHandle, in: snapshot) == [gap.id])
        #expect(trimHandleGapIDs(for: clipBLeadingHandle, in: snapshot) == [gap.id])
        #expect(trimHandleSeamIDs(for: clipATrailingHandle, in: snapshot).isEmpty)
        #expect(gapClose.kind == .closeTimelineGap)
        #expect(gapClose.startFrame == gap.startFrame)
        #expect(gapClose.endFrame == gap.endFrame)
        #expect(operationCandidateGapIDs(for: gapClose, in: snapshot) == [gap.id])
        #expect(operationCandidateCutIDs(for: gapClose, in: snapshot) == [gap.leftCutBoundaryNodeID, gap.rightCutBoundaryNodeID].sorted())
        #expect(operationCandidateSeamIDs(for: gapClose, in: snapshot).isEmpty)
        #expect(!snapshot.edges.contains { $0.kind == .clipPrecedesClip })
    }

    @Test func secondsOnlyMulticlipProjectsDeriveClipFramesAndClipSeam() throws {
        let document = try AISSProjectReader.read(
            data: Data(desktopProjectSecondsOnlyClipFramesJSON.utf8),
            sourceURL: URL(fileURLWithPath: "/tmp/Desktop Sample.aissproj")
        )
        let snapshot = NLEProjectGraphSnapshot.make(from: document.mappedFields())
        let seam = try #require(snapshot.clipSeamNodes.first)

        #expect(snapshot.clipNodes.map(\.timelineStartFrame) == [0, 300])
        #expect(snapshot.clipNodes.map(\.timelineEndFrame) == [300, 600])
        #expect(snapshot.cutBoundaryNodes.map(\.frame) == [300])
        #expect(snapshot.clipSeamNodes.count == 1)
        #expect(seam.frame == 300)
        #expect(seam.leftClipNodeID == snapshot.clipNodes[0].id)
        #expect(seam.rightClipNodeID == snapshot.clipNodes[1].id)
    }

    @Test func parallelTimelineTracksDoNotCreateCrossTrackSeams() throws {
        let document = try AISSProjectReader.read(
            data: Data(desktopProjectWithParallelVideoTracksJSON.utf8),
            sourceURL: URL(fileURLWithPath: "/tmp/Desktop Sample.aissproj")
        )
        let snapshot = NLEProjectGraphSnapshot.make(from: document.mappedFields())

        #expect(document.timeline.tracks.map(\.id) == ["video_track_0", "video_track_1"])
        #expect(snapshot.timelineTrackNodes.map(\.trackID) == ["video_track_0", "video_track_1"])
        #expect(snapshot.timelineTrackNodes.map(\.clipCount) == [2, 2])
        #expect(snapshot.clipSeamNodes.count == 2)
        #expect(snapshot.timelineGapNodes.isEmpty)

        let mainTrack = try #require(snapshot.timelineTrackNodes.first { $0.trackID == "video_track_0" })
        let overlayTrack = try #require(snapshot.timelineTrackNodes.first { $0.trackID == "video_track_1" })
        let mainClipA = try #require(snapshot.clipNodes.first { $0.clipID == "clip_a" })
        let mainClipB = try #require(snapshot.clipNodes.first { $0.clipID == "clip_b" })
        let overlayClipA = try #require(snapshot.clipNodes.first { $0.clipID == "overlay_a" })
        let overlayClipB = try #require(snapshot.clipNodes.first { $0.clipID == "overlay_b" })

        #expect(mainClipA.timelineTrackNodeID == mainTrack.id)
        #expect(mainClipB.timelineTrackNodeID == mainTrack.id)
        #expect(overlayClipA.timelineTrackNodeID == overlayTrack.id)
        #expect(overlayClipB.timelineTrackNodeID == overlayTrack.id)
        #expect(timelineTrackContainedClipIDs(for: mainTrack, in: snapshot) == [mainClipA.id, mainClipB.id].sorted())
        #expect(timelineTrackContainedClipIDs(for: overlayTrack, in: snapshot) == [overlayClipA.id, overlayClipB.id].sorted())
        #expect(clipPrecededClipIDs(for: mainClipA, in: snapshot) == [mainClipB.id])
        #expect(clipPrecededClipIDs(for: overlayClipA, in: snapshot) == [overlayClipB.id])
        #expect(clipPrecededClipIDs(for: overlayClipA, in: snapshot) != [mainClipB.id])
        #expect(timelineTrackContainedClipSeamIDs(for: mainTrack, in: snapshot).count == 1)
        #expect(timelineTrackContainedClipSeamIDs(for: overlayTrack, in: snapshot).count == 1)
    }

    @Test func parallelTimelineTrackClipSpansKeepTrackOwnership() throws {
        let snapshot = try makeLoadedSnapshot(
            projectJSON: desktopProjectWithParallelVideoTracksJSON,
            finalSRT: captionOverlapSRT,
            speechArtifacts: [
                .init(
                    kind: .vadSpeechRange,
                    source: "shared_clip_audio_cache",
                    start: 9.5,
                    end: 10.5,
                    signature: "parallel-vad-fixture"
                )
            ]
        )
        let mainTrack = try #require(snapshot.timelineTrackNodes.first { $0.trackID == "video_track_0" })
        let overlayTrack = try #require(snapshot.timelineTrackNodes.first { $0.trackID == "video_track_1" })
        let mainClipA = try #require(snapshot.clipNodes.first { $0.clipID == "clip_a" })
        let mainClipB = try #require(snapshot.clipNodes.first { $0.clipID == "clip_b" })
        let overlayClipA = try #require(snapshot.clipNodes.first { $0.clipID == "overlay_a" })
        let overlayClipB = try #require(snapshot.clipNodes.first { $0.clipID == "overlay_b" })

        let seamCaption = try #require(snapshot.captionSegmentNodes.first { $0.startFrame == 285 && $0.endFrame == 315 })
        let captionSpans = captionClipSpans(for: seamCaption, in: snapshot)
        let mainCaptionSpans = captionSpans.filter { $0.timelineTrackNodeID == mainTrack.id }
        let overlayCaptionSpans = captionSpans.filter { $0.timelineTrackNodeID == overlayTrack.id }

        #expect(captionSpans.count == 4)
        #expect(Set(mainCaptionSpans.map(\.clipNodeID)) == Set([mainClipA.id, mainClipB.id]))
        #expect(Set(overlayCaptionSpans.map(\.clipNodeID)) == Set([overlayClipA.id, overlayClipB.id]))
        #expect(Set(timelineTrackContainedCaptionClipSpanIDs(for: mainTrack.id, in: snapshot)).isSuperset(of: mainCaptionSpans.map(\.id)))
        #expect(Set(timelineTrackContainedCaptionClipSpanIDs(for: overlayTrack.id, in: snapshot)).isSuperset(of: overlayCaptionSpans.map(\.id)))

        let artifact = try #require(snapshot.speechArtifactNodes.first)
        let speechSpans = clipSpans(for: artifact, in: snapshot)
        let mainSpeechSpans = speechSpans.filter { $0.timelineTrackNodeID == mainTrack.id }
        let overlaySpeechSpans = speechSpans.filter { $0.timelineTrackNodeID == overlayTrack.id }

        #expect(speechSpans.count == 4)
        #expect(Set(mainSpeechSpans.map(\.clipNodeID)) == Set([mainClipA.id, mainClipB.id]))
        #expect(Set(overlaySpeechSpans.map(\.clipNodeID)) == Set([overlayClipA.id, overlayClipB.id]))
        #expect(Set(timelineTrackContainedSpeechClipSpanIDs(for: mainTrack.id, in: snapshot)) == Set(mainSpeechSpans.map(\.id)))
        #expect(Set(timelineTrackContainedSpeechClipSpanIDs(for: overlayTrack.id, in: snapshot)) == Set(overlaySpeechSpans.map(\.id)))
    }

    @Test func clipOverlapEdgesMirrorMaterializedClipSpanNodes() throws {
        let snapshot = try makeLoadedSnapshot(
            projectJSON: desktopProjectWithParallelVideoTracksJSON,
            finalSRT: captionOverlapSRT,
            speechArtifacts: [
                .init(
                    kind: .vadSpeechRange,
                    source: "shared_clip_audio_cache",
                    start: 9.5,
                    end: 10.5,
                    signature: "parallel-vad-fixture"
                )
            ]
        )

        #expect(captionClipOverlapPairsFromEdges(in: snapshot) == captionClipOverlapPairsFromSpans(in: snapshot))
        #expect(speechClipOverlapPairsFromEdges(in: snapshot) == speechClipOverlapPairsFromSpans(in: snapshot))
    }

    @Test func cachedRangeSortedClipsDriveSeamsAndSpansWithoutReorderingClipNodes() throws {
        let snapshot = try makeLoadedSnapshot(
            projectJSON: desktopProjectWithClipOrderDifferentFromTimelineJSON,
            finalSRT: captionOverlapSRT,
            speechArtifacts: [
                .init(
                    kind: .vadSpeechRange,
                    source: "shared_clip_audio_cache",
                    start: 9.5,
                    end: 10.5,
                    signature: "order-diff-vad-fixture"
                )
            ]
        )
        let clipA = try #require(snapshot.clipNodes.first { $0.clipID == "clip_a" })
        let clipB = try #require(snapshot.clipNodes.first { $0.clipID == "clip_b" })
        let seam = try #require(snapshot.clipSeamNodes.first)
        let seamCaption = try #require(snapshot.captionSegmentNodes.first { $0.startFrame == 285 && $0.endFrame == 315 })
        let artifact = try #require(snapshot.speechArtifactNodes.first)

        #expect(snapshot.clipNodes.map(\.clipID) == ["clip_b", "clip_a"])
        #expect(snapshot.clipSeamNodes.count == 1)
        #expect(seam.leftClipNodeID == clipA.id)
        #expect(seam.rightClipNodeID == clipB.id)
        #expect(snapshot.timelineGapNodes.isEmpty)
        #expect(clipPrecededClipIDs(for: clipA, in: snapshot) == [clipB.id])
        #expect(captionClipSpans(for: seamCaption, in: snapshot).map(\.clipNodeID) == [clipA.id, clipB.id])
        #expect(clipSpans(for: artifact, in: snapshot).map(\.clipNodeID) == [clipA.id, clipB.id])
    }

    @Test func captionSegmentsOverlapTimelineClips() throws {
        let snapshot = try makeLoadedSnapshot(finalSRT: captionOverlapSRT)
        let editableSegments = snapshot.captionSegmentNodes
            .filter { $0.role == .editable }
            .sorted { $0.cueIndex < $1.cueIndex }
        let clipA = try #require(snapshot.clipNodes.first { $0.clipID == "clip_a" })
        let clipB = try #require(snapshot.clipNodes.first { $0.clipID == "clip_b" })

        #expect(overlappedClipIDs(for: editableSegments[0], in: snapshot) == [clipA.id])
        #expect(overlappedClipIDs(for: editableSegments[1], in: snapshot) == [clipA.id, clipB.id].sorted())
    }

    @Test func captionSegmentClipSpansProjectAcrossTimelineClips() throws {
        let snapshot = try makeLoadedSnapshot(finalSRT: captionOverlapSRT)
        let seamCaption = try #require(snapshot.captionSegmentNodes.first { $0.startFrame == 285 && $0.endFrame == 315 })
        let clipA = try #require(snapshot.clipNodes.first { $0.clipID == "clip_a" })
        let clipB = try #require(snapshot.clipNodes.first { $0.clipID == "clip_b" })
        let spans = captionClipSpans(for: seamCaption, in: snapshot)

        #expect(spans.map(\.clipNodeID) == [clipA.id, clipB.id])
        #expect(spans.map(\.timelineTrackNodeID) == [clipA.timelineTrackNodeID, clipB.timelineTrackNodeID])
        #expect(spans.map(\.trackNodeID) == [seamCaption.trackNodeID, seamCaption.trackNodeID])
        #expect(spans.map(\.role) == [.editable, .editable])
        #expect(spans.map(\.cueIndex) == [2, 2])
        #expect(spans.map(\.startFrame) == [285, 300])
        #expect(spans.map(\.endFrame) == [300, 315])
        #expect(spans.map(\.clipRelativeStartFrame) == [285, 0])
        #expect(spans.map(\.clipRelativeEndFrame) == [300, 15])
        #expect(projectedCaptionClipSpanIDs(for: seamCaption, in: snapshot) == spans.map(\.id).sorted())
        #expect(clipContainedCaptionSpanIDs(for: clipA, in: snapshot).contains(spans[0].id))
        #expect(clipContainedCaptionSpanIDs(for: clipB, in: snapshot).contains(spans[1].id))
        #expect(projectContainedCaptionClipSpanIDs(in: snapshot).contains(spans[0].id))
        #expect(projectContainedCaptionClipSpanIDs(in: snapshot).contains(spans[1].id))
        let timelineTrackCaptionSpanIDs = Set(timelineTrackContainedCaptionClipSpanIDs(for: clipA.timelineTrackNodeID, in: snapshot))
        #expect(timelineTrackCaptionSpanIDs.isSuperset(of: spans.map(\.id)))
    }

    @Test func captionSegmentCrossingExplicitCutBoundaryLinksToCut() throws {
        let snapshot = try makeLoadedSnapshot(finalSRT: captionOverlapSRT)
        let crossingSegment = try #require(snapshot.captionSegmentNodes.first { $0.cueIndex == 2 && $0.role == .editable })
        let explicitCut = try #require(snapshot.cutBoundaryNodes.first { $0.frame == 300 })

        #expect(crossedCutBoundaryIDs(for: crossingSegment, in: snapshot) == [explicitCut.id])
    }

    @Test func captionSegmentCrossingDerivedCutBoundaryLinksToCut() throws {
        let snapshot = try makeLoadedSnapshot(
            projectJSON: desktopProjectWithoutExplicitCutsJSON,
            finalSRT: captionOverlapSRT
        )
        let crossingSegment = try #require(snapshot.captionSegmentNodes.first { $0.cueIndex == 2 && $0.role == .editable })
        let derivedCut = try #require(snapshot.cutBoundaryNodes.first { $0.frame == 300 })

        #expect(derivedCut.status == "derived")
        #expect(crossedCutBoundaryIDs(for: crossingSegment, in: snapshot) == [derivedCut.id])
    }

    @Test func captionSegmentTouchingClipBoundaryDoesNotOverlapBothClips() throws {
        let snapshot = try makeLoadedSnapshot(finalSRT: captionBoundaryTouchSRT)
        let segment = try #require(snapshot.captionSegmentNodes.first { $0.role == .editable })
        let clipA = try #require(snapshot.clipNodes.first { $0.clipID == "clip_a" })

        #expect(segment.endFrame == 300)
        #expect(overlappedClipIDs(for: segment, in: snapshot) == [clipA.id])
        #expect(crossedCutBoundaryIDs(for: segment, in: snapshot).isEmpty)
        let spans = captionClipSpans(for: segment, in: snapshot)
        #expect(spans.count == 1)
        #expect(spans.first?.clipNodeID == clipA.id)
        #expect(spans.first?.startFrame == 150)
        #expect(spans.first?.endFrame == 300)
    }

    @Test func captionSegmentNodeIDSurvivesTextOnlyEdit() throws {
        let first = try makeLoadedSnapshot(finalSRT: captionOverlapSRT)
        let second = try makeLoadedSnapshot(finalSRT: captionOverlapRetextedSRT)

        #expect(
            first.captionSegmentNodes.filter { $0.role == .editable }.map(\.id)
            == second.captionSegmentNodes.filter { $0.role == .editable }.map(\.id)
        )
        #expect(
            first.captionSegmentNodes.filter { $0.role == .editable }.map(\.textCharacterCount)
            != second.captionSegmentNodes.filter { $0.role == .editable }.map(\.textCharacterCount)
        )
        #expect(first.captionSegmentClipSpanNodes.map(\.id) == second.captionSegmentClipSpanNodes.map(\.id))
        #expect(first.captionSegmentClipSpanNodes == second.captionSegmentClipSpanNodes)
    }

    @Test func gapCaptionSegmentDoesNotCreateClipSpanNodes() throws {
        let document = try AISSProjectReader.read(
            data: Data(desktopProjectJSON.utf8),
            sourceURL: URL(fileURLWithPath: "/tmp/Desktop Sample.aissproj")
        )
        let loaded = try AISSProjectEditableTrackLoader.loadEditableFinalTrack(from: document) { url in
            if url.lastPathComponent == "final.srt" {
                return captionOverlapSRT
            }
            if url.lastPathComponent == "stt1.srt" {
                return referenceSRT
            }
            return ""
        }
        let gapLoaded = AISSProjectEditableTrackLoadResult(
            document: loaded.document,
            mappedFields: loaded.mappedFields,
            track: loaded.track,
            trackURL: loaded.trackURL,
            subtitles: [
                SubtitleSegment(
                    index: 1,
                    start: 9.5,
                    end: 10.5,
                    text: "Real caption across seam",
                    isGap: false,
                    source: "fixture"
                ),
                SubtitleSegment(
                    index: 2,
                    start: 9.5,
                    end: 10.5,
                    text: "",
                    isGap: true,
                    source: "placeholder_gap"
                )
            ],
            referenceTracks: []
        )
        let snapshot = NLEProjectGraphSnapshot.make(from: gapLoaded)
        let gapCaption = try #require(snapshot.captionSegmentNodes.first { $0.isGap })
        let realCaption = try #require(snapshot.captionSegmentNodes.first { !$0.isGap })

        #expect(overlappedClipIDs(for: gapCaption, in: snapshot).isEmpty)
        #expect(projectedCaptionClipSpanIDs(for: gapCaption, in: snapshot).isEmpty)
        #expect(captionClipSpans(for: realCaption, in: snapshot).count == 2)
        #expect(snapshot.captionSegmentClipSpanNodes.count == 2)
    }

    @Test func speechArtifactRangesLinkToClipsAndCutBoundaries() throws {
        let snapshot = try makeLoadedSnapshot(
            finalSRT: captionOverlapSRT,
            speechArtifacts: [
                .init(
                    kind: .vadSpeechRange,
                    source: "shared_clip_audio_cache",
                    start: 9.5,
                    end: 10.5,
                    signature: "vad-fixture"
                )
            ]
        )
        let artifact = try #require(snapshot.speechArtifactNodes.first)
        let clipA = try #require(snapshot.clipNodes.first { $0.clipID == "clip_a" })
        let clipB = try #require(snapshot.clipNodes.first { $0.clipID == "clip_b" })
        let cut = try #require(snapshot.cutBoundaryNodes.first { $0.frame == 300 })

        #expect(artifact.kind == .vadSpeechRange)
        #expect(artifact.startFrame == 285)
        #expect(artifact.endFrame == 315)
        #expect(overlappedClipIDs(for: artifact, in: snapshot) == [clipA.id, clipB.id].sorted())
        #expect(crossedCutBoundaryIDs(for: artifact, in: snapshot) == [cut.id])
        let spans = clipSpans(for: artifact, in: snapshot)
        #expect(spans.map(\.clipNodeID) == [clipA.id, clipB.id])
        #expect(spans.map(\.timelineTrackNodeID) == [clipA.timelineTrackNodeID, clipB.timelineTrackNodeID])
        #expect(spans.map(\.startFrame) == [285, 300])
        #expect(spans.map(\.endFrame) == [300, 315])
        #expect(spans.map(\.clipRelativeStartFrame) == [285, 0])
        #expect(spans.map(\.clipRelativeEndFrame) == [300, 15])
        #expect(projectedClipSpanIDs(for: artifact, in: snapshot) == spans.map(\.id).sorted())
        #expect(clipContainedSpanIDs(for: clipA, in: snapshot) == [spans[0].id])
        #expect(clipContainedSpanIDs(for: clipB, in: snapshot) == [spans[1].id])
        #expect(projectContainedSpanIDs(in: snapshot) == spans.map(\.id).sorted())
        #expect(timelineTrackContainedSpeechClipSpanIDs(for: clipA.timelineTrackNodeID, in: snapshot) == spans.map(\.id).sorted())
        let seamCaption = try #require(snapshot.captionSegmentNodes.first { $0.startFrame == 285 && $0.endFrame == 315 })
        #expect(overlappedSpeechArtifactClipSpanIDs(for: seamCaption, in: snapshot) == spans.map(\.id).sorted())
        let expectedNodeCount = 1
            + snapshot.mediaNodes.count
            + snapshot.timelineTrackNodes.count
            + snapshot.clipNodes.count
            + snapshot.clipTrimHandleNodes.count
            + snapshot.clipOperationCandidateNodes.count
            + snapshot.captionTrackNodes.count
            + snapshot.captionSegmentNodes.count
            + snapshot.captionSegmentClipSpanNodes.count
            + snapshot.cutBoundaryNodes.count
            + snapshot.clipSeamNodes.count
            + snapshot.timelineGapNodes.count
            + snapshot.speechArtifactNodes.count
            + snapshot.speechArtifactClipSpanNodes.count
        #expect(snapshot.nodeCount == expectedNodeCount)
    }

    @Test func speechArtifactTouchingClipBoundaryDoesNotCrossCut() throws {
        let snapshot = try makeLoadedSnapshot(
            finalSRT: captionOverlapSRT,
            speechArtifacts: [
                .init(
                    kind: .vadSpeechRange,
                    source: "shared_clip_audio_cache",
                    start: 5,
                    end: 10,
                    signature: "vad-touching-boundary"
                )
            ]
        )
        let artifact = try #require(snapshot.speechArtifactNodes.first)
        let clipA = try #require(snapshot.clipNodes.first { $0.clipID == "clip_a" })

        #expect(artifact.endFrame == 300)
        #expect(overlappedClipIDs(for: artifact, in: snapshot) == [clipA.id])
        #expect(crossedCutBoundaryIDs(for: artifact, in: snapshot).isEmpty)
        let spans = clipSpans(for: artifact, in: snapshot)
        #expect(spans.count == 1)
        #expect(spans.first?.clipNodeID == clipA.id)
        #expect(spans.first?.startFrame == 150)
        #expect(spans.first?.endFrame == 300)
    }

    @Test func captionSegmentTouchingSpeechArtifactClipSpanBoundaryDoesNotOverlap() throws {
        let snapshot = try makeLoadedSnapshot(
            finalSRT: captionBoundaryTouchSRT,
            speechArtifacts: [
                .init(
                    kind: .vadSpeechRange,
                    source: "shared_clip_audio_cache",
                    start: 10,
                    end: 10.5,
                    signature: "vad-starts-at-boundary"
                )
            ]
        )
        let caption = try #require(snapshot.captionSegmentNodes.first { $0.startFrame == 150 && $0.endFrame == 300 })
        let artifact = try #require(snapshot.speechArtifactNodes.first)
        let spans = clipSpans(for: artifact, in: snapshot)

        #expect(spans.count == 1)
        #expect(spans.first?.startFrame == 300)
        #expect(overlappedSpeechArtifactClipSpanIDs(for: caption, in: snapshot).isEmpty)
    }

    @Test func sttReferenceCaptionSegmentsOverlapSpeechArtifactsWithoutTextIdentityChurn() throws {
        let artifacts: [NLEProjectGraphSnapshot.SpeechArtifactRange] = [
            .init(
                kind: .recognitionWindow,
                source: "stt1_large",
                start: 0,
                end: 1,
                signature: "recognition-window"
            )
        ]
        let first = try makeLoadedSnapshot(
            finalSRT: captionOverlapSRT,
            sttSRT: referenceSRT,
            speechArtifacts: artifacts
        )
        let second = try makeLoadedSnapshot(
            finalSRT: captionOverlapSRT,
            sttSRT: referenceRetextedSRT,
            speechArtifacts: artifacts
        )
        let firstReference = try #require(first.captionSegmentNodes.first { $0.role == .reference })
        let secondReference = try #require(second.captionSegmentNodes.first { $0.role == .reference })
        let firstArtifact = try #require(first.speechArtifactNodes.first)
        let secondArtifact = try #require(second.speechArtifactNodes.first)

        #expect(firstReference.id == secondReference.id)
        #expect(firstReference.textCharacterCount != secondReference.textCharacterCount)
        #expect(overlappedSpeechArtifactIDs(for: firstReference, in: first) == [firstArtifact.id])
        #expect(overlappedSpeechArtifactIDs(for: secondReference, in: second) == [secondArtifact.id])
        #expect(clipSpans(for: firstArtifact, in: first).map(\.id) == clipSpans(for: secondArtifact, in: second).map(\.id))
        #expect(
            overlappedSpeechArtifactClipSpanIDs(for: firstReference, in: first)
            == overlappedSpeechArtifactClipSpanIDs(for: secondReference, in: second)
        )
    }

    @Test func speechArtifactClipSpanNodeIDsStayDeterministicAcrossRepeatedBuilds() throws {
        let artifacts: [NLEProjectGraphSnapshot.SpeechArtifactRange] = [
            .init(
                kind: .vadSpeechRange,
                source: "shared_clip_audio_cache",
                start: 9.5,
                end: 10.5,
                signature: "vad-fixture"
            )
        ]
        let first = try makeLoadedSnapshot(finalSRT: captionOverlapSRT, speechArtifacts: artifacts)
        let second = try makeLoadedSnapshot(finalSRT: captionOverlapSRT, speechArtifacts: artifacts)

        #expect(first.speechArtifactClipSpanNodes.map(\.id) == second.speechArtifactClipSpanNodes.map(\.id))
        #expect(first.speechArtifactClipSpanNodes == second.speechArtifactClipSpanNodes)
    }

    @Test func captionSegmentClipSpanNodeIDsStayDeterministicAcrossRepeatedBuilds() throws {
        let first = try makeLoadedSnapshot(finalSRT: captionOverlapSRT)
        let second = try makeLoadedSnapshot(finalSRT: captionOverlapSRT)

        #expect(first.captionSegmentClipSpanNodes.map(\.id) == second.captionSegmentClipSpanNodes.map(\.id))
        #expect(first.captionSegmentClipSpanNodes == second.captionSegmentClipSpanNodes)
    }

    @Test func duplicateSpeechArtifactsProduceDistinctClipSpanIDs() throws {
        let artifact = NLEProjectGraphSnapshot.SpeechArtifactRange(
            kind: .vadSpeechRange,
            source: "shared_clip_audio_cache",
            start: 9.5,
            end: 10.5,
            signature: "duplicate-vad"
        )
        let snapshot = try makeLoadedSnapshot(finalSRT: captionOverlapSRT, speechArtifacts: [artifact, artifact])

        #expect(snapshot.speechArtifactNodes.count == 2)
        #expect(snapshot.speechArtifactClipSpanNodes.count == 4)
        #expect(Set(snapshot.speechArtifactNodes.map(\.id)).count == 2)
        #expect(Set(snapshot.speechArtifactClipSpanNodes.map(\.id)).count == 4)
        let seamCaption = try #require(snapshot.captionSegmentNodes.first { $0.startFrame == 285 && $0.endFrame == 315 })
        #expect(overlappedSpeechArtifactClipSpanIDs(for: seamCaption, in: snapshot) == snapshot.speechArtifactClipSpanNodes.map(\.id).sorted())
    }

    @Test func zeroWidthSpeechArtifactDoesNotCreateArtifactOrClipSpanNodes() throws {
        let snapshot = try makeLoadedSnapshot(
            finalSRT: captionOverlapSRT,
            speechArtifacts: [
                .init(
                    kind: .vadSpeechRange,
                    source: "shared_clip_audio_cache",
                    start: 10,
                    end: 10,
                    signature: "zero-width"
                )
            ]
        )

        #expect(snapshot.speechArtifactNodes.isEmpty)
        #expect(snapshot.speechArtifactClipSpanNodes.isEmpty)
        #expect(projectContainedSpanIDs(in: snapshot).isEmpty)
    }

    @Test func graphSnapshotHasDeterministicNodeIDsAcrossRepeatedBuilds() throws {
        let document = try AISSProjectReader.read(data: Data(desktopProjectJSON.utf8), sourceURL: URL(fileURLWithPath: "/tmp/Desktop Sample.aissproj"))
        let first = NLEProjectGraphSnapshot.make(from: document.mappedFields())
        let second = NLEProjectGraphSnapshot.make(from: document.mappedFields())

        #expect(first == second)
        #expect(first.mediaNodes.map(\.id) == second.mediaNodes.map(\.id))
        #expect(first.timelineTrackNodes.map(\.id) == second.timelineTrackNodes.map(\.id))
        #expect(first.clipNodes.map(\.id) == second.clipNodes.map(\.id))
        #expect(first.clipNodes.map(\.timelineTrackNodeID) == second.clipNodes.map(\.timelineTrackNodeID))
        #expect(first.clipTrimHandleNodes.map(\.id) == second.clipTrimHandleNodes.map(\.id))
        #expect(first.clipTrimHandleNodes.map(\.clipNodeID) == second.clipTrimHandleNodes.map(\.clipNodeID))
        #expect(first.clipOperationCandidateNodes.map(\.id) == second.clipOperationCandidateNodes.map(\.id))
        #expect(first.clipOperationCandidateNodes.map(\.kind) == second.clipOperationCandidateNodes.map(\.kind))
        #expect(first.clipSeamNodes.map(\.timelineTrackNodeID) == second.clipSeamNodes.map(\.timelineTrackNodeID))
        #expect(first.timelineGapNodes.map(\.timelineTrackNodeID) == second.timelineGapNodes.map(\.timelineTrackNodeID))
        #expect(first.edges == second.edges)
    }

    @Test func buildsGraphFromPhotoLibraryProjectWithPhotoLibraryMediaNode() throws {
        let document = try AISSProjectReader.read(data: Data(photoLibraryProjectJSON.utf8))
        let snapshot = NLEProjectGraphSnapshot.make(from: document.mappedFields())

        let media = try #require(snapshot.mediaNodes.first)
        #expect(media.url?.scheme == "ph")
        #expect(media.photoLibraryIdentifier == "photos-local-id/L0/001")
        #expect(media.stableIdentity == "ph:photos-local-id/L0/001")
        #expect(snapshot.timelineTrackNodes.isEmpty)
        #expect(snapshot.clipNodes.isEmpty)
        #expect(snapshot.captionTrackNodes.isEmpty)
    }
}

private func overlappedClipIDs(
    for segment: NLEProjectGraphSnapshot.CaptionSegmentNode,
    in snapshot: NLEProjectGraphSnapshot
) -> [String] {
    snapshot.edges
        .filter {
            $0.kind == .captionSegmentOverlapsClip
                && $0.sourceID == segment.id
        }
        .map(\.targetID)
        .sorted()
}

private func crossedCutBoundaryIDs(
    for segment: NLEProjectGraphSnapshot.CaptionSegmentNode,
    in snapshot: NLEProjectGraphSnapshot
) -> [String] {
    snapshot.edges
        .filter {
            $0.kind == .captionSegmentCrossesCutBoundary
                && $0.sourceID == segment.id
        }
        .map(\.targetID)
        .sorted()
}

private func overlappedClipIDs(
    for artifact: NLEProjectGraphSnapshot.SpeechArtifactNode,
    in snapshot: NLEProjectGraphSnapshot
) -> [String] {
    snapshot.edges
        .filter {
            $0.kind == .speechArtifactOverlapsClip
                && $0.sourceID == artifact.id
        }
        .map(\.targetID)
        .sorted()
}

private func captionClipOverlapPairsFromEdges(in snapshot: NLEProjectGraphSnapshot) -> Set<String> {
    Set(
        snapshot.edges
            .filter { $0.kind == .captionSegmentOverlapsClip }
            .map { "\($0.sourceID)|\($0.targetID)" }
    )
}

private func captionClipOverlapPairsFromSpans(in snapshot: NLEProjectGraphSnapshot) -> Set<String> {
    Set(
        snapshot.captionSegmentClipSpanNodes
            .map { "\($0.captionSegmentNodeID)|\($0.clipNodeID)" }
    )
}

private func speechClipOverlapPairsFromEdges(in snapshot: NLEProjectGraphSnapshot) -> Set<String> {
    Set(
        snapshot.edges
            .filter { $0.kind == .speechArtifactOverlapsClip }
            .map { "\($0.sourceID)|\($0.targetID)" }
    )
}

private func speechClipOverlapPairsFromSpans(in snapshot: NLEProjectGraphSnapshot) -> Set<String> {
    Set(
        snapshot.speechArtifactClipSpanNodes
            .map { "\($0.speechArtifactNodeID)|\($0.clipNodeID)" }
    )
}

private func crossedCutBoundaryIDs(
    for artifact: NLEProjectGraphSnapshot.SpeechArtifactNode,
    in snapshot: NLEProjectGraphSnapshot
) -> [String] {
    snapshot.edges
        .filter {
            $0.kind == .speechArtifactCrossesCutBoundary
                && $0.sourceID == artifact.id
        }
        .map(\.targetID)
        .sorted()
}

private func projectedClipSpanIDs(
    for artifact: NLEProjectGraphSnapshot.SpeechArtifactNode,
    in snapshot: NLEProjectGraphSnapshot
) -> [String] {
    snapshot.edges
        .filter {
            $0.kind == .speechArtifactProjectsToClipSpan
                && $0.sourceID == artifact.id
        }
        .map(\.targetID)
        .sorted()
}

private func projectedCaptionClipSpanIDs(
    for segment: NLEProjectGraphSnapshot.CaptionSegmentNode,
    in snapshot: NLEProjectGraphSnapshot
) -> [String] {
    snapshot.edges
        .filter {
            $0.kind == .captionSegmentProjectsToClipSpan
                && $0.sourceID == segment.id
        }
        .map(\.targetID)
        .sorted()
}

private func clipContainedSpanIDs(
    for clip: NLEProjectGraphSnapshot.ClipNode,
    in snapshot: NLEProjectGraphSnapshot
) -> [String] {
    snapshot.edges
        .filter {
            $0.kind == .clipContainsSpeechArtifactSpan
                && $0.sourceID == clip.id
        }
        .map(\.targetID)
        .sorted()
}

private func clipContainedCaptionSpanIDs(
    for clip: NLEProjectGraphSnapshot.ClipNode,
    in snapshot: NLEProjectGraphSnapshot
) -> [String] {
    snapshot.edges
        .filter {
            $0.kind == .clipContainsCaptionSegmentSpan
                && $0.sourceID == clip.id
        }
        .map(\.targetID)
        .sorted()
}

private func projectContainedClipSeamIDs(in snapshot: NLEProjectGraphSnapshot) -> [String] {
    snapshot.edges
        .filter {
            $0.kind == .projectContainsClipSeam
                && $0.sourceID == snapshot.project.id
        }
        .map(\.targetID)
        .sorted()
}

private func projectContainedTimelineTrackIDs(in snapshot: NLEProjectGraphSnapshot) -> [String] {
    snapshot.edges
        .filter {
            $0.kind == .projectContainsTimelineTrack
                && $0.sourceID == snapshot.project.id
        }
        .map(\.targetID)
        .sorted()
}

private func timelineTrackContainedClipIDs(
    for track: NLEProjectGraphSnapshot.TimelineTrackNode,
    in snapshot: NLEProjectGraphSnapshot
) -> [String] {
    snapshot.edges
        .filter {
            $0.kind == .timelineTrackContainsClip
                && $0.sourceID == track.id
        }
        .map(\.targetID)
        .sorted()
}

private func trimHandle(
    for clip: NLEProjectGraphSnapshot.ClipNode,
    edge: NLEProjectGraphSnapshot.ClipTrimHandleEdge,
    in snapshot: NLEProjectGraphSnapshot
) -> NLEProjectGraphSnapshot.ClipTrimHandleNode? {
    snapshot.clipTrimHandleNodes.first {
        $0.clipNodeID == clip.id
            && $0.edge == edge
    }
}

private func projectContainedClipTrimHandleIDs(in snapshot: NLEProjectGraphSnapshot) -> [String] {
    snapshot.edges
        .filter {
            $0.kind == .projectContainsClipTrimHandle
                && $0.sourceID == snapshot.project.id
        }
        .map(\.targetID)
        .sorted()
}

private func timelineTrackContainedClipTrimHandleIDs(
    for track: NLEProjectGraphSnapshot.TimelineTrackNode,
    in snapshot: NLEProjectGraphSnapshot
) -> [String] {
    snapshot.edges
        .filter {
            $0.kind == .timelineTrackContainsClipTrimHandle
                && $0.sourceID == track.id
        }
        .map(\.targetID)
        .sorted()
}

private func clipOwnedTrimHandleIDs(
    for clip: NLEProjectGraphSnapshot.ClipNode,
    in snapshot: NLEProjectGraphSnapshot
) -> [String] {
    snapshot.edges
        .filter {
            $0.kind == .clipOwnsTrimHandle
                && $0.sourceID == clip.id
        }
        .map(\.targetID)
        .sorted()
}

private func operationCandidate(
    trimHandleID: String,
    in snapshot: NLEProjectGraphSnapshot
) -> NLEProjectGraphSnapshot.ClipOperationCandidateNode? {
    snapshot.clipOperationCandidateNodes.first {
        $0.trimHandleNodeID == trimHandleID
    }
}

private func operationCandidate(
    seamID: String,
    in snapshot: NLEProjectGraphSnapshot
) -> NLEProjectGraphSnapshot.ClipOperationCandidateNode? {
    snapshot.clipOperationCandidateNodes.first {
        $0.clipSeamNodeID == seamID
    }
}

private func operationCandidate(
    gapID: String,
    in snapshot: NLEProjectGraphSnapshot
) -> NLEProjectGraphSnapshot.ClipOperationCandidateNode? {
    snapshot.clipOperationCandidateNodes.first {
        $0.timelineGapNodeID == gapID
    }
}

private func projectContainedClipOperationCandidateIDs(in snapshot: NLEProjectGraphSnapshot) -> [String] {
    snapshot.edges
        .filter {
            $0.kind == .projectContainsClipOperationCandidate
                && $0.sourceID == snapshot.project.id
        }
        .map(\.targetID)
        .sorted()
}

private func timelineTrackContainedClipOperationCandidateIDs(
    for track: NLEProjectGraphSnapshot.TimelineTrackNode,
    in snapshot: NLEProjectGraphSnapshot
) -> [String] {
    snapshot.edges
        .filter {
            $0.kind == .timelineTrackContainsClipOperationCandidate
                && $0.sourceID == track.id
        }
        .map(\.targetID)
        .sorted()
}

private func clipOfferedOperationCandidateIDs(
    for clip: NLEProjectGraphSnapshot.ClipNode,
    in snapshot: NLEProjectGraphSnapshot
) -> [String] {
    snapshot.edges
        .filter {
            $0.kind == .clipOffersOperationCandidate
                && $0.sourceID == clip.id
        }
        .map(\.targetID)
        .sorted()
}

private func trimHandleCutIDs(
    for trimHandle: NLEProjectGraphSnapshot.ClipTrimHandleNode,
    in snapshot: NLEProjectGraphSnapshot
) -> [String] {
    snapshot.edges
        .filter {
            $0.kind == .clipTrimHandleAnchorsCutBoundary
                && $0.sourceID == trimHandle.id
        }
        .map(\.targetID)
        .sorted()
}

private func trimHandleSeamIDs(
    for trimHandle: NLEProjectGraphSnapshot.ClipTrimHandleNode,
    in snapshot: NLEProjectGraphSnapshot
) -> [String] {
    snapshot.edges
        .filter {
            $0.kind == .clipTrimHandleAnchorsClipSeam
                && $0.sourceID == trimHandle.id
        }
        .map(\.targetID)
        .sorted()
}

private func trimHandleGapIDs(
    for trimHandle: NLEProjectGraphSnapshot.ClipTrimHandleNode,
    in snapshot: NLEProjectGraphSnapshot
) -> [String] {
    snapshot.edges
        .filter {
            $0.kind == .clipTrimHandleAnchorsTimelineGap
                && $0.sourceID == trimHandle.id
        }
        .map(\.targetID)
        .sorted()
}

private func operationCandidateTrimHandleIDs(
    for candidate: NLEProjectGraphSnapshot.ClipOperationCandidateNode,
    in snapshot: NLEProjectGraphSnapshot
) -> [String] {
    snapshot.edges
        .filter {
            $0.kind == .clipOperationUsesTrimHandle
                && $0.sourceID == candidate.id
        }
        .map(\.targetID)
        .sorted()
}

private func operationCandidateSeamIDs(
    for candidate: NLEProjectGraphSnapshot.ClipOperationCandidateNode,
    in snapshot: NLEProjectGraphSnapshot
) -> [String] {
    snapshot.edges
        .filter {
            $0.kind == .clipOperationUsesClipSeam
                && $0.sourceID == candidate.id
        }
        .map(\.targetID)
        .sorted()
}

private func operationCandidateGapIDs(
    for candidate: NLEProjectGraphSnapshot.ClipOperationCandidateNode,
    in snapshot: NLEProjectGraphSnapshot
) -> [String] {
    snapshot.edges
        .filter {
            $0.kind == .clipOperationUsesTimelineGap
                && $0.sourceID == candidate.id
        }
        .map(\.targetID)
        .sorted()
}

private func operationCandidateCutIDs(
    for candidate: NLEProjectGraphSnapshot.ClipOperationCandidateNode,
    in snapshot: NLEProjectGraphSnapshot
) -> [String] {
    snapshot.edges
        .filter {
            $0.kind == .clipOperationUsesCutBoundary
                && $0.sourceID == candidate.id
        }
        .map(\.targetID)
        .sorted()
}

private func timelineTrackContainedClipSeamIDs(
    for track: NLEProjectGraphSnapshot.TimelineTrackNode,
    in snapshot: NLEProjectGraphSnapshot
) -> [String] {
    snapshot.edges
        .filter {
            $0.kind == .timelineTrackContainsClipSeam
                && $0.sourceID == track.id
        }
        .map(\.targetID)
        .sorted()
}

private func timelineTrackContainedTimelineGapIDs(
    for track: NLEProjectGraphSnapshot.TimelineTrackNode,
    in snapshot: NLEProjectGraphSnapshot
) -> [String] {
    snapshot.edges
        .filter {
            $0.kind == .timelineTrackContainsTimelineGap
                && $0.sourceID == track.id
        }
        .map(\.targetID)
        .sorted()
}

private func timelineTrackContainedCaptionClipSpanIDs(
    for timelineTrackNodeID: String,
    in snapshot: NLEProjectGraphSnapshot
) -> [String] {
    snapshot.edges
        .filter {
            $0.kind == .timelineTrackContainsCaptionSegmentClipSpan
                && $0.sourceID == timelineTrackNodeID
        }
        .map(\.targetID)
        .sorted()
}

private func timelineTrackContainedSpeechClipSpanIDs(
    for timelineTrackNodeID: String,
    in snapshot: NLEProjectGraphSnapshot
) -> [String] {
    snapshot.edges
        .filter {
            $0.kind == .timelineTrackContainsSpeechArtifactClipSpan
                && $0.sourceID == timelineTrackNodeID
        }
        .map(\.targetID)
        .sorted()
}

private func clipPrecededClipIDs(
    for clip: NLEProjectGraphSnapshot.ClipNode,
    in snapshot: NLEProjectGraphSnapshot
) -> [String] {
    snapshot.edges
        .filter {
            $0.kind == .clipPrecedesClip
                && $0.sourceID == clip.id
        }
        .map(\.targetID)
        .sorted()
}

private func clipEndingSeamIDs(
    for clip: NLEProjectGraphSnapshot.ClipNode,
    in snapshot: NLEProjectGraphSnapshot
) -> [String] {
    snapshot.edges
        .filter {
            $0.kind == .clipEndsAtClipSeam
                && $0.sourceID == clip.id
        }
        .map(\.targetID)
        .sorted()
}

private func clipStartingSeamIDs(
    for clip: NLEProjectGraphSnapshot.ClipNode,
    in snapshot: NLEProjectGraphSnapshot
) -> [String] {
    snapshot.edges
        .filter {
            $0.kind == .clipStartsAtClipSeam
                && $0.sourceID == clip.id
        }
        .map(\.targetID)
        .sorted()
}

private func clipSeamCutIDs(
    for seam: NLEProjectGraphSnapshot.ClipSeamNode,
    in snapshot: NLEProjectGraphSnapshot
) -> [String] {
    snapshot.edges
        .filter {
            $0.kind == .clipSeamUsesCutBoundary
                && $0.sourceID == seam.id
        }
        .map(\.targetID)
        .sorted()
}

private func projectContainedTimelineGapIDs(in snapshot: NLEProjectGraphSnapshot) -> [String] {
    snapshot.edges
        .filter {
            $0.kind == .projectContainsTimelineGap
                && $0.sourceID == snapshot.project.id
        }
        .map(\.targetID)
        .sorted()
}

private func clipPrecededTimelineGapIDs(
    for clip: NLEProjectGraphSnapshot.ClipNode,
    in snapshot: NLEProjectGraphSnapshot
) -> [String] {
    snapshot.edges
        .filter {
            $0.kind == .clipPrecedesTimelineGap
                && $0.sourceID == clip.id
        }
        .map(\.targetID)
        .sorted()
}

private func timelineGapPrecededClipIDs(
    for gap: NLEProjectGraphSnapshot.TimelineGapNode,
    in snapshot: NLEProjectGraphSnapshot
) -> [String] {
    snapshot.edges
        .filter {
            $0.kind == .timelineGapPrecedesClip
                && $0.sourceID == gap.id
        }
        .map(\.targetID)
        .sorted()
}

private func timelineGapStartCutIDs(
    for gap: NLEProjectGraphSnapshot.TimelineGapNode,
    in snapshot: NLEProjectGraphSnapshot
) -> [String] {
    snapshot.edges
        .filter {
            $0.kind == .timelineGapStartsAtCutBoundary
                && $0.sourceID == gap.id
        }
        .map(\.targetID)
        .sorted()
}

private func timelineGapEndCutIDs(
    for gap: NLEProjectGraphSnapshot.TimelineGapNode,
    in snapshot: NLEProjectGraphSnapshot
) -> [String] {
    snapshot.edges
        .filter {
            $0.kind == .timelineGapEndsAtCutBoundary
                && $0.sourceID == gap.id
        }
        .map(\.targetID)
        .sorted()
}

private func projectContainedSpanIDs(in snapshot: NLEProjectGraphSnapshot) -> [String] {
    snapshot.edges
        .filter {
            $0.kind == .projectContainsSpeechArtifactClipSpan
                && $0.sourceID == snapshot.project.id
        }
        .map(\.targetID)
        .sorted()
}

private func projectContainedCaptionClipSpanIDs(in snapshot: NLEProjectGraphSnapshot) -> [String] {
    snapshot.edges
        .filter {
            $0.kind == .projectContainsCaptionSegmentClipSpan
                && $0.sourceID == snapshot.project.id
        }
        .map(\.targetID)
        .sorted()
}

private func clipSpans(
    for artifact: NLEProjectGraphSnapshot.SpeechArtifactNode,
    in snapshot: NLEProjectGraphSnapshot
) -> [NLEProjectGraphSnapshot.SpeechArtifactClipSpanNode] {
    let spanIDs = Set(projectedClipSpanIDs(for: artifact, in: snapshot))
    return snapshot.speechArtifactClipSpanNodes
        .filter { spanIDs.contains($0.id) }
        .sorted {
            if $0.startFrame == $1.startFrame {
                return $0.endFrame < $1.endFrame
            }
            return $0.startFrame < $1.startFrame
        }
}

private func captionClipSpans(
    for segment: NLEProjectGraphSnapshot.CaptionSegmentNode,
    in snapshot: NLEProjectGraphSnapshot
) -> [NLEProjectGraphSnapshot.CaptionSegmentClipSpanNode] {
    let spanIDs = Set(projectedCaptionClipSpanIDs(for: segment, in: snapshot))
    return snapshot.captionSegmentClipSpanNodes
        .filter { spanIDs.contains($0.id) }
        .sorted {
            if $0.startFrame == $1.startFrame {
                return $0.endFrame < $1.endFrame
            }
            return $0.startFrame < $1.startFrame
        }
}

private func overlappedSpeechArtifactIDs(
    for segment: NLEProjectGraphSnapshot.CaptionSegmentNode,
    in snapshot: NLEProjectGraphSnapshot
) -> [String] {
    snapshot.edges
        .filter {
            $0.kind == .captionSegmentOverlapsSpeechArtifact
                && $0.sourceID == segment.id
        }
        .map(\.targetID)
        .sorted()
}

private func overlappedSpeechArtifactClipSpanIDs(
    for segment: NLEProjectGraphSnapshot.CaptionSegmentNode,
    in snapshot: NLEProjectGraphSnapshot
) -> [String] {
    snapshot.edges
        .filter {
            $0.kind == .captionSegmentOverlapsSpeechArtifactClipSpan
                && $0.sourceID == segment.id
        }
        .map(\.targetID)
        .sorted()
}

private func makeLoadedSnapshot(
    projectJSON: String = desktopProjectJSON,
    finalSRT: String,
    sttSRT: String = referenceSRT,
    speechArtifacts: [NLEProjectGraphSnapshot.SpeechArtifactRange] = []
) throws -> NLEProjectGraphSnapshot {
    let temporaryDirectory = FileManager.default.temporaryDirectory
        .appendingPathComponent("nle-graph-\(UUID().uuidString)", isDirectory: true)
    let subtitlesDirectory = temporaryDirectory
        .appendingPathComponent("Desktop Sample.assets", isDirectory: true)
        .appendingPathComponent("subtitles", isDirectory: true)
    try FileManager.default.createDirectory(at: subtitlesDirectory, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: temporaryDirectory) }

    let projectURL = temporaryDirectory.appendingPathComponent("Desktop Sample.aissproj")
    try Data(projectJSON.utf8).write(to: projectURL)
    try finalSRT.write(
        to: subtitlesDirectory.appendingPathComponent("final.srt"),
        atomically: true,
        encoding: .utf8
    )
    try sttSRT.write(
        to: subtitlesDirectory.appendingPathComponent("stt1.srt"),
        atomically: true,
        encoding: .utf8
    )

    let loaded = try AISSProjectEditableTrackLoader.loadEditableFinalTrack(from: projectURL)
    return NLEProjectGraphSnapshot.make(from: loaded, speechArtifacts: speechArtifacts)
}

private let desktopProjectJSON = """
{
  "app": "AI Subtitle Studio",
  "version": "04.00.15",
  "project_name": "Desktop Sample",
  "storage_schema": "ai_subtitle_studio.project.v5",
  "mode": "single",
  "video": {
    "primary_path": "/tmp/media/clip-a.mp4",
    "media_kind": "video",
    "duration_sec": 20,
    "primary_fps": 30,
    "total_frames": 600,
    "width": 1920,
    "height": 1080
  },
  "timeline": {
    "total_duration": 20,
    "timebase": {
      "primary_fps": 30,
      "total_frames": 600
    },
    "tracks": [
      {
        "id": "video_track_0",
        "type": "video",
        "clips": [
          {
            "id": "clip_a",
            "order": 0,
            "type": "video",
            "source_path": "/tmp/media/clip-a.mp4",
            "timeline_start": 0,
            "timeline_end": 10,
            "timeline_start_frame": 0,
            "timeline_end_frame": 300,
            "source_duration": 10,
            "fps": 30,
            "width": 1920,
            "height": 1080,
            "source_frame_count": 300
          },
          {
            "id": "clip_b",
            "order": 1,
            "type": "video",
            "source_path": "/tmp/media/clip-b.mp4",
            "timeline_start": 10,
            "timeline_end": 20,
            "timeline_start_frame": 300,
            "timeline_end_frame": 600,
            "source_duration": 10,
            "fps": 30,
            "width": 1280,
            "height": 720,
            "source_frame_count": 300
          }
        ]
      }
    ]
  },
  "analysis": {
    "cut_boundaries": [
      {
        "frame": 300,
        "time": 10,
        "fps": 30,
        "source": "fixture",
        "detector": "manual",
        "status": "accepted"
      }
    ]
  },
  "subtitles": {
    "srt_path": "Desktop Sample.assets/subtitles/final.srt",
    "storage": "external_srt",
    "segment_count": 2,
    "external_tracks": {
      "final": {
        "key": "final",
        "path": "Desktop Sample.assets/subtitles/final.srt",
        "format": "srt",
        "source": "FINAL",
        "segment_count": 2,
        "signature": "final-signature"
      }
    }
  },
  "asset_storage": {
    "mode": "external_srt",
    "base_dir": "Desktop Sample.assets",
    "tracks": {
      "final": {
        "key": "final",
        "path": "Desktop Sample.assets/subtitles/final.srt",
        "format": "srt",
        "source": "FINAL",
        "segment_count": 2,
        "signature": "final-signature"
      },
      "stt_stt1": {
        "key": "stt_stt1",
        "path": "Desktop Sample.assets/subtitles/stt1.srt",
        "format": "srt",
        "source": "STT1",
        "segment_count": 3,
        "signature": "stt1-signature"
      }
    }
  },
  "editor_state": {
    "workspace": {
      "last_playhead": 3
    },
    "stt": {
      "external_tracks": {
        "STT1": {
          "key": "stt_stt1",
          "path": "Desktop Sample.assets/subtitles/stt1.srt",
          "format": "srt",
          "source": "STT1",
          "segment_count": 3,
          "signature": "stt1-signature"
        }
      }
    }
  }
}
"""

private let desktopProjectWithoutExplicitCutsJSON = desktopProjectJSON.replacingOccurrences(
    of: """
  "analysis": {
    "cut_boundaries": [
      {
        "frame": 300,
        "time": 10,
        "fps": 30,
        "source": "fixture",
        "detector": "manual",
        "status": "accepted"
      }
    ]
  },
""",
    with: """
  "analysis": {
    "cut_boundaries": []
  },
"""
)

private let desktopProjectWithParallelVideoTracksJSON = desktopProjectJSON.replacingOccurrences(
    of: """
        ]
      }
    ]
""",
    with: """
        ]
      },
      {
        "id": "video_track_1",
        "type": "video",
        "order": 1,
        "clips": [
          {
            "id": "overlay_a",
            "order": 0,
            "type": "video",
            "source_path": "/tmp/media/overlay-a.mp4",
            "timeline_start": 0,
            "timeline_end": 10,
            "timeline_start_frame": 0,
            "timeline_end_frame": 300,
            "source_duration": 10,
            "fps": 30,
            "width": 1280,
            "height": 720,
            "source_frame_count": 300
          },
          {
            "id": "overlay_b",
            "order": 1,
            "type": "video",
            "source_path": "/tmp/media/overlay-b.mp4",
            "timeline_start": 10,
            "timeline_end": 20,
            "timeline_start_frame": 300,
            "timeline_end_frame": 600,
            "source_duration": 10,
            "fps": 30,
            "width": 1280,
            "height": 720,
            "source_frame_count": 300
          }
        ]
      }
    ]
"""
)

private let desktopProjectWithClipOrderDifferentFromTimelineJSON = desktopProjectJSON
    .replacingOccurrences(
        of: """
            "id": "clip_a",
            "order": 0,
""",
        with: """
            "id": "clip_a",
            "order": 2,
"""
    )

private let desktopProjectWithTimelineGapJSON = desktopProjectWithoutExplicitCutsJSON
    .replacingOccurrences(of: "\"timeline_start\": 10,", with: "\"timeline_start\": 12,")
    .replacingOccurrences(of: "\"timeline_end\": 20,", with: "\"timeline_end\": 22,")
    .replacingOccurrences(of: "\"timeline_start_frame\": 300,", with: "\"timeline_start_frame\": 360,")
    .replacingOccurrences(of: "\"timeline_end_frame\": 600,", with: "\"timeline_end_frame\": 660,")

private let desktopProjectSecondsOnlyClipFramesJSON = desktopProjectJSON
    .replacingOccurrences(of: "            \"timeline_start_frame\": 0,\n", with: "")
    .replacingOccurrences(of: "            \"timeline_end_frame\": 300,\n", with: "")
    .replacingOccurrences(of: "            \"timeline_start_frame\": 300,\n", with: "")
    .replacingOccurrences(of: "            \"timeline_end_frame\": 600,\n", with: "")

private let captionOverlapSRT = """
1
00:00:01,000 --> 00:00:05,000
Inside clip A

2
00:00:09,500 --> 00:00:10,500
Crosses clip seam

"""

private let captionOverlapRetextedSRT = """
1
00:00:01,000 --> 00:00:05,000
Retexted inside clip A with more words

2
00:00:09,500 --> 00:00:10,500
Retexted seam subtitle with different words

"""

private let captionBoundaryTouchSRT = """
1
00:00:05,000 --> 00:00:10,000
Touches boundary

"""

private let referenceSRT = """
1
00:00:00,000 --> 00:00:01,000
Reference

"""

private let referenceRetextedSRT = """
1
00:00:00,000 --> 00:00:01,000
Reference with changed text but same timing

"""

private let photoLibraryProjectJSON = """
{
  "app": "AI Subtitle Studio",
  "version": "04.00.15",
  "project_name": "Photo Library Graph",
  "video": {
    "media_source": "photo_library",
    "photo_library_identifier": "photos-local-id/L0/001",
    "display_name": "Album Clip.mov",
    "media_kind": "video",
    "duration_sec": 12,
    "primary_fps": 30,
    "total_frames": 360,
    "width": 1920,
    "height": 1080
  },
  "timeline": {
    "total_duration": 12,
    "timebase": {
      "primary_fps": 30,
      "total_frames": 360
    },
    "tracks": []
  },
  "subtitles": {
    "srt_path": "",
    "storage": "external_srt",
    "segment_count": 0
  },
  "editor_state": {
    "workspace": {
      "last_playhead": 0
    }
  }
}
"""
