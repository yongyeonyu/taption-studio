import CoreGraphics
import Foundation
import Testing
@testable import Taption

struct AISSProjectReaderTests {
    @Test func readsDesktopExternalStorageProjectManifest() throws {
        let document = try AISSProjectReader.read(data: Data(externalProjectJSON.utf8))

        #expect(document.app == "AI Subtitle Studio")
        #expect(document.version == "04.00.15")
        #expect(document.projectName == "Desktop Sample")
        #expect(document.storageSchema == "ai_subtitle_studio.project.v5")
        #expect(document.video.primaryPath == "/Users/example/Movies/Desktop Sample.mp4")
        #expect(document.video.primaryFPS == FrameClockSync.normalizeFPS(29.97))
        #expect(document.video.totalFrames == 1798)
        #expect(document.timeline.primaryFPS == FrameClockSync.normalizeFPS(29.97))
        #expect(document.timeline.tracks.count == 1)
        #expect(document.timeline.tracks[0].id == "video_track_0")
        #expect(document.timeline.tracks[0].type == "video")
        #expect(document.timeline.tracks[0].order == 0)
        #expect(document.timeline.clips.count == 1)
        #expect(document.timeline.clips[0].timelineTrackID == "video_track_0")
        #expect(document.timeline.clips[0].timelineTrackType == "video")
        #expect(document.timeline.clips[0].timelineTrackOrder == 0)
        #expect(document.timeline.clips[0].sourcePath == "/Users/example/Movies/Desktop Sample.mp4")
        #expect(document.cutBoundaries.map(\.frame) == [300, 900])
        #expect(document.cutBoundaries.map(\.kind) == [.exact, .exact])
        #expect(document.provisionalCutBoundaries.map(\.frame) == [450])
        #expect(document.provisionalCutBoundaries.map(\.kind) == [.detected])
        #expect(document.usesExternalSubtitleStorage)
        #expect(document.subtitles.srtPath == "Desktop Sample.assets/subtitles/final.srt")
        #expect(document.subtitles.segmentCount == 3)
        #expect(document.editableFinalTrack?.path == "Desktop Sample.assets/subtitles/final.srt")
        #expect(document.assetStorage?.tracks["stt_stt1"]?.path == "Desktop Sample.assets/subtitles/stt1.srt")
        #expect(document.assetStorage?.tracks["stt_stt2"]?.path == "Desktop Sample.assets/subtitles/stt2.srt")
        #expect(document.editorState.mediaFiles == ["/Users/example/Movies/Desktop Sample.mp4"])
        #expect(document.editorState.sttExternalTracks["STT1"]?.path == "Desktop Sample.assets/subtitles/stt1.srt")
        #expect(document.editorState.sttExternalTracks["STT2"]?.path == "Desktop Sample.assets/subtitles/stt2.srt")
        #expect(document.editorState.lastPlayhead == 12.5)
        #expect(document.editorState.videoCanvasDisplaySettings == .default)
    }

    @Test func resolvesRelativeProjectAssetPathsBesideProjectFile() throws {
        let temporaryDirectory = FileManager.default.temporaryDirectory
            .appendingPathComponent("aiss-reader-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: temporaryDirectory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: temporaryDirectory) }

        let projectURL = temporaryDirectory.appendingPathComponent("Desktop Sample.aissproj")
        try Data(externalProjectJSON.utf8).write(to: projectURL)

        let document = try AISSProjectReader.load(from: projectURL)
        let finalURL = try #require(document.editableFinalTrack.flatMap { document.resolvedURL(for: $0.path) })

        #expect(finalURL.path.hasSuffix("Desktop Sample.assets/subtitles/final.srt"))
        #expect(finalURL.deletingLastPathComponent().lastPathComponent == "subtitles")
    }

    @Test func mapsDesktopProjectFieldsIntoMobileLoadPlan() throws {
        let temporaryDirectory = FileManager.default.temporaryDirectory
            .appendingPathComponent("aiss-map-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: temporaryDirectory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: temporaryDirectory) }

        let projectURL = temporaryDirectory.appendingPathComponent("Desktop Sample.aissproj")
        try Data(externalProjectJSON.utf8).write(to: projectURL)

        let document = try AISSProjectReader.load(from: projectURL)
        let mapped = document.mappedFields()

        #expect(mapped.title == "Desktop Sample")
        #expect(mapped.primaryFPS == FrameClockSync.normalizeFPS(29.97))
        #expect(mapped.frameDuration == 1 / FrameClockSync.normalizeFPS(29.97))
        #expect(mapped.totalFrames == 1798)
        #expect(mapped.totalDuration == 60)
        #expect(mapped.mediaAsset?.kind == .video)
        #expect(mapped.mediaAsset?.displayName == "Desktop Sample.mp4")
        #expect(mapped.mediaAsset?.sourceSize == CGSize(width: 1920, height: 1080))
        #expect(
            mapped.timelineState.playheadTime
                == FrameClockSync.time(
                    for: 375,
                    fps: FrameClockSync.normalizeFPS(29.97)
                )
        )
        #expect(mapped.timelineState.visibleDuration == 60)
        #expect(mapped.lastPlayheadFrame == 375)
        #expect(mapped.clips.first?.timelineTrackID == "video_track_0")
        #expect(mapped.clips.first?.timelineTrackType == "video")
        #expect(mapped.clips.first?.timelineTrackOrder == 0)
        #expect(mapped.clips.first?.timelineStartFrame == 0)
        #expect(mapped.clips.first?.timelineEndFrame == 1798)
        #expect(mapped.clips.first?.sourceFrameCount == 1798)
        #expect(mapped.clips.first?.sourceStartFrame == 0)
        #expect(mapped.clips.first?.sourceEndFrame == 1798)
        #expect(mapped.clips.first?.sourceMediaFrameCount == 1798)
        #expect(mapped.cutBoundaries.map(\.frame) == [300, 450, 900])
        #expect(mapped.cutBoundaries.map(\.kind) == [.exact, .detected, .exact])
        #expect(mapped.assetBaseURL?.path.hasSuffix("Desktop Sample.assets") == true)
        #expect(mapped.editableFinalTrack?.role == .editable)
        #expect(mapped.editableFinalTrack?.url?.path.hasSuffix("Desktop Sample.assets/subtitles/final.srt") == true)
        #expect(mapped.referenceTextTracks.map(\.source) == ["STT1", "STT2"])
        #expect(mapped.referenceTextTracks.map(\.role) == [.reference, .reference])
        #expect(mapped.editorMediaURLs.map(\.lastPathComponent) == ["Desktop Sample.mp4"])
        #expect(mapped.videoCanvasDisplaySettings == .default)
        #expect(mapped.subtitleProjectShell.title == "Desktop Sample")
        #expect(mapped.subtitleProjectShell.mediaAsset?.displayName == "Desktop Sample.mp4")
        #expect(mapped.subtitleProjectShell.subtitles.isEmpty)
    }

    @Test func loadsEditableFinalSRTTrackFromDesktopProjectAssets() throws {
        let temporaryDirectory = FileManager.default.temporaryDirectory
            .appendingPathComponent("aiss-final-\(UUID().uuidString)", isDirectory: true)
        let subtitlesDirectory = temporaryDirectory
            .appendingPathComponent("Desktop Sample.assets", isDirectory: true)
            .appendingPathComponent("subtitles", isDirectory: true)
        try FileManager.default.createDirectory(at: subtitlesDirectory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: temporaryDirectory) }

        let projectURL = temporaryDirectory.appendingPathComponent("Desktop Sample.aissproj")
        let finalURL = subtitlesDirectory.appendingPathComponent("final.srt")
        let stt1URL = subtitlesDirectory.appendingPathComponent("stt1.srt")
        let stt2URL = subtitlesDirectory.appendingPathComponent("stt2.srt")
        try Data(externalProjectJSON.utf8).write(to: projectURL)
        try """
        1
        00:00:01,000 --> 00:00:02,000
        First editable line

        2
        00:00:02,500 --> 00:00:04,000
        Second editable line

        """.write(to: finalURL, atomically: true, encoding: .utf8)
        try """
        1
        00:00:00,900 --> 00:00:02,100
        STT1 candidate

        """.write(to: stt1URL, atomically: true, encoding: .utf8)
        try """
        1
        00:00:01,100 --> 00:00:02,200
        STT2 candidate

        2
        00:00:02,600 --> 00:00:04,100
        STT2 second candidate

        """.write(to: stt2URL, atomically: true, encoding: .utf8)

        let result = try AISSProjectEditableTrackLoader.loadEditableFinalTrack(from: projectURL)

        #expect(result.track.role == .editable)
        #expect(result.trackURL.standardizedFileURL.path == finalURL.standardizedFileURL.path)
        #expect(result.subtitles.map(\.text) == ["First editable line", "Second editable line"])
        #expect(result.subtitles.map(\.index) == [1, 2])
        #expect(result.mappedFields.referenceTextTracks.map(\.source) == ["STT1", "STT2"])
        #expect(result.referenceTracks.map(\.source) == ["STT1", "STT2"])
        #expect(result.referenceTracks.map(\.isReadable) == [true, true])
        #expect(result.referenceTracks.map(\.trackURL?.lastPathComponent) == ["stt1.srt", "stt2.srt"])
        #expect(result.referenceTracks.map { $0.subtitles.map(\.text) } == [["STT1 candidate"], ["STT2 candidate", "STT2 second candidate"]])
        #expect(result.referenceTracks[0].rawContent?.contains("STT1 candidate") == true)
        #expect(result.referenceTracks[1].track.role == .reference)
    }

    @Test func savingEditableFinalTrackRewritesOnlyFinalSRTAndPreservesReferenceTracks() throws {
        let temporaryDirectory = FileManager.default.temporaryDirectory
            .appendingPathComponent("aiss-final-save-\(UUID().uuidString)", isDirectory: true)
        let subtitlesDirectory = temporaryDirectory
            .appendingPathComponent("Desktop Sample.assets", isDirectory: true)
            .appendingPathComponent("subtitles", isDirectory: true)
        try FileManager.default.createDirectory(at: subtitlesDirectory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: temporaryDirectory) }

        let projectURL = temporaryDirectory.appendingPathComponent("Desktop Sample.aissproj")
        let finalURL = subtitlesDirectory.appendingPathComponent("final.srt")
        let stt1URL = subtitlesDirectory.appendingPathComponent("stt1.srt")
        let stt2URL = subtitlesDirectory.appendingPathComponent("stt2.srt")
        try Data(externalProjectJSON.utf8).write(to: projectURL)
        try """
        1
        00:00:00,000 --> 00:00:01,000
        Original final

        """.write(to: finalURL, atomically: true, encoding: .utf8)
        try """
        1
        00:00:00,000 --> 00:00:01,000
        Preserved STT1

        """.write(to: stt1URL, atomically: true, encoding: .utf8)
        try """
        1
        00:00:00,000 --> 00:00:01,000
        Preserved STT2

        """.write(to: stt2URL, atomically: true, encoding: .utf8)

        let loaded = try AISSProjectEditableTrackLoader.loadEditableFinalTrack(from: projectURL)
        let beforeSTT1 = try String(contentsOf: stt1URL, encoding: .utf8)
        let beforeSTT2 = try String(contentsOf: stt2URL, encoding: .utf8)
        let result = try AISSProjectFinalTrackSaver.saveFinalTrack(
            subtitles: [
                SubtitleSegment(index: 1, start: 0, end: 1.2, text: "Updated mobile final")
            ],
            to: loaded.trackURL,
            projectURL: projectURL,
            preserving: loaded.referenceTracks
        )

        #expect(result.trackURL.standardizedFileURL.path == finalURL.standardizedFileURL.path)
        #expect(result.subtitleCount == 1)
        #expect(result.referenceTrackCount == 2)
        #expect(result.backupURL.deletingLastPathComponent().lastPathComponent == "자막백업")
        let savedFinal = try String(contentsOf: finalURL, encoding: .utf8)
        let backedUpFinal = try String(contentsOf: result.backupURL, encoding: .utf8)
        let afterSTT1 = try String(contentsOf: stt1URL, encoding: .utf8)
        let afterSTT2 = try String(contentsOf: stt2URL, encoding: .utf8)
        #expect(savedFinal.contains("Updated mobile final"))
        #expect(backedUpFinal.contains("Original final"))
        #expect(afterSTT1 == beforeSTT1)
        #expect(afterSTT2 == beforeSTT2)
    }

    @Test func finalTrackBackupPathUsesProjectSiblingDirectoryAndNeverOverwrites() throws {
        let timeZone = try #require(TimeZone(secondsFromGMT: 0))
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        let date = try #require(calendar.date(
            from: DateComponents(
                year: 2026,
                month: 7,
                day: 26,
                hour: 2,
                minute: 3,
                second: 4
            )
        ))
        let projectURL = URL(fileURLWithPath: "/tmp/Desktop Sample.aissproj")
        let trackURL = URL(
            fileURLWithPath: "/tmp/Desktop Sample.assets/subtitles/final.srt"
        )
        let first = AISSProjectFinalTrackSaver.backupURL(
            projectURL: projectURL,
            trackURL: trackURL,
            date: date,
            timeZone: timeZone,
            fileExists: { _ in false }
        )
        let collision = AISSProjectFinalTrackSaver.backupURL(
            projectURL: projectURL,
            trackURL: trackURL,
            date: date,
            timeZone: timeZone,
            fileExists: { $0 == first.path }
        )
        let inferred = AISSProjectFinalTrackSaver.backupURL(
            projectURL: nil,
            trackURL: trackURL,
            date: date,
            timeZone: timeZone,
            fileExists: { _ in false }
        )

        #expect(first.path == "/tmp/자막백업/final_20260726_020304.srt")
        #expect(collision.path == "/tmp/자막백업/final_20260726_020304_001.srt")
        #expect(inferred.path == first.path)
    }

    @Test func failedFinalTrackWriteRestoresBackupOverPartialOutput() throws {
        let temporaryDirectory = FileManager.default.temporaryDirectory
            .appendingPathComponent("aiss-final-restore-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: temporaryDirectory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: temporaryDirectory) }
        let projectURL = temporaryDirectory.appendingPathComponent("Desktop Sample.aissproj")
        let finalURL = temporaryDirectory.appendingPathComponent("final.srt")
        try Data("{}".utf8).write(to: projectURL)
        try "Original final".write(to: finalURL, atomically: true, encoding: .utf8)

        do {
            _ = try AISSProjectFinalTrackSaver.saveFinalTrack(
                subtitles: [
                    SubtitleSegment(index: 1, start: 0, end: 1, text: "New final")
                ],
                to: finalURL,
                projectURL: projectURL,
                preserving: [],
                writeText: { _, url in
                    try "Partial output".write(to: url, atomically: true, encoding: .utf8)
                    throw CocoaError(.fileWriteUnknown)
                }
            )
            Issue.record("Expected final-track write failure")
        } catch let error as AISSProjectFinalTrackSaveError {
            guard case .writeFailedRestored(let trackFilename, let backupFilename) = error else {
                Issue.record("Unexpected save error: \(error)")
                return
            }
            #expect(trackFilename == "final.srt")
            #expect(backupFilename.hasPrefix("final_"))
            #expect(
                AISSProjectFinalTrackSaver.recoveryAction(for: error)
                    == .reportRestoredBackup
            )
        }

        #expect(try String(contentsOf: finalURL, encoding: .utf8) == "Original final")
    }

    @Test func failedBackupCancelsProjectOverwriteAndRoutesToSRTFallback() throws {
        let finalURL = URL(fileURLWithPath: "/tmp/final.srt")
        var didWriteFinal = false

        do {
            _ = try AISSProjectFinalTrackSaver.saveFinalTrack(
                subtitles: [
                    SubtitleSegment(index: 1, start: 0, end: 1, text: "New final")
                ],
                to: finalURL,
                preserving: [],
                createBackup: { _, _, _ in
                    throw CocoaError(.fileWriteNoPermission)
                },
                writeText: { _, _ in
                    didWriteFinal = true
                }
            )
            Issue.record("Expected backup failure")
        } catch let error as AISSProjectFinalTrackSaveError {
            #expect(error == .backupFailed("final.srt"))
            #expect(
                AISSProjectFinalTrackSaver.recoveryAction(for: error)
                    == .fallbackToSRTExport
            )
        }

        #expect(!didWriteFinal)
    }

    @Test func readsInlineVectorCanvasProjectWithoutAssetStorage() throws {
        let document = try AISSProjectReader.read(data: Data(inlineProjectJSON.utf8))

        #expect(document.projectName == "Inline Canvas")
        #expect(!document.usesExternalSubtitleStorage)
        #expect(document.assetStorage == nil)
        #expect(document.subtitles.segmentCount == 2)
        #expect(document.editableFinalTrack?.path == "Inline Canvas.srt")
        #expect(document.editorState.subtitleStorage == "vector_canvas")
        #expect(document.editorState.subtitleSegmentCount == 2)
        #expect(document.timeline.totalFrames == 900)
    }

    @Test func preservesPhotoLibraryPrimaryPathAsPHURL() throws {
        let document = try AISSProjectReader.read(data: Data(photoLibraryProjectJSON.utf8))
        let mapped = document.mappedFields()

        #expect(document.video.primaryPath == "ph://C44AF739-127D-572D-AD83-417C7E879045/L0/001")
        #expect(mapped.mediaAsset?.url.scheme == "ph")
        #expect(
            mapped.mediaAsset?.url.absoluteString
                == "ph:///C44AF739%2D127D%2D572D%2DAD83%2D417C7E879045%2FL0%2F001"
        )
        #expect(mapped.photoLibraryVideoIdentifier == "C44AF739-127D-572D-AD83-417C7E879045/L0/001")
    }

    @Test func mapsExplicitPhotoLibraryVideoReferenceWithoutFilePath() throws {
        let document = try AISSProjectReader.read(data: Data(explicitPhotoLibraryProjectJSON.utf8))
        let mapped = document.mappedFields()

        #expect(document.video.mediaSource == "photo_library")
        #expect(document.video.photoLibraryIdentifier == "photos-explicit-id/L0/001")
        #expect(mapped.photoLibraryVideoIdentifier == "photos-explicit-id/L0/001")
        #expect(mapped.mediaAsset?.url.scheme == "ph")
        #expect(mapped.mediaAsset?.displayName == "Album Clip.mov")
    }

    @Test func rejectsInvalidProjectJSON() {
        #expect(throws: AISSProjectReaderError.invalidJSON) {
            _ = try AISSProjectReader.read(data: Data("{".utf8))
        }
        #expect(throws: AISSProjectReaderError.rootIsNotObject) {
            _ = try AISSProjectReader.read(data: Data("[]".utf8))
        }
    }

    // MARK: - KPD-154 #5 per-instance lineage decode migration

    private func lineageClip(displayName: String, sourcePath: String) -> AISSProjectMappedClip {
        AISSProjectMappedClip(
            id: "clip_\(displayName)",
            order: 0,
            kind: .video,
            sourceURL: URL(fileURLWithPath: sourcePath),
            displayName: displayName,
            timelineStartFrame: 0,
            timelineEndFrame: 90,
            timelineStart: 0,
            timelineEnd: 3,
            sourceFrameCount: 90,
            sourceDuration: 3,
            sourceMediaFrameCount: 300,
            fps: 30,
            sourceSize: nil
        )
    }

    /// Re-encode a clip but strip the `sourceInstanceID` key to model a
    /// pre-KPD-154 saved project (autosave backups Codable-encode this type
    /// directly). Encoding a real clip keeps `sourceURL`/`sourceSize` in exactly
    /// the shape the decoder expects.
    private func legacyEncodedClipData(_ clip: AISSProjectMappedClip) throws -> Data {
        let data = try JSONEncoder().encode(clip)
        var object = (try JSONSerialization.jsonObject(with: data) as? [String: Any]) ?? [:]
        object.removeValue(forKey: "sourceInstanceID")
        return try JSONSerialization.data(withJSONObject: object)
    }

    @Test func legacyMappedClipDecodeFallsBackToSharedLineageForSameFile() throws {
        let decoder = JSONDecoder()
        let decodedA = try decoder.decode(
            AISSProjectMappedClip.self,
            from: legacyEncodedClipData(lineageClip(displayName: "same.mov", sourcePath: "/tmp/same.mov"))
        )
        let decodedB = try decoder.decode(
            AISSProjectMappedClip.self,
            from: legacyEncodedClipData(lineageClip(displayName: "same.mov", sourcePath: "/tmp/same.mov"))
        )
        let decodedOther = try decoder.decode(
            AISSProjectMappedClip.self,
            from: legacyEncodedClipData(lineageClip(displayName: "other.mov", sourcePath: "/tmp/other.mov"))
        )

        // Old project: same-file clips collapse to one shared lineage (pre-change
        // cross-placement preserved); different files stay independent.
        #expect(decodedA.sourceInstanceID == decodedB.sourceInstanceID)
        #expect(decodedA.sourceInstanceID != decodedOther.sourceInstanceID)
        // The fallback is exactly the documented deterministic identity function.
        #expect(decodedA.sourceInstanceID == AISSProjectMappedClip.legacySourceInstanceID(
            kind: .video,
            timelineTrackID: "video_track_0",
            timelineTrackType: "video",
            timelineTrackOrder: 0,
            sourceURL: URL(fileURLWithPath: "/tmp/same.mov"),
            displayName: "same.mov",
            sourceMediaFrameCount: 300,
            fps: 30
        ))
    }

    @Test func mappedClipEncodeDecodePreservesMintedInstanceToken() throws {
        let minted = AISSProjectMappedClip(
            id: "clip_minted",
            order: 0,
            kind: .video,
            sourceURL: URL(fileURLWithPath: "/tmp/minted.mov"),
            displayName: "minted.mov",
            timelineStartFrame: 0,
            timelineEndFrame: 90,
            timelineStart: 0,
            timelineEnd: 3,
            sourceFrameCount: 90,
            sourceDuration: 3,
            fps: 30,
            sourceSize: nil,
            sourceInstanceID: "minted-token"
        )
        let restored = try JSONDecoder().decode(
            AISSProjectMappedClip.self,
            from: JSONEncoder().encode(minted)
        )
        // A new project round-trips its real minted token (not the fallback).
        #expect(restored.sourceInstanceID == "minted-token")
        #expect(restored == minted)
    }
}

private let externalProjectJSON = """
{
  "app": "AI Subtitle Studio",
  "version": "04.00.15",
  "phase": "PHASE2",
  "project_name": "Desktop Sample",
  "storage_schema": "ai_subtitle_studio.project.v5",
  "mode": "single",
  "video": {
    "schema": "ai_subtitle_studio.project.video_header.v1",
    "primary_path": "/Users/example/Movies/Desktop Sample.mp4",
    "media_kind": "video",
    "duration_sec": 60.0,
    "primary_fps": 29.97,
    "frame_duration": 0.0333667,
    "total_frames": 1798,
    "width": 1920,
    "height": 1080,
    "resolution": "1920x1080",
    "clip_count": 1
  },
  "timeline": {
    "total_duration": 60.0,
    "timebase": {
      "unit": "frame",
      "primary_fps": 29.97,
      "total_frames": 1798
    },
    "tracks": [
      {
        "id": "video_track_0",
        "type": "video",
        "clips": [
          {
            "id": "clip_0001",
            "type": "video",
            "source_path": "/Users/example/Movies/Desktop Sample.mp4",
            "timeline_start": 0,
            "timeline_end": 60,
            "timeline_start_frame": 0,
            "timeline_end_frame": 1798,
            "source_duration": 60,
            "fps": 29.97,
            "width": 1920,
            "height": 1080,
            "source_frame_count": 1798
          }
        ]
      }
    ]
  },
  "analysis": {
    "cut_boundary_schema": "cut_boundary.v1",
    "cut_boundaries": [
      {
        "timeline_frame": 300,
        "timeline_sec": 10.010,
        "fps": 29.97,
        "source": "roughcut_sidecar",
        "detector": "desktop_sidecar"
      },
      {
        "frame": 900,
        "time": 30.030,
        "fps": 29.97,
        "source": "roughcut_sidecar",
        "detector": "desktop_sidecar"
      }
    ],
    "cut_boundary_provisional_schema": "cut_boundary.provisional.v1",
    "cut_boundary_provisional_boundaries": [
      {
        "timeline_sec": 15.015,
        "fps": 29.97,
        "source": "opencv-gray-pyramid60",
        "detector": "pioneer"
      }
    ]
  },
  "subtitles": {
    "srt_path": "Desktop Sample.assets/subtitles/final.srt",
    "storage": "external_srt",
    "segment_count": 3,
    "segment_signature": "final-signature",
    "external_tracks": {
      "final": {
        "key": "final",
        "path": "Desktop Sample.assets/subtitles/final.srt",
        "format": "srt",
        "source": "FINAL",
        "segment_count": 3,
        "signature": "final-signature"
      }
    }
  },
  "asset_storage": {
    "schema": "ai_subtitle_studio.project.text_assets.v1",
    "mode": "external_srt",
    "base_dir": "Desktop Sample.assets",
    "timebase": {
      "unit": "frame",
      "primary_fps": 29.97
    },
    "tracks": {
      "final": {
        "key": "final",
        "path": "Desktop Sample.assets/subtitles/final.srt",
        "format": "srt",
        "source": "FINAL",
        "segment_count": 3,
        "signature": "final-signature"
      },
      "stt_stt1": {
        "key": "stt_stt1",
        "path": "Desktop Sample.assets/subtitles/stt1.srt",
        "format": "srt",
        "source": "STT1",
        "segment_count": 4,
        "signature": "stt1-signature"
      },
      "stt_stt2": {
        "key": "stt_stt2",
        "path": "Desktop Sample.assets/subtitles/stt2.srt",
        "format": "srt",
        "source": "STT2",
        "segment_count": 5,
        "signature": "stt2-signature"
      }
    }
  },
  "editor_state": {
    "schema": "ai_subtitle_studio.editor_state.v2",
    "mode": "single",
    "media_files": ["/Users/example/Movies/Desktop Sample.mp4"],
    "subtitles": {
      "storage": "external_srt",
      "srt_path": "Desktop Sample.assets/subtitles/final.srt",
      "segment_count": 3
    },
    "stt": {
      "external_tracks": {
        "STT1": {
          "key": "stt_stt1",
          "path": "Desktop Sample.assets/subtitles/stt1.srt",
          "format": "srt",
          "source": "STT1",
          "segment_count": 4,
          "signature": "stt1-signature"
        },
        "STT2": {
          "key": "stt_stt2",
          "path": "Desktop Sample.assets/subtitles/stt2.srt",
          "format": "srt",
          "source": "STT2",
          "segment_count": 5,
          "signature": "stt2-signature"
        }
      }
    },
    "workspace": {
      "last_playhead": 12.5
    }
  }
}
"""

private let photoLibraryProjectJSON = """
{
  "app": "AI Subtitle Studio",
  "version": "04.00.15",
  "project_name": "Photo Library Project",
  "video": {
    "primary_path": "ph://C44AF739-127D-572D-AD83-417C7E879045/L0/001",
    "media_kind": "video",
    "duration_sec": 10,
    "primary_fps": 30,
    "total_frames": 300,
    "width": 1920,
    "height": 1080
  },
  "timeline": {
    "total_duration": 10,
    "timebase": {
      "primary_fps": 30,
      "total_frames": 300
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

private let explicitPhotoLibraryProjectJSON = """
{
  "app": "AI Subtitle Studio",
  "version": "04.00.15",
  "project_name": "Explicit Photo Library Project",
  "video": {
    "media_source": "photo_library",
    "photo_library_identifier": "photos-explicit-id/L0/001",
    "display_name": "Album Clip.mov",
    "media_kind": "video",
    "duration_sec": 10,
    "primary_fps": 30,
    "total_frames": 300,
    "width": 1920,
    "height": 1080
  },
  "timeline": {
    "total_duration": 10,
    "timebase": {
      "primary_fps": 30,
      "total_frames": 300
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

private let inlineProjectJSON = """
{
  "app": "AI Subtitle Studio",
  "version": "04.00.14",
  "phase": "PHASE2",
  "project_name": "Inline Canvas",
  "mode": "single",
  "video": {
    "duration_sec": 30,
    "primary_fps": 30,
    "total_frames": 900
  },
  "timeline": {
    "total_duration": 30,
    "timebase": {
      "primary_fps": 30,
      "total_frames": 900
    },
    "tracks": []
  },
  "subtitles": {
    "srt_path": "Inline Canvas.srt",
    "storage": "editor_state.rendering.subtitle_canvas",
    "segment_count": 2
  },
  "editor_state": {
    "subtitles": {
      "storage": "vector_canvas",
      "srt_path": "Inline Canvas.srt",
      "segment_count": 2
    }
  }
}
"""
