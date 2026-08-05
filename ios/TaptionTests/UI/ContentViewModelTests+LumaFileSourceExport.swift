import Foundation
import Testing
@testable import Taption

/// Collects status-lane posts across notification hops.
final class StatusEventProbe: @unchecked Sendable {
    private let lock = NSLock()
    private var storage: [String] = []

    func append(_ message: String) {
        lock.lock()
        storage.append(message)
        lock.unlock()
    }

    var messages: [String] {
        lock.lock()
        defer { lock.unlock() }
        return storage
    }
}

/// LumaFusion package export driven from the view model with a file-imported
/// source: the whole request path, the shared export progress surface, and the
/// blocked cases that must report a message instead of failing silently.
extension ContentViewModelTests {
    private func makeLumaExportFixtureDirectory(_ stem: String) throws -> URL {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("\(stem)-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        return directory
    }

    @Test func lumaNewProjectExportsAFileImportedVideoIntoThePackage() async throws {
        let directory = try makeLumaExportFixtureDirectory("luma-file-import")
        defer { try? FileManager.default.removeItem(at: directory) }

        let videoURL = directory.appendingPathComponent("Imported From Files.mov")
        let mediaBytes = Data((0..<9216).map { UInt8($0 % 251) })
        try mediaBytes.write(to: videoURL)

        let recorder = AutomationEventRecorder()
        let model = ContentViewModel(
            previewMode: true,
            automationLogger: { event, fields in
                recorder.append(event, fields: fields)
            }
        )
        model.selectedVideoURL = videoURL
        model.subtitles = [
            SubtitleSegment(index: 1, start: 0, end: 1, text: "From Files"),
            SubtitleSegment(index: 2, start: 1.5, end: 2.5, text: "Second cue")
        ]

        model.requestLumaExport(action: .newProject)
        await waitForViewModelTasks(until: { model.lumaPreparedPrimaryURL != nil })

        let packageURL = try #require(model.lumaPreparedPrimaryURL)
        #expect(model.statusMessage == AppUIStrings.lumaProjectReadyMessage)
        #expect(model.isLumaExportPickerPresented == true)
        #expect(model.isSubtitleVideoExportInProgress == false)
        #expect(model.subtitleVideoExportOperation == nil)

        let packageData = try Data(contentsOf: packageURL)
        let entries = try lumaStoreZipEntries(in: packageData)
        // The Files-imported media travels inside the package byte for byte, and
        // the archive's clip references that exact packaged name.
        #expect(entries["Imported From Files.mov"] == mediaBytes)
        let archiveData = try #require(entries["Imported From Files.lfarchive"])
        let archive = try #require(
            JSONSerialization.jsonObject(with: archiveData) as? [String: Any]
        )
        #expect(
            lumaVideoClipAssetURLs(in: archive)
                == ["file://~DOC~/UserMedia/Finder/Imported%20From%20Files.mov"]
        )

        let prepared = recorder.events.filter { $0.0 == "luma_project_prepared" }
        #expect(prepared.count == 1)
        #expect(prepared.first?.1["status"] == .string("ok"))
        #expect(prepared.first?.1["media_source_count"] == .int(1))

        model.handleLumaExportPickerCompletion(.success([packageURL]))
    }

    @Test func lumaNewProjectReportsAnUnreadableFileSourceInsteadOfFailingSilently() async throws {
        let directory = try makeLumaExportFixtureDirectory("luma-unreadable")
        let videoURL = directory.appendingPathComponent("Locked Source.mov")
        try Data((0..<4096).map { UInt8($0 % 251) }).write(to: videoURL)
        try FileManager.default.setAttributes(
            [.posixPermissions: 0o000],
            ofItemAtPath: videoURL.path
        )
        defer {
            try? FileManager.default.setAttributes(
                [.posixPermissions: 0o644],
                ofItemAtPath: videoURL.path
            )
            try? FileManager.default.removeItem(at: directory)
        }

        let recorder = AutomationEventRecorder()
        let model = ContentViewModel(
            previewMode: true,
            automationLogger: { event, fields in
                recorder.append(event, fields: fields)
            }
        )
        model.selectedVideoURL = videoURL
        model.subtitles = [SubtitleSegment(index: 1, start: 0, end: 1, text: "Blocked")]

        model.requestLumaExport(action: .newProject)
        await waitForViewModelTasks()

        #expect(
            model.statusMessage
                == AppUIStrings.lumaProjectSourceUnreadableMessage("Locked Source.mov")
        )
        #expect(model.lumaPreparedPrimaryURL == nil)
        #expect(model.isSubtitleVideoExportInProgress == false)
        let prepared = recorder.events.filter { $0.0 == "luma_project_prepared" }
        #expect(prepared.first?.1["status"] == .string("validation_failed"))
        #expect(prepared.first?.1["reason"] == .string("source_unreadable"))
    }

    /// Device evidence (build 39, session A6B68EB8): three identical
    /// `photos_media_reference` refusals for a multi-clip project whose clips
    /// came from Files. The timeline's own file clips must carry the export.
    @Test func lumaNewProjectExportsAMultiClipFilesTimelineWithAPhotosBackedSelection() async throws {
        let directory = try makeLumaExportFixtureDirectory("luma-multiclip-files")
        defer { try? FileManager.default.removeItem(at: directory) }

        let firstURL = directory.appendingPathComponent("take-1.mov")
        let secondURL = directory.appendingPathComponent("take-2.mov")
        let firstBytes = Data((0..<4096).map { UInt8($0 % 251) })
        let secondBytes = Data((0..<5120).map { UInt8(($0 + 7) % 251) })
        try firstBytes.write(to: firstURL)
        try secondBytes.write(to: secondURL)

        let recorder = AutomationEventRecorder()
        let model = ContentViewModel(
            previewMode: true,
            automationLogger: { event, fields in
                recorder.append(event, fields: fields)
            }
        )
        // The project-open path leaves exactly this state whenever the stored
        // primary path no longer resolves or any clip ever came from Photos.
        model.selectedVideoURL = nil
        model.selectedPhotoLibraryVideoIdentifier = "ABCD-1234/L0/001"
        model.nleTimelineClips = [
            makeNLESaveClip(
                id: "clip_1",
                order: 0,
                sourcePath: firstURL.path,
                startFrame: 0,
                endFrame: 60,
                sourceStartFrame: 0,
                sourceEndFrame: 60,
                sourceMediaFrameCount: 120
            ),
            makeNLESaveClip(
                id: "clip_2",
                order: 1,
                sourcePath: secondURL.path,
                startFrame: 60,
                endFrame: 120,
                sourceStartFrame: 0,
                sourceEndFrame: 60,
                sourceMediaFrameCount: 120
            )
        ]
        model.subtitles = [SubtitleSegment(index: 1, start: 0, end: 1, text: "Multi clip")]

        model.requestLumaExport(action: .newProject)
        await waitForViewModelTasks(until: { model.lumaPreparedPrimaryURL != nil })

        let packageURL = try #require(model.lumaPreparedPrimaryURL)
        #expect(model.statusMessage == AppUIStrings.lumaProjectReadyMessage)

        let entries = try lumaStoreZipEntries(in: Data(contentsOf: packageURL))
        #expect(entries["take-1.mov"] == firstBytes)
        #expect(entries["take-2.mov"] == secondBytes)

        let prepared = recorder.events.filter { $0.0 == "luma_project_prepared" }
        #expect(prepared.first?.1["status"] == .string("ok"))
        #expect(prepared.first?.1["media_source_count"] == .int(2))
        #expect(prepared.first?.1["clip_origins"] == .string("clip_1=file,clip_2=file"))

        model.handleLumaExportPickerCompletion(.success([packageURL]))
    }

    @Test func lumaNewProjectNamesThePhotosClipThatBlocksAMixedTimeline() async throws {
        let directory = try makeLumaExportFixtureDirectory("luma-mixed-timeline")
        defer { try? FileManager.default.removeItem(at: directory) }
        let fileURL = directory.appendingPathComponent("take-1.mov")
        try Data((0..<2048).map { UInt8($0 % 251) }).write(to: fileURL)

        let recorder = AutomationEventRecorder()
        let model = ContentViewModel(
            previewMode: true,
            automationLogger: { event, fields in
                recorder.append(event, fields: fields)
            }
        )
        model.selectedVideoURL = fileURL
        model.nleTimelineClips = [
            makeNLESaveClip(
                id: "clip_1",
                order: 0,
                sourcePath: fileURL.path,
                startFrame: 0,
                endFrame: 60,
                sourceStartFrame: 0,
                sourceEndFrame: 60,
                sourceMediaFrameCount: 120
            ),
            makeNLEPhotoClip(
                id: "clip_2",
                order: 1,
                identifier: "ABCD-1234/L0/001",
                startFrame: 60,
                endFrame: 120
            )
        ]
        model.subtitles = [SubtitleSegment(index: 1, start: 0, end: 1, text: "Mixed")]

        model.requestLumaExport(action: .newProject)
        await waitForViewModelTasks()

        #expect(
            model.statusMessage == AppUIStrings.lumaProjectPhotosClipUnsupportedMessage("clip_2")
        )
        #expect(model.lumaPreparedPrimaryURL == nil)
        let prepared = recorder.events.filter { $0.0 == "luma_project_prepared" }
        #expect(prepared.first?.1["reason"] == .string("unpackageable_clip_photos"))
        #expect(prepared.first?.1["blocked_clip_id"] == .string("clip_2"))
        #expect(prepared.first?.1["clip_origins"] == .string("clip_1=file,clip_2=photos"))
    }

    /// "최초 오류 후 그 다음 진행 안됨": the status lane compares `statusMessage`
    /// by value, so a repeated identical refusal publishes no change. Every
    /// attempt must post the message on the notification lane as well.
    @Test func repeatedLumaRefusalsArePresentedOnEveryAttempt() async throws {
        let model = ContentViewModel(previewMode: true)
        model.selectedPhotoLibraryVideoIdentifier = "ABCD-1234/L0/001"
        model.subtitles = [SubtitleSegment(index: 1, start: 0, end: 1, text: "Photos")]

        let presented = StatusEventProbe()
        let token = NotificationCenter.default.addObserver(
            forName: .taptionEditorStatusEvent,
            object: nil,
            queue: .main
        ) { notification in
            guard let message = notification
                .userInfo?[EditorStatusEventCenter.messageKey] as? String else {
                return
            }
            presented.append(message)
        }
        defer { NotificationCenter.default.removeObserver(token) }

        for _ in 0..<3 {
            model.requestLumaExport(action: .newProject)
            await waitForViewModelTasks()
        }

        #expect(
            presented.messages == Array(
                repeating: AppUIStrings.lumaProjectPhotosUnsupportedMessage,
                count: 3
            )
        )
    }

    @Test func lumaNewProjectStillReportsThePhotosOnlySelection() async throws {
        let recorder = AutomationEventRecorder()
        let model = ContentViewModel(
            previewMode: true,
            automationLogger: { event, fields in
                recorder.append(event, fields: fields)
            }
        )
        model.selectedPhotoLibraryVideoIdentifier = "ABCD-1234/L0/001"
        model.subtitles = [SubtitleSegment(index: 1, start: 0, end: 1, text: "Photos")]

        model.requestLumaExport(action: .newProject)
        await waitForViewModelTasks()

        #expect(model.statusMessage == AppUIStrings.lumaProjectPhotosUnsupportedMessage)
        #expect(model.lumaPreparedPrimaryURL == nil)
        let prepared = recorder.events.filter { $0.0 == "luma_project_prepared" }
        #expect(prepared.first?.1["reason"] == .string("photos_media_reference"))
    }

    // MARK: - Store-zip reader (uncompressed entries only)

    private func lumaVideoClipAssetURLs(in archive: [String: Any]) -> [String] {
        guard let tracks = archive["tracks"] as? [[String: Any]],
              let videoTrack = tracks.first(where: {
                  ($0["trackID"] as? String)?.hasSuffix("/SpryTrack/p2") == true
              }),
              let clips = videoTrack["clips"] as? [[String: Any]] else {
            return []
        }
        return clips.compactMap { $0["assetURL"] as? String }
    }

    private func lumaStoreZipEntries(in data: Data) throws -> [String: Data] {
        enum ParseError: Error { case invalidArchive }
        func readUInt16(_ offset: Int) throws -> UInt16 {
            guard offset + 2 <= data.count else { throw ParseError.invalidArchive }
            return UInt16(data[offset]) | (UInt16(data[offset + 1]) << 8)
        }
        func readUInt32(_ offset: Int) throws -> UInt32 {
            guard offset + 4 <= data.count else { throw ParseError.invalidArchive }
            return UInt32(data[offset])
                | (UInt32(data[offset + 1]) << 8)
                | (UInt32(data[offset + 2]) << 16)
                | (UInt32(data[offset + 3]) << 24)
        }

        var entries: [String: Data] = [:]
        var offset = 0
        while offset + 4 <= data.count {
            let signature = try readUInt32(offset)
            if signature == 0x02014B50 || signature == 0x06054B50 { break }
            guard signature == 0x04034B50 else { throw ParseError.invalidArchive }
            let method = try readUInt16(offset + 8)
            let compressedSize = Int(try readUInt32(offset + 18))
            let nameLength = Int(try readUInt16(offset + 26))
            let extraLength = Int(try readUInt16(offset + 28))
            let nameStart = offset + 30
            let nameEnd = nameStart + nameLength
            let payloadStart = nameEnd + extraLength
            let payloadEnd = payloadStart + compressedSize
            guard method == 0, nameEnd <= data.count, payloadEnd <= data.count,
                  let name = String(data: data[nameStart..<nameEnd], encoding: .utf8) else {
                throw ParseError.invalidArchive
            }
            entries[name] = Data(data[payloadStart..<payloadEnd])
            offset = payloadEnd
        }
        return entries
    }
}
