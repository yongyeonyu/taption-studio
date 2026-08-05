import Foundation
import Testing
@testable import Taption

/// Package-content assertions for a LumaFusion export whose media comes from a
/// file the user imported (Files), including a multi-source timeline and the
/// gates that used to surface raw Foundation errors.
struct LumaProjectExportFileSourcePackageTests {
    private enum ParseError: Error { case invalidArchive }

    private func makeDirectory(_ stem: String) throws -> URL {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("\(stem)-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    private func writeFixtureVideo(at url: URL, byteCount: Int = 6144) throws -> Data {
        let data = Data((0..<byteCount).map { UInt8($0 % 251) })
        try data.write(to: url)
        return data
    }

    private func video(fileURL: URL, displayName: String) -> FinalCutProjectExportVideo {
        FinalCutProjectExportVideo(
            fileURL: fileURL,
            displayName: displayName,
            duration: 12,
            fps: 30,
            width: 1920,
            height: 1080
        )
    }

    /// A Files-imported source lives outside the app container: the package must
    /// carry its bytes, and every clip must reference that packaged filename.
    @Test func fileImportedSourceTravelsInsideThePackageWithMatchingAssetURLs() throws {
        let importedDirectory = try makeDirectory("LumaFilesImport-source")
        let outputDirectory = try makeDirectory("LumaFilesImport-output")
        defer {
            try? FileManager.default.removeItem(at: importedDirectory)
            try? FileManager.default.removeItem(at: outputDirectory)
        }

        let importedURL = importedDirectory.appendingPathComponent("Files Trip.mov")
        let mediaBytes = try writeFixtureVideo(at: importedURL)
        let clips = [
            FinalCutProjectExportClip(
                fileURL: importedURL,
                displayName: "Files Trip",
                timelineStart: 0,
                sourceStart: 0,
                duration: 6
            )
        ]

        let reportedProgress = ProgressRecorder()
        let packageURL = try #require(
            LumaProjectExport.createNewProjectPackage(
                video: video(fileURL: importedURL, displayName: "Files Trip.mov"),
                subtitles: [SubtitleSegment(index: 1, start: 0, end: 2, text: "Imported")],
                styleSettings: SubtitleStyleSettings(),
                outputDirectoryURL: outputDirectory,
                clips: clips,
                mediaSources: [
                    LumaProjectExportMediaSource(
                        packagedFilename: "Files Trip.mov",
                        url: importedURL
                    )
                ],
                reportProgress: { progress in reportedProgress.append(progress) }
            ).first
        )
        let progressSamples = reportedProgress.samples

        let entries = try storeZipEntries(in: Data(contentsOf: packageURL))
        #expect(entries["Files Trip.mov"] == mediaBytes)

        let archiveData = try #require(entries["Files Trip.lfarchive"])
        let archive = try #require(JSONSerialization.jsonObject(with: archiveData) as? [String: Any])
        let assetURLs = videoClipAssetURLs(in: archive)
        #expect(assetURLs == ["file://~DOC~/UserMedia/Finder/Files%20Trip.mov"])
        #expect(progressSamples.last == 1)
    }

    /// Two different files that share a filename must not collapse onto one
    /// packaged entry, or the second clip would play the first file's media.
    @Test func multiSourceTimelineWithSameNamedFilesPackagesBothMediaFiles() throws {
        let firstDirectory = try makeDirectory("LumaMultiSource-a")
        let secondDirectory = try makeDirectory("LumaMultiSource-b")
        let outputDirectory = try makeDirectory("LumaMultiSource-output")
        defer {
            try? FileManager.default.removeItem(at: firstDirectory)
            try? FileManager.default.removeItem(at: secondDirectory)
            try? FileManager.default.removeItem(at: outputDirectory)
        }

        let firstURL = firstDirectory.appendingPathComponent("clip.mov")
        let secondURL = secondDirectory.appendingPathComponent("clip.mov")
        let firstBytes = try writeFixtureVideo(at: firstURL, byteCount: 4096)
        let secondBytes = try writeFixtureVideo(at: secondURL, byteCount: 5120)
        #expect(firstBytes != secondBytes)

        let clips = [
            FinalCutProjectExportClip(
                fileURL: firstURL,
                displayName: "A",
                timelineStart: 0,
                sourceStart: 0,
                duration: 3
            ),
            FinalCutProjectExportClip(
                fileURL: secondURL,
                displayName: "B",
                timelineStart: 3,
                sourceStart: 0,
                duration: 3
            )
        ]
        guard case .sources(let mediaSources) = LumaProjectExportSourcePolicy.resolve(
            primaryVideoURL: firstURL,
            photoLibraryVideoIdentifier: nil,
            clipSourceURLs: clips.map(\.fileURL)
        ) else {
            Issue.record("expected resolved sources")
            return
        }

        let packageURL = try #require(
            LumaProjectExport.createNewProjectPackage(
                video: video(fileURL: firstURL, displayName: "clip.mov"),
                subtitles: [SubtitleSegment(index: 1, start: 0, end: 2, text: "Multi")],
                styleSettings: SubtitleStyleSettings(),
                outputDirectoryURL: outputDirectory,
                clips: clips,
                mediaSources: mediaSources
            ).first
        )

        let entries = try storeZipEntries(in: Data(contentsOf: packageURL))
        #expect(entries["clip.mov"] == firstBytes)
        #expect(entries["clip-2.mov"] == secondBytes)

        let archiveData = try #require(entries["clip.lfarchive"])
        let archive = try #require(JSONSerialization.jsonObject(with: archiveData) as? [String: Any])
        #expect(
            videoClipAssetURLs(in: archive) == [
                "file://~DOC~/UserMedia/Finder/clip.mov",
                "file://~DOC~/UserMedia/Finder/clip-2.mov"
            ]
        )
    }

    /// A source the sandbox cannot open reports the localized "open it again"
    /// message instead of a raw POSIX permission string.
    @Test func unreadableSourceFailsWithTheLocalizedReopenMessage() throws {
        let sourceDirectory = try makeDirectory("LumaUnreadable-source")
        let outputDirectory = try makeDirectory("LumaUnreadable-output")
        defer {
            try? FileManager.default.setAttributes(
                [.posixPermissions: 0o644],
                ofItemAtPath: sourceDirectory.appendingPathComponent("locked.mov").path
            )
            try? FileManager.default.removeItem(at: sourceDirectory)
            try? FileManager.default.removeItem(at: outputDirectory)
        }

        let lockedURL = sourceDirectory.appendingPathComponent("locked.mov")
        _ = try writeFixtureVideo(at: lockedURL)
        try FileManager.default.setAttributes(
            [.posixPermissions: 0o000],
            ofItemAtPath: lockedURL.path
        )

        #expect(LumaProjectExportPreflight.readableByteCount(at: lockedURL) == nil)
        #expect(throws: LumaProjectExportError.sourceUnreadable("locked.mov")) {
            try LumaProjectExport.createNewProjectPackage(
                video: video(fileURL: lockedURL, displayName: "locked.mov"),
                subtitles: [SubtitleSegment(index: 1, start: 0, end: 1, text: "Blocked")],
                styleSettings: SubtitleStyleSettings(),
                outputDirectoryURL: outputDirectory
            )
        }
        #expect(
            LumaProjectExportError.sourceUnreadable("locked.mov").errorDescription
                == AppUIStrings.lumaProjectSourceUnreadableMessage("locked.mov")
        )
        // A failed write leaves no half-built package behind.
        let leftovers = try FileManager.default.contentsOfDirectory(
            at: outputDirectory,
            includingPropertiesForKeys: nil
        )
        #expect(leftovers.isEmpty)
    }

    @Test func photoLibraryClipInTheTimelineFailsWithItsOwnMessage() throws {
        let sourceDirectory = try makeDirectory("LumaPhotosClip-source")
        let outputDirectory = try makeDirectory("LumaPhotosClip-output")
        defer {
            try? FileManager.default.removeItem(at: sourceDirectory)
            try? FileManager.default.removeItem(at: outputDirectory)
        }
        let videoURL = sourceDirectory.appendingPathComponent("one.mov")
        _ = try writeFixtureVideo(at: videoURL)
        let clips = [
            FinalCutProjectExportClip(
                fileURL: videoURL,
                displayName: "A",
                timelineStart: 0,
                sourceStart: 0,
                duration: 2
            ),
            FinalCutProjectExportClip(
                fileURL: URL(string: "ph://ABCD-1234/L0/001"),
                displayName: "Photos",
                timelineStart: 2,
                sourceStart: 0,
                duration: 2
            )
        ]

        #expect(throws: LumaProjectExportError.photoLibraryClipUnsupported("clip_1")) {
            try LumaProjectExport.createNewProjectPackage(
                video: video(fileURL: videoURL, displayName: "one.mov"),
                subtitles: [SubtitleSegment(index: 1, start: 0, end: 1, text: "Mixed")],
                styleSettings: SubtitleStyleSettings(),
                outputDirectoryURL: outputDirectory,
                clips: clips
            )
        }
        #expect(
            LumaProjectExportError.photoLibraryClipUnsupported("clip_1").errorDescription
                == AppUIStrings.lumaProjectPhotosClipUnsupportedMessage("clip_1")
        )
        // The refusal names the offending clip, so a multi-clip project points
        // at the one clip to replace.
        #expect(
            AppUIStrings.lumaProjectPhotosClipUnsupportedMessage("clip_1").contains("clip_1")
        )
    }

    @Test func progressReachesOneAcrossTheChecksumAndPayloadPasses() throws {
        let sourceDirectory = try makeDirectory("LumaProgress-source")
        let outputDirectory = try makeDirectory("LumaProgress-output")
        defer {
            try? FileManager.default.removeItem(at: sourceDirectory)
            try? FileManager.default.removeItem(at: outputDirectory)
        }
        let videoURL = sourceDirectory.appendingPathComponent("progress.mov")
        _ = try writeFixtureVideo(at: videoURL, byteCount: 3 * 1024 * 1024)

        let recorder = ProgressRecorder()
        _ = try LumaProjectExport.createNewProjectPackage(
            video: video(fileURL: videoURL, displayName: "progress.mov"),
            subtitles: [SubtitleSegment(index: 1, start: 0, end: 1, text: "Progress")],
            styleSettings: SubtitleStyleSettings(),
            outputDirectoryURL: outputDirectory,
            reportProgress: { recorder.append($0) }
        )

        let samples = recorder.samples
        #expect(samples.count >= 3)
        #expect(samples == samples.sorted())
        #expect(samples.last == 1)
    }

    private final class ProgressRecorder: @unchecked Sendable {
        private let lock = NSLock()
        private var values: [Double] = []

        func append(_ value: Double) {
            lock.lock()
            values.append(value)
            lock.unlock()
        }

        var samples: [Double] {
            lock.lock()
            defer { lock.unlock() }
            return values
        }
    }

    // MARK: - Archive navigation

    private func videoClipAssetURLs(in archive: [String: Any]) -> [String] {
        guard let tracks = archive["tracks"] as? [[String: Any]],
              let videoTrack = tracks.first(where: {
                  ($0["trackID"] as? String)?.hasSuffix("/SpryTrack/p2") == true
              }),
              let clips = videoTrack["clips"] as? [[String: Any]] else {
            return []
        }
        return clips.compactMap { $0["assetURL"] as? String }
    }

    // MARK: - Store-zip reader (uncompressed entries only)

    private func storeZipEntries(in data: Data) throws -> [String: Data] {
        var entries: [String: Data] = [:]
        var offset = 0
        while offset + 4 <= data.count {
            let signature = try readUInt32(data, at: offset)
            if signature == 0x02014B50 || signature == 0x06054B50 { break }
            guard signature == 0x04034B50 else { throw ParseError.invalidArchive }
            let method = try readUInt16(data, at: offset + 8)
            let compressedSize = Int(try readUInt32(data, at: offset + 18))
            let nameLength = Int(try readUInt16(data, at: offset + 26))
            let extraLength = Int(try readUInt16(data, at: offset + 28))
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

    private func readUInt16(_ data: Data, at offset: Int) throws -> UInt16 {
        guard offset + 2 <= data.count else { throw ParseError.invalidArchive }
        return UInt16(data[offset]) | (UInt16(data[offset + 1]) << 8)
    }

    private func readUInt32(_ data: Data, at offset: Int) throws -> UInt32 {
        guard offset + 4 <= data.count else { throw ParseError.invalidArchive }
        return UInt32(data[offset])
            | (UInt32(data[offset + 1]) << 8)
            | (UInt32(data[offset + 2]) << 16)
            | (UInt32(data[offset + 3]) << 24)
    }
}
