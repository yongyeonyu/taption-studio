import Foundation
import Testing
@testable import Taption

/// `REVPKG1104`: the package carries only what the owner chose, no project text
/// can become markup, the page never reaches the network, and every timecode is
/// derived from frames at the project's FPS.
struct ReviewPackageBuilderTests {
    static let fps = 30_000.0 / 1_001.0
    static let projectID = UUID(uuidString: "11111111-2222-3333-4444-555555555555")!
    static let hostile = "</script><script>alert(1)</script><img src=x onerror=alert(2)>&amp;\u{2028}done"
    static let secret = "Confidential line nobody outside should read"

    static func segment(_ id: UUID, frames: ClosedRange<Int>, text: String, speaker: String? = nil, index: Int) -> SubtitleSegment {
        SubtitleSegment(
            id: id, index: index,
            start: FrameClockSync.time(for: frames.lowerBound, fps: fps),
            end: FrameClockSync.time(for: frames.upperBound, fps: fps),
            text: text, speaker: speaker
        )
    }

    static func source(media: [ReviewPackageMediaFile] = []) -> (ReviewPackageSource, [UUID]) {
        let ids = [UUID(), UUID(), UUID()]
        let segments = [
            segment(ids[0], frames: 10...50, text: secret, speaker: "Speaker 1", index: 1),
            segment(ids[1], frames: 60...90, text: hostile, index: 2),
            SubtitleSegment(id: ids[2], index: 3, start: 3.2, end: 3.9, text: "", isGap: true)
        ]
        let findings: [UUID: [SubtitleLintFinding]] = [
            ids[0]: [SubtitleLintFinding(kind: .possibleMisspelling, observed: 1, limit: 0, detail: "Confidential")]
        ]
        return (ReviewPackageSource(
            projectID: projectID, projectName: "My <Project> & \"Co\"", fps: fps,
            segments: segments, findings: findings, media: media
        ), ids)
    }

    static let fixedPackage = UUID(uuidString: "aaaaaaaa-bbbb-cccc-dddd-eeeeeeeeeeee")!
    static let fixedNow = Date(timeIntervalSince1970: 1_762_300_000)

    // MARK: Contents

    @Test func packageWithoutCaptionsCarriesNoCaptionTextSpeakerOrDetail() {
        let (source, ids) = Self.source()
        let document = ReviewPackageBuilder.makeDocument(
            source: source, options: ReviewPackageOptions(), copy: ReviewPackageCopy(),
            packageID: Self.fixedPackage, now: Self.fixedNow
        )
        let bytes = Data(document.html.utf8)
        #expect(bytes.range(of: Data(Self.secret.utf8)) == nil)
        #expect(bytes.range(of: Data("Speaker 1".utf8)) == nil)
        #expect(bytes.range(of: Data("Confidential".utf8)) == nil)
        #expect(bytes.range(of: Data("alert(1)".utf8)) == nil)
        #expect(document.cues.count == 2, "the gap row is not a cue")
        #expect(document.cues.map(\.segmentID) == [ids[0], ids[1]])
        #expect(document.cues.allSatisfy { $0.text == nil && $0.speaker == nil })
        #expect(document.cues[0].findings.count == 1)
        #expect(document.cues[0].findings[0].detail == nil)
        #expect(document.cues[0].findings[0].kind == "possibleMisspelling")
        #expect(document.mediaFileNames.isEmpty)
        #expect(!document.html.contains("media-src"))
    }

    @Test func packageWithCaptionsCarriesEscapedTextAndDetails() throws {
        let (source, _) = Self.source()
        let document = ReviewPackageBuilder.makeDocument(
            source: source, options: ReviewPackageOptions(includesCaptions: true), copy: ReviewPackageCopy(),
            packageID: Self.fixedPackage, now: Self.fixedNow
        )
        let html = document.html
        #expect(document.cues[0].text == Self.secret)
        #expect(document.cues[0].speaker == "Speaker 1")
        #expect(document.cues[0].findings[0].detail != nil)
        // The hostile subtitle survives only as escaped JSON inside the data block.
        #expect(!html.contains("<script>alert(1)</script>"))
        #expect(!html.contains("<img"))
        #expect(html.components(separatedBy: "</script>").count - 1 == 2, "data block and page script only")
        #expect(html.components(separatedBy: "<script").count - 1 == 2)
        #expect(html.contains("\\u003c/script\\u003e"))
        #expect(!html.contains("\u{2028}"))
        #expect(html.contains("<title>My &lt;Project&gt; &amp; &quot;Co&quot; · Review</title>"))
        // Round trip of the embedded data: the text is intact after JSON decoding.
        let start = try #require(html.range(of: "<script type=\"application/json\" id=\"finalier-review-data\">"))
        let end = try #require(html.range(of: "</script>", range: start.upperBound..<html.endIndex))
        let json = String(html[start.upperBound..<end.lowerBound])
        let object = try JSONSerialization.jsonObject(with: Data(json.utf8)) as? [String: Any]
        let cues = try #require(object?["cues"] as? [[String: Any]])
        #expect(cues[1]["text"] as? String == Self.hostile)
        #expect(object?["project_id"] as? String == Self.projectID.uuidString)
    }

    @Test func pageHasStrictCSPMatchingItsOwnScriptAndNoRemoteURL() throws {
        let (source, _) = Self.source()
        let html = ReviewPackageBuilder.makeDocument(
            source: source, options: ReviewPackageOptions(includesCaptions: true), copy: ReviewPackageCopy(),
            packageID: Self.fixedPackage, now: Self.fixedNow
        ).html
        #expect(html.contains("<meta http-equiv=\"Content-Security-Policy\" content=\"default-src 'none'; script-src "))
        #expect(html.contains("script-src \(ReviewPackageBuilder.cspHash(ReviewPackageBuilder.script));"))
        #expect(html.contains("style-src \(ReviewPackageBuilder.cspHash(ReviewPackageBuilder.style));"))
        #expect(!html.lowercased().contains("http://"))
        #expect(!html.lowercased().contains("https://"))
        #expect(!html.contains("innerHTML"))
        #expect(!html.contains("<link"))
        // The script between the tags is byte-identical to the hashed constant.
        let open = try #require(html.range(of: "<script>"))
        let close = try #require(html.range(of: "</script>", range: open.upperBound..<html.endIndex))
        #expect(String(html[open.upperBound..<close.lowerBound]) == ReviewPackageBuilder.script)
    }

    @Test func deterministicForFixedPackageIDAndClock() {
        let (source, _) = Self.source()
        let a = ReviewPackageBuilder.makeDocument(
            source: source, options: ReviewPackageOptions(includesCaptions: true), copy: ReviewPackageCopy(),
            packageID: Self.fixedPackage, now: Self.fixedNow
        )
        let b = ReviewPackageBuilder.makeDocument(
            source: source, options: ReviewPackageOptions(includesCaptions: true), copy: ReviewPackageCopy(),
            packageID: Self.fixedPackage, now: Self.fixedNow
        )
        #expect(a == b)
    }

    // MARK: Frames and timecodes

    @Test func timecodesComeFromFramesAt2997() {
        let (source, _) = Self.source()
        let cues = ReviewPackageBuilder.makeCues(source: source, options: ReviewPackageOptions(), copy: ReviewPackageCopy())
        #expect(cues[0].startFrame == 10)
        #expect(cues[0].endFrame == 50)
        #expect(cues[1].startFrame == 60)
        #expect(cues[1].endFrame == 90)
        // 30 frames at 30000/1001 is exactly 1.001 s; a float-seconds path would
        // print 00:00:01,000 for a 30 fps assumption.
        #expect(ReviewPackageIdentity.timecode(frame: 30, fps: Self.fps) == "00:00:01,001")
        #expect(ReviewPackageIdentity.timecode(frame: 0, fps: Self.fps) == "00:00:00,000")
        #expect(cues[0].startTimecode == SRTFormatter.timestampString(for: FrameClockSync.time(for: 10, fps: Self.fps)))
        #expect(cues[1].endTimecode == "00:00:03,003")
        // Frames equal the persisted record mapping.
        let records = FinalierTimelineRecordBuilder.subtitleRecords(from: source.segments, fps: Self.fps)
        #expect(records[0].startFrame == cues[0].startFrame && records[0].endFrame == cues[0].endFrame)
        #expect(records[1].startFrame == cues[1].startFrame && records[1].endFrame == cues[1].endFrame)
    }

    @Test func textHashIsSaltedPerSegmentAndProject() {
        let a = UUID(), b = UUID()
        let h1 = ReviewPackageIdentity.textHash(projectID: Self.projectID, segmentID: a, text: "same")
        let h2 = ReviewPackageIdentity.textHash(projectID: Self.projectID, segmentID: b, text: "same")
        let h3 = ReviewPackageIdentity.textHash(projectID: UUID(), segmentID: a, text: "same")
        #expect(h1 != h2 && h1 != h3)
        #expect(h1.count == 64 && ReviewCommentCodec.isHexDigest(h1))
        #expect(h1 == ReviewPackageIdentity.textHash(projectID: Self.projectID, segmentID: a, text: "same"))
    }

    // MARK: Writing

    @Test func htmlOnlyPackageNeverTouchesMediaAndIsRemovable() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("review-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: directory) }
        let ghost = ReviewPackageMediaFile(fileName: "missing.mov", url: directory.appendingPathComponent("nope.mov"), byteSize: 1)
        let (source, _) = Self.source(media: [ghost])
        let document = ReviewPackageBuilder.makeDocument(source: source, options: ReviewPackageOptions(), copy: ReviewPackageCopy())
        let url = try ReviewPackageBuilder.write(document, media: [ghost], options: ReviewPackageOptions(), to: directory)
        #expect(url.pathExtension == "html")
        #expect(url.lastPathComponent == "My Project  Co-review.html")
        #expect(try Data(contentsOf: url) == Data(document.html.utf8))
    }

    @Test func mediaPackageIsAZipWithIndexAndCopiedFiles() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("review-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let mediaA = directory.appendingPathComponent("a clip.mov")
        // Two different files whose recorded names collide (case-insensitively).
        let mediaB = directory.appendingPathComponent("second.mov")
        try Data(repeating: 1, count: 2048).write(to: mediaA)
        try Data(repeating: 2, count: 1024).write(to: mediaB)
        let files = [
            ReviewPackageMediaFile(fileName: "a clip.mov", url: mediaA, byteSize: 2048),
            ReviewPackageMediaFile(fileName: "A clip.mov", url: mediaB, byteSize: 1024)
        ]
        let (source, _) = Self.source(media: files)
        let options = ReviewPackageOptions(includesCaptions: false, includesMedia: true)
        let document = ReviewPackageBuilder.makeDocument(source: source, options: options, copy: ReviewPackageCopy())
        #expect(document.mediaFileNames == ["a_clip.mov", "A_clip-2.mov"])
        #expect(document.html.contains("media-src 'self' file: blob:"))
        let url = try ReviewPackageBuilder.write(document, media: files, options: options, to: directory.appendingPathComponent("out"))
        #expect(url.pathExtension == "zip")
        let bytes = try Data(contentsOf: url)
        #expect(bytes.count > 3072)
        #expect(bytes.prefix(2) == Data([0x50, 0x4B]), "zip signature")
        #expect(!FileManager.default.fileExists(atPath: directory.appendingPathComponent("out").appendingPathComponent(document.fileStem).path),
                "the staging folder is removed after zipping")
    }

    @Test func tooLittleFreeSpaceRefusesBeforeCopyingAnyMedia() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("review-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let original = directory.appendingPathComponent("clip.mov")
        try Data(repeating: 7, count: 2_048).write(to: original)
        let media = [ReviewPackageMediaFile(fileName: "clip.mov", url: original, byteSize: 2_048)]
        let needed = ReviewPackageBuilder.neededBytes(forMedia: media)
        #expect(needed == 2_048 * 3 + 100 * 1_024 * 1_024)
        let (source, _) = Self.source(media: media)
        let options = ReviewPackageOptions(includesCaptions: false, includesMedia: true)
        let document = ReviewPackageBuilder.makeDocument(source: source, options: options, copy: ReviewPackageCopy())
        let output = directory.appendingPathComponent("out", isDirectory: true)
        #expect(throws: ReviewPackageBuildError.insufficientSpace(neededBytes: needed)) {
            try ReviewPackageBuilder.write(document, media: media, options: options, to: output, availableBytes: { _ in needed - 1 })
        }
        #expect(!FileManager.default.fileExists(atPath: output.path))
        #expect(FileManager.default.fileExists(atPath: original.path))
        let zip = try ReviewPackageBuilder.write(document, media: media, options: options, to: output, availableBytes: { _ in needed })
        #expect(zip.pathExtension == "zip")
    }

    @Test func missingMediaFailsTheWholeExport() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("review-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: directory) }
        let ghost = ReviewPackageMediaFile(fileName: "gone.mov", url: directory.appendingPathComponent("gone.mov"), byteSize: 1)
        let (source, _) = Self.source(media: [ghost])
        let options = ReviewPackageOptions(includesCaptions: false, includesMedia: true)
        let document = ReviewPackageBuilder.makeDocument(source: source, options: options, copy: ReviewPackageCopy())
        #expect(throws: ReviewPackageBuildError.mediaUnreadable("gone.mov")) {
            try ReviewPackageBuilder.write(document, media: [ghost], options: options, to: directory)
        }
        let leftovers = (try? FileManager.default.contentsOfDirectory(atPath: directory.path)) ?? []
        #expect(leftovers.isEmpty)
    }
}
