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
        #expect(snapshot.clipNodes.map(\.clipID) == ["clip_a", "clip_b"])
        #expect(snapshot.clipNodes.map(\.timelineStartFrame) == [0, 300])
        #expect(snapshot.captionTrackNodes.map(\.role) == [.editable, .reference])
        #expect(snapshot.captionTrackNodes.map(\.segmentCount) == [2, 3])
        #expect(snapshot.cutBoundaryNodes.map(\.frame) == [300])
        #expect(snapshot.cutBoundaryNodes.map(\.kind) == [.exact])
        #expect(snapshot.edges.contains {
            $0.kind == .clipUsesMedia && $0.sourceID == snapshot.clipNodes[0].id
        })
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
        #expect(snapshot.nodeCount == 1 + 2 + 2 + 2 + 1)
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
    }

    @Test func graphSnapshotHasDeterministicNodeIDsAcrossRepeatedBuilds() throws {
        let document = try AISSProjectReader.read(data: Data(desktopProjectJSON.utf8), sourceURL: URL(fileURLWithPath: "/tmp/Desktop Sample.aissproj"))
        let first = NLEProjectGraphSnapshot.make(from: document.mappedFields())
        let second = NLEProjectGraphSnapshot.make(from: document.mappedFields())

        #expect(first == second)
        #expect(first.mediaNodes.map(\.id) == second.mediaNodes.map(\.id))
        #expect(first.clipNodes.map(\.id) == second.clipNodes.map(\.id))
        #expect(first.edges == second.edges)
    }

    @Test func buildsGraphFromPhotoLibraryProjectWithPhotoLibraryMediaNode() throws {
        let document = try AISSProjectReader.read(data: Data(photoLibraryProjectJSON.utf8))
        let snapshot = NLEProjectGraphSnapshot.make(from: document.mappedFields())

        let media = try #require(snapshot.mediaNodes.first)
        #expect(media.url?.scheme == "ph")
        #expect(media.photoLibraryIdentifier == "photos-local-id/L0/001")
        #expect(media.stableIdentity == "ph:photos-local-id/L0/001")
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
