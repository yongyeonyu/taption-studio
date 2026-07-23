import Foundation
import Testing
@testable import Taption

/// Multiclip (cut/trim) LumaFusion export. Mirrors the FCPXML multiclip spine:
/// one SpryClip per edit clip with its own timeline position, trimmed length,
/// and source in-point. The single-source cut/trim case (the app's primary
/// editing scope) packages the media once. Owner verifies the final open in
/// LumaFusion directly; these tests lock the emitted `.lfarchive` structure
/// device-free.
struct LumaProjectExportMulticlipTests {
    private enum ParseError: Error { case invalidArchive }

    private func video(fileURL: URL) -> FinalCutProjectExportVideo {
        FinalCutProjectExportVideo(
            fileURL: fileURL,
            displayName: "multiclip source.mov",
            duration: 20,
            fps: 30,
            width: 1920,
            height: 1080
        )
    }

    @Test func emitsOneVideoClipPerEditClipWithTrimAndSourceInPoint() throws {
        let fm = FileManager.default
        let dir = fm.temporaryDirectory
            .appendingPathComponent("LumaMulticlip-\(UUID().uuidString)", isDirectory: true)
        try fm.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: dir) }

        let videoURL = dir.appendingPathComponent("multiclip source.mov")
        try Data((0..<4096).map { UInt8($0 % 251) }).write(to: videoURL)

        // Clip A: timeline [0,5) over source [0,5). Clip B: timeline [5,10) over
        // source [12,17) — a cut that skips source [5,12).
        let clips = [
            FinalCutProjectExportClip(fileURL: videoURL, displayName: "A",
                                      timelineStart: 0, sourceStart: 0, duration: 5),
            FinalCutProjectExportClip(fileURL: videoURL, displayName: "B",
                                      timelineStart: 5, sourceStart: 12, duration: 5)
        ]
        let subtitles = [SubtitleSegment(index: 1, start: 1, end: 3, text: "cap")]

        let packageURLs = try LumaProjectExport.createNewProjectPackage(
            video: video(fileURL: videoURL),
            subtitles: subtitles,
            styleSettings: SubtitleStyleSettings(),
            outputDirectoryURL: dir,
            clips: clips
        )

        let packageURL = try #require(packageURLs.first)
        let entries = try storeZipEntries(in: Data(contentsOf: packageURL))
        // Same source packaged exactly once (one media file + one archive).
        #expect(entries["multiclip source.mov"] != nil)
        #expect(entries.keys.filter { $0.hasSuffix(".mov") }.count == 1)

        let archiveData = try #require(entries["multiclip source.lfarchive"])
        let archive = try #require(JSONSerialization.jsonObject(with: archiveData) as? [String: Any])

        let videoTrack = try #require(track(in: archive, trackIDSuffix: "/SpryTrack/p2"))
        let videoClips = try #require(videoTrack["clips"] as? [[String: Any]])
        #expect(videoClips.count == 2)

        // Clip A: timeline 0, length 5s (3000 @ 600), source in-point 0.
        #expect(timeValue(videoClips[0], "trackStart") == 0)
        #expect(timeValue(videoClips[0], "trackDuration") == 5 * 600)
        #expect(sourceRangeStart(videoClips[0]) == 0)

        // Clip B: timeline 5s (3000 @ 600), length 5s, source in-point 12s (7200 @ 600).
        #expect(timeValue(videoClips[1], "trackStart") == 5 * 600)
        #expect(timeValue(videoClips[1], "trackDuration") == 5 * 600)
        #expect(sourceRangeStart(videoClips[1]) == 12 * 600)

        // Distinct clip IDs; same-source clips share the SpryAsset id.
        #expect(clipID(videoClips[0]) != clipID(videoClips[1]))
        #expect(assetID(videoClips[0]) == assetID(videoClips[1]))

        // Project timeline duration = last clip end (10s → 6000 @ 600).
        #expect(timeValue(archive, "duration") == 10 * 600)

        // Subtitle overlay clip is numbered AFTER both video clips (p3), no
        // Core Data URI collision with the two video clips (p1, p2).
        let overlayTrack = try #require(track(in: archive, trackIDSuffix: "/SpryTrack/p3"))
        let overlayClips = try #require(overlayTrack["clips"] as? [[String: Any]])
        #expect(overlayClips.count == 1)
        #expect(clipID(overlayClips[0])?.hasSuffix("/SpryClip/p3") == true)
    }

    @Test func emptyClipsListKeepsSingleFullLengthClipParity() throws {
        let fm = FileManager.default
        let dir = fm.temporaryDirectory
            .appendingPathComponent("LumaSingleParity-\(UUID().uuidString)", isDirectory: true)
        try fm.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: dir) }

        let videoURL = dir.appendingPathComponent("single.mov")
        try Data((0..<2048).map { UInt8($0 % 251) }).write(to: videoURL)
        let subtitles = [SubtitleSegment(index: 1, start: 0, end: 2, text: "hi")]

        let packageURLs = try LumaProjectExport.createNewProjectPackage(
            video: video(fileURL: videoURL),
            subtitles: subtitles,
            styleSettings: SubtitleStyleSettings(),
            outputDirectoryURL: dir
            // no clips → single full-length clip
        )
        let packageURL = try #require(packageURLs.first)
        let entries = try storeZipEntries(in: Data(contentsOf: packageURL))
        let archiveData = try #require(entries["multiclip source.lfarchive"])
        let archive = try #require(JSONSerialization.jsonObject(with: archiveData) as? [String: Any])

        let videoTrack = try #require(track(in: archive, trackIDSuffix: "/SpryTrack/p2"))
        let videoClips = try #require(videoTrack["clips"] as? [[String: Any]])
        #expect(videoClips.count == 1)
        #expect(timeValue(videoClips[0], "trackStart") == 0)
        #expect(clipID(videoClips[0])?.hasSuffix("/SpryClip/p1") == true)
    }

    @Test func generatedPackageReopensWithMediaClipsAndRuntimeTitleSubtitles() throws {
        let fm = FileManager.default
        let dir = fm.temporaryDirectory
            .appendingPathComponent("LumaImportRoundTrip-\(UUID().uuidString)", isDirectory: true)
        try fm.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: dir) }

        let videoURL = dir.appendingPathComponent("roundtrip.mov")
        try Data((0..<4096).map { UInt8($0 % 251) }).write(to: videoURL)
        let clips = [
            FinalCutProjectExportClip(
                fileURL: videoURL,
                displayName: "First",
                timelineStart: 0,
                sourceStart: 1,
                duration: 2
            ),
            FinalCutProjectExportClip(
                fileURL: videoURL,
                displayName: "Second",
                timelineStart: 2,
                sourceStart: 6,
                duration: 3
            )
        ]
        let subtitles = [
            SubtitleSegment(index: 1, start: 0.5, end: 1.5, text: "Hello Luma"),
            SubtitleSegment(index: 2, start: 3, end: 4.5, text: "Second title")
        ]
        let packageURL = try #require(
            LumaProjectExport.createNewProjectPackage(
                video: video(fileURL: videoURL),
                subtitles: subtitles,
                styleSettings: SubtitleStyleSettings(),
                outputDirectoryURL: dir,
                clips: clips
            ).first
        )

        let reopened = try LumaFusionProjectImport.load(from: packageURL)

        #expect(reopened.clips.count == 2)
        #expect(reopened.clips.map(\.timelineStartFrame) == [0, 60])
        #expect(reopened.clips.map(\.sourceStartFrame) == [30, 180])
        #expect(reopened.clips.allSatisfy { clip in
            guard let sourceURL = clip.sourceURL else { return false }
            return fm.fileExists(atPath: sourceURL.path)
        })
        #expect(reopened.subtitles.map(\.text) == ["Hello Luma", "Second title"])
    }

    // MARK: - JSON navigation helpers

    private func track(in archive: [String: Any], trackIDSuffix: String) -> [String: Any]? {
        guard let tracks = archive["tracks"] as? [[String: Any]] else { return nil }
        return tracks.first { ($0["trackID"] as? String)?.hasSuffix(trackIDSuffix) == true }
    }

    private func timeValue(_ object: [String: Any], _ key: String) -> Int? {
        guard let time = object[key] as? [String: Any] else { return nil }
        return (time["value"] as? NSNumber)?.intValue
    }

    private func sourceRangeStart(_ clip: [String: Any]) -> Int? {
        guard let streams = clip["streams"] as? [[String: Any]],
              let first = streams.first,
              let sourceRange = first["sourceRange"] as? [String: Any],
              let start = sourceRange["start"] as? [String: Any] else { return nil }
        return (start["value"] as? NSNumber)?.intValue
    }

    private func clipID(_ clip: [String: Any]) -> String? { clip["clipID"] as? String }

    private func assetID(_ clip: [String: Any]) -> String? {
        (clip["attributes"] as? [String: Any])?["assetID"] as? String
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
