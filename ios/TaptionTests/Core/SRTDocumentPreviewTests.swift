import Foundation
import Testing
import UniformTypeIdentifiers
@testable import Taption

struct SRTDocumentPreviewTests {
    private let sample = "1\r\n00:00:34,120 --> 00:00:37,450\r\n안녕하세요\r\n소설가 유모 씨입니다\r\n\r\n2\r\n00:00:38,000 --> 00:00:39,001\r\nNext line\r\n"

    @Test func koreanMultilineAndExactMillisecondsDecodeAcrossUnicodeEncodings() throws {
        let samples = try [Data(sample.utf8), Data([0xef, 0xbb, 0xbf]) + Data(sample.utf8),
            Data([0xff, 0xfe]) + #require(sample.data(using: .utf16LittleEndian)),
            Data([0xfe, 0xff]) + #require(sample.data(using: .utf16BigEndian))]
        for data in samples {
            let document = try SRTDocumentPreview.decode(data, filename: "한글.SRT")
            #expect(document.cues.count == 2)
            #expect(document.cues[0].text == "안녕하세요\n소설가 유모 씨입니다")
            #expect(document.cues[0].start == 34.120)
            #expect(document.cues[0].end == 37.450)
            #expect(document.cues[1].end == 39.001)
        }
    }

    @Test func invalidEncodingTimingAndOversizedFilesDoNotBecomePreview() throws {
        #expect(throws: SRTDocumentPreview.LoadError.unsupportedEncoding) { try SRTDocumentPreview.decode(Data([0xff]), filename: "bad.srt") }
        #expect(throws: SRTDocumentPreview.LoadError.invalidSubtitles) { try SRTDocumentPreview.decode(Data("just plain text".utf8), filename: "bad.srt") }
        #expect(throws: SRTDocumentPreview.LoadError.invalidSubtitles) { try SRTDocumentPreview.decode(Data("1\n00:00:37,000 --> 00:00:34,000\ninvalid".utf8), filename: "bad.srt") }
        #expect(throws: SRTDocumentPreview.LoadError.tooLarge) { try SRTDocumentPreview.decode(Data(repeating: 65, count: SRTDocumentPreview.maximumByteCount + 1), filename: "big.srt") }
        #expect(!SRTDocumentPreview.supports(URL(string: "https://example.com/subtitle.srt")!))
        #expect(!SRTDocumentPreview.supports(URL(fileURLWithPath: "/tmp/video.mov")))
    }

    @Test func coordinatedReadPreservesOriginalBytesAndMissingFileFails() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("SRTPreview-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let url = root.appendingPathComponent("caption.SRT")
        let data = Data(sample.utf8)
        try data.write(to: url)
        #expect(try SRTDocumentPreview.load(from: url).cues.count == 2)
        #expect(try Data(contentsOf: url) == data)
        #expect(throws: (any Error).self) { try SRTDocumentPreview.load(from: root.appendingPathComponent("missing.srt")) }
    }

    @Test func importedSubRipTypeIsRegisteredAsViewerWithoutClaimingOwnership() throws {
        let info = try #require(Bundle.main.infoDictionary)
        let documents = try #require(info["CFBundleDocumentTypes"] as? [[String: Any]])
        let viewer = try #require(documents.first { ($0["LSItemContentTypes"] as? [String])?.contains("org.matroska.srt") == true })
        #expect(viewer["CFBundleTypeRole"] as? String == "Viewer")
        #expect(viewer["LSHandlerRank"] as? String == "Default")
        #expect(UTType(filenameExtension: "srt")?.conforms(to: .plainText) == true)
        #expect(UTType(importedAs: "org.matroska.srt").preferredFilenameExtension == "srt")
    }

    @MainActor @Test func latestOpenWinsAndDismissRejectsLateCompletion() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("SRTPreview-Race-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let first = root.appendingPathComponent("first.srt"), second = root.appendingPathComponent("second.srt")
        try Data(sample.utf8).write(to: first)
        try Data(sample.replacingOccurrences(of: "Next line", with: "Second file").utf8).write(to: second)
        let coordinator = SRTDocumentPreviewCoordinator()
        #expect(coordinator.open(first))
        let firstID = coordinator.session?.id
        #expect(!coordinator.open(URL(fileURLWithPath: "/video.mov")))
        #expect(coordinator.session?.id == firstID)
        #expect(coordinator.open(second))
        #expect(coordinator.session?.id != firstID)
        for _ in 0..<100 {
            if case .loaded? = coordinator.session?.state { break }
            try await Task.sleep(for: .milliseconds(10))
        }
        guard case let .loaded(document)? = coordinator.session?.state else { Issue.record("preview did not load"); return }
        #expect(document.filename == "second.srt")
        #expect(document.cues.last?.text == "Second file")
        #expect(coordinator.open(first))
        coordinator.close()
        try await Task.sleep(for: .milliseconds(30))
        #expect(coordinator.session == nil)
    }
}
