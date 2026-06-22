import Foundation
import Testing
@testable import Taption

struct ProjectBrowserEntryMetadataResolverTests {
    @Test func resolvesManagedProjectMetadataFromAISSManifest() throws {
        let temporaryDirectory = FileManager.default.temporaryDirectory
            .appendingPathComponent("project-browser-metadata-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: temporaryDirectory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: temporaryDirectory) }

        let projectURL = temporaryDirectory.appendingPathComponent("Camera Roll Clip.aissproj")
        try Data(projectJSON.utf8).write(to: projectURL)
        let modifiedAt = Date(timeIntervalSince1970: 1_700_000_000)
        try FileManager.default.setAttributes([.modificationDate: modifiedAt], ofItemAtPath: projectURL.path)

        let path = projectURL.standardizedFileURL.path
        let entry = RecentProjectEntry(
            id: path,
            displayName: "Camera Roll Clip",
            path: path,
            bookmarkData: nil,
            lastOpenedAt: Date(timeIntervalSince1970: 1),
            sourceKind: .aissProject
        )

        let metadata = ProjectBrowserEntryMetadataResolver.resolve(for: entry)

        #expect(metadata.updatedAtText.hasPrefix("Updated 2023-"))
        #expect(metadata.videoInfoText == "Video Camera Roll Clip.mov - 1920x1080 - 60 fps - 2:05")
        #expect(metadata.subtitleInfoText == "Subtitles 7 cues")
    }

    @Test func fallbackUsesPhotoLibraryLabelAndUnavailableSubtitles() {
        let entry = RecentProjectEntry(
            id: "mediaSession|subtitle:/tmp/sample.srt|video:|photo:asset-id",
            displayName: "Mixed Session",
            path: "/tmp/sample.srt",
            bookmarkData: nil,
            lastOpenedAt: Date(timeIntervalSince1970: 1_700_000_000),
            sourceKind: .mediaSession,
            photoLibraryVideoIdentifier: "asset-id"
        )

        let metadata = ProjectBrowserEntryMetadataResolver.fallback(for: entry)

        #expect(metadata.videoInfoText == "Video Photo Library video")
        #expect(metadata.subtitleInfoText == "Subtitles unavailable")
    }
}

private let projectJSON = """
{
  "app": "taption",
  "version": "1",
  "phase": "mobile",
  "project_name": "Camera Roll Clip",
  "storage_schema": "external_srt",
  "mode": "single",
  "video": {
    "primary_path": "ph://asset-id",
    "media_source": "photo_library",
    "photo_library_identifier": "asset-id",
    "display_name": "Camera Roll Clip.mov",
    "media_kind": "video",
    "duration_sec": 125.2,
    "primary_fps": 60,
    "frame_duration": 0.0166667,
    "total_frames": 7512,
    "width": 1920,
    "height": 1080,
    "resolution": "1920x1080",
    "clip_count": 1
  },
  "subtitles": {
    "srt_path": "Camera Roll Clip.assets/subtitles/final.srt",
    "storage": "external_srt",
    "segment_count": 7,
    "segment_signature": "",
    "external_tracks": {}
  },
  "editor_state": {
    "schema": "taption_local_project_v1",
    "mode": "single",
    "subtitles": {
      "storage": "external_srt",
      "srt_path": "Camera Roll Clip.assets/subtitles/final.srt",
      "segment_count": 7
    }
  }
}
"""
