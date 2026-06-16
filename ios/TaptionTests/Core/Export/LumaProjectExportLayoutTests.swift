import CoreGraphics
import Foundation
import Testing
@testable import Taption

struct LumaProjectExportLayoutTests {
    private enum StoreZipParseError: Error {
        case invalidArchive
    }

    @Test func runtimeTitleSnapshotKeepsBackgroundPaddingInManualMode() async throws {
        let snapshot = LumaProjectExport.runtimeTitleLayoutSnapshot(
            text: "Taption",
            settings: SubtitleStyleSettings(),
            renderWidth: 720,
            renderHeight: 720
        )

        let leadingInset = snapshot.contentRect.minX - snapshot.backgroundRect.minX
        let trailingInset = snapshot.backgroundRect.maxX - snapshot.contentRect.maxX
        let topInset = snapshot.contentRect.minY - snapshot.backgroundRect.minY
        let bottomInset = snapshot.backgroundRect.maxY - snapshot.contentRect.maxY

        #expect(leadingInset >= 7)
        #expect(trailingInset >= 7)
        #expect(abs(leadingInset - trailingInset) <= 1)
        #expect(topInset >= 4)
        #expect(bottomInset >= 4)
    }

    @Test func runtimeTitleSnapshotDisablesTextAutoSizingAndKeepsVisibleRunBackgroundWhenEnabled() async throws {
        let settings = SubtitleStyleSettings(
            isBackgroundEnabled: true,
            backgroundColorHex: "#112233",
            backgroundOpacityPercent: 60
        )
        let snapshot = LumaProjectExport.runtimeTitleLayoutSnapshot(
            text: "Taption",
            settings: settings,
            renderWidth: 720,
            renderHeight: 720
        )

        #expect(snapshot.backgroundAutoSizeForText == false)
        #expect(snapshot.textRunBackgroundColor == "0.066667 0.133333 0.200000 0.600000")
    }

    @Test func runtimeTitleSnapshotUsesTransparentRunBackgroundWhenBackgroundDisabled() async throws {
        let snapshot = LumaProjectExport.runtimeTitleLayoutSnapshot(
            text: "Taption",
            settings: SubtitleStyleSettings(isBackgroundEnabled: false),
            renderWidth: 720,
            renderHeight: 720
        )

        #expect(snapshot.textRunBackgroundColor == "0.000000 0.000000 0.000000 0.000000")
    }

    @Test func newProjectPackageStreamsVideoIntoReadableStoreZip() async throws {
        let fileManager = FileManager.default
        let directory = fileManager.temporaryDirectory
            .appendingPathComponent("LumaProjectExportLayoutTests-\(UUID().uuidString)", isDirectory: true)
        try fileManager.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? fileManager.removeItem(at: directory) }

        let videoURL = directory.appendingPathComponent("fixture clip.mov")
        let videoData = Data((0..<8192).map { UInt8($0 % 251) })
        try videoData.write(to: videoURL)

        let video = FinalCutProjectExportVideo(
            fileURL: videoURL,
            displayName: "fixture clip.mov",
            duration: 2,
            fps: 30,
            width: 720,
            height: 1280
        )
        let subtitles = [
            SubtitleSegment(index: 1, start: 0, end: 1.4, text: "Hello Luma"),
            SubtitleSegment(index: 2, start: 1.5, end: 2, text: "Second line")
        ]

        let packageURLs = try LumaProjectExport.createNewProjectPackage(
            video: video,
            subtitles: subtitles,
            styleSettings: SubtitleStyleSettings(),
            outputDirectoryURL: directory
        )

        let packageURL = try #require(packageURLs.first)
        #expect(packageURL.pathExtension == "lfpackage")
        let entries = try Self.storeZipEntries(in: Data(contentsOf: packageURL))
        #expect(entries["fixture clip.mov"] == videoData)

        let archiveData = try #require(entries["fixture clip.lfarchive"])
        let archive = try #require(JSONSerialization.jsonObject(with: archiveData) as? [String: Any])
        #expect(archive["title"] as? String == "fixture clip")
    }

    @Test func storeZipCreatorPreservesZeroByteAndUnicodeEntries() throws {
        let fileManager = FileManager.default
        let directory = fileManager.temporaryDirectory
            .appendingPathComponent("LumaStoreZipWriterTests-\(UUID().uuidString)", isDirectory: true)
        try fileManager.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? fileManager.removeItem(at: directory) }

        let zeroByteURL = directory.appendingPathComponent("빈 파일.txt")
        try Data().write(to: zeroByteURL)
        let payload = Data("hello zip".utf8)
        let zipURL = directory.appendingPathComponent("unicode entries.zip")

        let entries = [
            try LumaStoreZipEntry(name: "폴더/빈 파일.txt", fileURL: zeroByteURL),
            try LumaStoreZipEntry(name: "emoji-🎬.txt", data: payload)
        ]
        try LumaStoreZipCreator.writeZip(entries: entries, to: zipURL)

        let parsedEntries = try Self.storeZipEntries(in: Data(contentsOf: zipURL))
        #expect(parsedEntries["폴더/빈 파일.txt"] == Data())
        #expect(parsedEntries["emoji-🎬.txt"] == payload)
    }

    @Test func storeZipCreatorHonorsCancelledTaskBeforeWriting() async throws {
        let fileManager = FileManager.default
        let directory = fileManager.temporaryDirectory
            .appendingPathComponent("LumaStoreZipWriterCancellationTests-\(UUID().uuidString)", isDirectory: true)
        try fileManager.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? fileManager.removeItem(at: directory) }

        let zipURL = directory.appendingPathComponent("cancelled.zip")
        let entries = [
            try LumaStoreZipEntry(name: "caption.txt", data: Data("cancel me".utf8))
        ]
        let task = Task {
            while !Task.isCancelled {
                await Task.yield()
            }
            try LumaStoreZipCreator.writeZip(entries: entries, to: zipURL)
        }
        task.cancel()

        do {
            try await task.value
            #expect(Bool(false), "Cancelled writer should throw before creating the package.")
        } catch is CancellationError {
            #expect(fileManager.fileExists(atPath: zipURL.path) == false)
        } catch {
            #expect(Bool(false), "Expected CancellationError, got \(error).")
        }
    }

    private static func storeZipEntries(in data: Data) throws -> [String: Data] {
        var entries: [String: Data] = [:]
        var offset = 0
        while offset + 4 <= data.count {
            let signature = try readUInt32(data, at: offset)
            if signature == 0x02014B50 || signature == 0x06054B50 {
                break
            }
            guard signature == 0x04034B50 else {
                throw StoreZipParseError.invalidArchive
            }

            let method = try readUInt16(data, at: offset + 8)
            let compressedSize = Int(try readUInt32(data, at: offset + 18))
            let nameLength = Int(try readUInt16(data, at: offset + 26))
            let extraLength = Int(try readUInt16(data, at: offset + 28))
            let nameStart = offset + 30
            let nameEnd = nameStart + nameLength
            let payloadStart = nameEnd + extraLength
            let payloadEnd = payloadStart + compressedSize
            guard method == 0,
                  nameEnd <= data.count,
                  payloadEnd <= data.count,
                  let name = String(data: data[nameStart..<nameEnd], encoding: .utf8) else {
                throw StoreZipParseError.invalidArchive
            }
            entries[name] = Data(data[payloadStart..<payloadEnd])
            offset = payloadEnd
        }
        return entries
    }

    private static func readUInt16(_ data: Data, at offset: Int) throws -> UInt16 {
        guard offset + 2 <= data.count else {
            throw StoreZipParseError.invalidArchive
        }
        return UInt16(data[offset]) | (UInt16(data[offset + 1]) << 8)
    }

    private static func readUInt32(_ data: Data, at offset: Int) throws -> UInt32 {
        guard offset + 4 <= data.count else {
            throw StoreZipParseError.invalidArchive
        }
        return UInt32(data[offset])
            | (UInt32(data[offset + 1]) << 8)
            | (UInt32(data[offset + 2]) << 16)
            | (UInt32(data[offset + 3]) << 24)
    }
}
