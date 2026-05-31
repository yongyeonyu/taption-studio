import Foundation
import Testing
@testable import iPadSubtitleEditor

@MainActor
struct SubtitleMetadataSidecarTests {
    @Test func snapshotRoundTripAppliesSpeakerAssignmentsAndStyleSettings() throws {
        let baseSegments = [
            SubtitleSegment(
                index: 1,
                start: 0,
                end: 1,
                text: "Hello\nWorld"
            ),
            SubtitleSegment(
                index: 2,
                start: 1,
                end: 2,
                text: "Bye"
            )
        ]
        let metadataSegments = [
            baseSegments[0]
                .updatingSpeaker("00")
                .updatingSpeakerLineAssignment("00", at: 0, visibleLineCount: 2)
                .updatingSpeakerLineAssignment("01", at: 1, visibleLineCount: 2),
            baseSegments[1].updatingSpeaker("02")
        ]
        let style = SubtitleStyleSettings(
            speakerS1Prefix: "[A]",
            speakerS2Prefix: "[B]",
            speakerS1Image: SpeakerAvatarCatalog.assetToken(for: "speaker-a"),
            speakerS2Image: "mic.fill",
            speakerS1AvatarCropMode: .original
        )

        let snapshot = try #require(
            SubtitleMetadataSidecar.snapshot(
                for: metadataSegments,
                styleSettings: style
            )
        )
        let application = snapshot.applying(to: baseSegments)

        #expect(application.didApplySegmentMetadata)
        #expect(application.styleSettings == style.normalized)
        #expect(application.subtitles[0].speaker == "00")
        #expect(application.subtitles[0].speakerLineAssignments == ["00", "01"])
        #expect(application.subtitles[1].speaker == "02")
    }

    @Test func mismatchedCueFallsBackToStyleOnlyApplication() throws {
        let segments = [
            SubtitleSegment(index: 1, start: 0, end: 1, text: "Hello")
        ]
        let style = SubtitleStyleSettings(
            speakerS1Prefix: "[Narration]",
            speakerS1Image: "person.fill"
        )
        let snapshot = try #require(
            SubtitleMetadataSidecar.snapshot(
                for: [segments[0].updatingSpeaker("00")],
                styleSettings: style
            )
        )
        let mismatchedSegments = [
            SubtitleSegment(index: 1, start: 0, end: 1, text: "Different")
        ]

        let application = snapshot.applying(to: mismatchedSegments)

        #expect(!application.didApplySegmentMetadata)
        #expect(application.subtitles == mismatchedSegments)
        #expect(application.styleSettings == style.normalized)
    }

    @Test func syncWithNilSnapshotRemovesExistingSidecar() throws {
        let directory = FileManager.default.temporaryDirectory
            .appending(path: UUID().uuidString, directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let srtURL = directory.appending(path: "sidecar-test.srt")
        try "1\n00:00:00,000 --> 00:00:01,000\nHello\n".write(
            to: srtURL,
            atomically: true,
            encoding: .utf8
        )
        let snapshot = try #require(
            SubtitleMetadataSidecar.snapshot(
                for: [SubtitleSegment(index: 1, start: 0, end: 1, text: "Hello", speaker: "00")],
                styleSettings: SubtitleStyleSettings()
            )
        )

        let initialSidecarURL = try SubtitleMetadataSidecar.sync(
            snapshot: snapshot,
            alongside: srtURL
        )
        let resolvedInitialSidecarURL = try #require(initialSidecarURL)
        #expect(FileManager.default.fileExists(atPath: resolvedInitialSidecarURL.path))

        let removedURL = try SubtitleMetadataSidecar.sync(
            snapshot: nil,
            alongside: srtURL
        )

        #expect(removedURL == nil)
        #expect(!FileManager.default.fileExists(atPath: resolvedInitialSidecarURL.path))
    }
}
