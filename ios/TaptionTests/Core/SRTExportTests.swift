import Foundation
import Testing
@testable import Taption

struct SRTExportTests {
    @Test func exactMediaFilenamePreservesUserVisibleStem() {
        #expect(SRTExport.exactMediaSRTFilename(
            capturedDisplayName: "Summer Trip 01.mp4",
            selectedVideoURL: nil,
            primaryClipDisplayName: nil,
            sourceName: nil
        ) == "Summer Trip 01.srt")
        #expect(SRTExport.exactMediaSRTFilename(
            capturedDisplayName: "가족  여행.Final.Cut.mov",
            selectedVideoURL: nil,
            primaryClipDisplayName: nil,
            sourceName: nil
        ) == "가족  여행.Final.Cut.srt")
        #expect(SRTExport.exactMediaSRTFilename(
            capturedDisplayName: "Director's-cut.mp4",
            selectedVideoURL: nil,
            primaryClipDisplayName: nil,
            sourceName: nil
        ) == "Director's-cut.srt")
    }

    @Test func exactMediaFilenameUsesStablePriorityAndRejectsPlaceholders() {
        #expect(SRTExport.exactMediaSRTFilename(
            capturedDisplayName: "Photos Original.MOV",
            selectedVideoURL: URL(string: "ph://asset-identifier"),
            primaryClipDisplayName: "Primary Clip.mp4",
            sourceName: "5 clips"
        ) == "Photos Original.srt")
        #expect(SRTExport.exactMediaSRTFilename(
            capturedDisplayName: nil,
            selectedVideoURL: nil,
            primaryClipDisplayName: "Primary Clip.mp4",
            sourceName: "5 clips"
        ) == "Primary Clip.srt")
        #expect(SRTExport.exactMediaSRTFilename(
            capturedDisplayName: nil,
            selectedVideoURL: nil,
            primaryClipDisplayName: nil,
            sourceName: "5 clips"
        ) == nil)
        #expect(SRTExport.exactMediaSRTFilename(
            capturedDisplayName: "5 clips",
            selectedVideoURL: URL(fileURLWithPath: "/tmp/Selected Video.MOV"),
            primaryClipDisplayName: nil,
            sourceName: nil
        ) == "Selected Video.srt")
        #expect(SRTExport.exactMediaSRTFilename(
            capturedDisplayName: nil,
            selectedVideoURL: nil,
            primaryClipDisplayName: "5 clips",
            sourceName: "Fallback Video.mp4"
        ) == "Fallback Video.srt")
    }

    @Test func exactMediaFilenameUsesOnlyTheLastComponentOfAPathSourceName() {
        #expect(SRTExport.exactMediaSRTFilename(
            capturedDisplayName: nil,
            selectedVideoURL: nil,
            primaryClipDisplayName: nil,
            sourceName: "/private/tmp/Family Trip.Final.MOV"
        ) == "Family Trip.Final.srt")
        #expect(SRTExport.exactMediaSRTFilename(
            capturedDisplayName: nil,
            selectedVideoURL: nil,
            primaryClipDisplayName: nil,
            sourceName: #"C:\Media\Family Trip.Final.MOV"#
        ) == "Family Trip.Final.srt")
        #expect(SRTExport.exactMediaSRTFilename(
            capturedDisplayName: nil,
            selectedVideoURL: nil,
            primaryClipDisplayName: nil,
            sourceName: "ph://asset-identifier"
        ) == nil)
    }

    @Test func exactMediaFilenameOnlyGuardsFilesystemInvalidCharacters() {
        #expect(SRTExport.exactMediaSRTFilename(
            capturedDisplayName: "A:B/ C?.mp4",
            selectedVideoURL: nil,
            primaryClipDisplayName: nil,
            sourceName: nil
        ) == "A B  C.srt")
    }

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

    @Test func aiReviewBundleUsesTheSameZeroAndNegativeEndRulesAsSRT() throws {
        let zeroEndID = UUID(uuidString: "00000000-0000-0000-0000-000000000001")!
        let negativeEndID = UUID(uuidString: "00000000-0000-0000-0000-000000000002")!
        let bundle = try AIReviewBundleBuilder.build(
            segments: [
                SubtitleSegment(id: zeroEndID, index: 1, start: 0, end: 0, text: "First line"),
                SubtitleSegment(id: negativeEndID, index: 2, start: 0, end: -1, text: "Invalid")
            ],
            mediaDuration: 1,
            languageIdentifier: "en-US",
            sourceRuntime: "WhisperKit Small"
        )

        #expect(bundle.manifest.subtitleCount == 1)
        #expect(bundle.subtitlesSRT.contains("00:00:00,000 --> 00:00:00,100"))
        #expect(bundle.segmentsJSON.contains(zeroEndID.uuidString))
        #expect(!bundle.segmentsJSON.contains(negativeEndID.uuidString))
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

    @Test func aiReviewBundleExportsManualRoundTripWithPrivacyGuardrails() throws {
        let firstID = UUID(uuidString: "00000000-0000-0000-0000-000000000101")!
        let secondID = UUID(uuidString: "00000000-0000-0000-0000-000000000102")!
        let segments = [
            SubtitleSegment(id: firstID, index: 1, start: 0, end: 1.5, text: "helo wrld"),
            SubtitleSegment(id: secondID, index: 2, start: 2, end: 3.5, text: "Taption 100")
        ]

        let bundle = try AIReviewBundleBuilder.build(
            segments: segments,
            mediaDuration: 180,
            languageIdentifier: "en-US",
            sourceRuntime: "WhisperKit Small",
            userEditedSegmentIDs: [secondID],
            protectedTerms: ["Taption", "100"]
        )

        #expect(AIReviewIntegrationPolicy.manualRoundTripVisibility == .betaOnly)
        #expect(AIReviewIntegrationPolicy.structuredAPISurface == .hidden)
        #expect(!AIReviewIntegrationPolicy.sendsSourceMedia)
        #expect(bundle.manifest.schemaVersion == 1)
        #expect(bundle.manifest.subtitleCount == 2)
        #expect(bundle.manifest.projectChecksum.count == 64)
        #expect(bundle.manifest.bundleChecksum.count == 64)
        #expect(bundle.subtitlesSRT.contains("helo wrld"))
        #expect(bundle.segmentsJSON.contains(firstID.uuidString))
        #expect(bundle.instructionsMarkdown.contains("Preserve segment order"))
    }

    @Test func aiReviewTextOnlyImportAcceptsTextEditsAndRejectsUnsafeChanges() throws {
        let firstID = UUID(uuidString: "00000000-0000-0000-0000-000000000201")!
        let secondID = UUID(uuidString: "00000000-0000-0000-0000-000000000202")!
        let segments = [
            SubtitleSegment(id: firstID, index: 1, start: 0, end: 1.5, text: "helo wrld"),
            SubtitleSegment(id: secondID, index: 2, start: 2, end: 3.5, text: "Taption 100")
        ]
        let bundle = try AIReviewBundleBuilder.build(
            segments: segments,
            mediaDuration: 180,
            languageIdentifier: "en-US",
            sourceRuntime: "WhisperKit Small"
        )
        let corrected = """
        1
        00:00:00,000 --> 00:00:01,500
        hello world

        2
        00:00:02,000 --> 00:00:03,500
        Taption 100
        """

        let accepted = AIReviewImportValidator.validateTextOnlySRT(
            corrected,
            projectChecksum: bundle.manifest.projectChecksum,
            manifest: bundle.manifest,
            originalSegments: segments
        )

        #expect(accepted.accepted)
        #expect(accepted.changeCount == 1)
        #expect(accepted.reviewedSegments[0].id == firstID)
        #expect(accepted.reviewedSegments[0].text == "hello world")
        #expect(accepted.reviewedSegments[1].text == "Taption 100")

        let checksumRejected = AIReviewImportValidator.validateTextOnlySRT(
            corrected,
            projectChecksum: "bad-checksum",
            manifest: bundle.manifest,
            originalSegments: segments
        )
        #expect(checksumRejected.rejectionReason == .projectChecksumMismatch)

        let staleProjectRejected = AIReviewImportValidator.validateTextOnlySRT(
            corrected,
            projectChecksum: bundle.manifest.projectChecksum,
            manifest: bundle.manifest,
            originalSegments: [
                SubtitleSegment(id: UUID(), index: 1, start: 0, end: 1.5, text: "helo wrld"),
                segments[1]
            ]
        )
        #expect(staleProjectRejected.rejectionReason == .projectChecksumMismatch)

        let moved = corrected.replacingOccurrences(
            of: "00:00:02,000 --> 00:00:03,500",
            with: "00:00:02,100 --> 00:00:03,500"
        )
        let timeRejected = AIReviewImportValidator.validateTextOnlySRT(
            moved,
            projectChecksum: bundle.manifest.projectChecksum,
            manifest: bundle.manifest,
            originalSegments: segments
        )
        #expect(timeRejected.rejectionReason == .unauthorizedTimecodeChange)
    }
}
