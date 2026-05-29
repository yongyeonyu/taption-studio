import Foundation
import Testing
@testable import iPadSubtitleEditor

struct SRTExportTests {
    @Test func defaultFilenameFallsBackWhenNoSourceSrtIsLoaded() async throws {
        #expect(SRTExport.defaultFilename(for: nil) == "edited_subtitles.srt")
    }

    @Test func defaultFilenameUsesLoadedSrtName() async throws {
        let url = URL(fileURLWithPath: "/tmp/demo.assets/subtitles/final.srt")

        #expect(SRTExport.defaultFilename(for: url) == "final.srt")
    }

    @Test func nextSaveAsFilenameStartsAtZeroForPlainSourceName() async throws {
        let url = URL(fileURLWithPath: "/tmp/demo.assets/subtitles/final.srt")

        #expect(SRTExport.nextSaveAsFilename(for: url) == "final_00.srt")
    }

    @Test func nextSaveAsFilenameIncrementsPastExistingCopies() async throws {
        let directory = FileManager.default.temporaryDirectory
            .appending(path: UUID().uuidString, directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let sourceURL = directory.appending(path: "episode.srt")
        let firstCopyURL = directory.appending(path: "episode_00.srt")
        let secondCopyURL = directory.appending(path: "episode_01.srt")
        FileManager.default.createFile(atPath: sourceURL.path(), contents: Data())
        FileManager.default.createFile(atPath: firstCopyURL.path(), contents: Data())
        FileManager.default.createFile(atPath: secondCopyURL.path(), contents: Data())

        #expect(SRTExport.nextSaveAsFilename(for: sourceURL) == "episode_02.srt")
    }

    @Test func nextSaveAsFilenameAdvancesFromNumberedCurrentFile() async throws {
        let url = URL(fileURLWithPath: "/tmp/demo.assets/subtitles/final_00.srt")

        #expect(SRTExport.nextSaveAsFilename(for: url) == "final_01.srt")
    }

    @Test func contentsReuseSrtFormatterRules() async throws {
        let segments = [
            SubtitleSegment(index: 1, start: 0, end: 0, text: "First line")
        ]

        #expect(
            SRTExport.contents(for: segments)
            == """
            1
            00:00:00,000 --> 00:00:00,100
            First line
            """
        )
    }

    @Test func exportedSrtReopensWithSameSegmentCountAndTimecodes() async throws {
        let originalSegments = [
            SubtitleSegment(index: 4, start: 13.48, end: 15.2, text: "First line"),
            SubtitleSegment(index: 9, start: 16.0, end: 17.5, text: "Second line")
        ]

        let exported = SRTExport.contents(for: originalSegments)
        let reopenedSegments = SRTParser.parse(exported)

        #expect(reopenedSegments.count == originalSegments.count)
        #expect(
            zip(reopenedSegments, originalSegments).allSatisfy { reopened, original in
                reopened.start == original.start && reopened.end == original.end
            }
        )
    }
}
