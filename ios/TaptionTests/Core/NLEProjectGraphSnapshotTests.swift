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
