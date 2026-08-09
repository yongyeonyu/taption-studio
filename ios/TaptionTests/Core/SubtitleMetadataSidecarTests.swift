import Foundation
import Testing
@testable import Taption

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
        let performance = SpeakerAvatarCuePerformance(
            modeOverride: .manual,
            manualSelection: SpeakerAvatarTileSelection(
                pack: .expression,
                tile: 8
            ),
            animationSeed: 991,
            voiceEnvelope: SpeakerAvatarVoiceEnvelope(
                samples: [0, 80, 220],
                voiceActivityFrames: [0, 255, 255, 0]
            )
        )
        let metadataSegments = [
            baseSegments[0]
                .updatingSpeaker("00")
                .updatingSpeakerLineAssignment("00", at: 0, visibleLineCount: 2)
                .updatingSpeakerLineAssignment("01", at: 1, visibleLineCount: 2)
                .updatingSpeakerAvatarPerformance(
                    performance,
                    at: 1,
                    visibleLineCount: 2
                ),
            baseSegments[1].updatingSpeaker("02")
        ]
        var style = SubtitleStyleSettings(
            speakerS1Prefix: "[A]",
            speakerS2Prefix: "[B]"
        )
        style.setSpeakerAvatarCharacter(
            SpeakerAvatarBuiltInPacks.defaultCharacter,
            for: 0
        )
        style.setSpeakerAvatarPlaybackMode(.automatic, for: 0)
        style.setSpeakerAvatarCropMode(.original, for: 0)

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
        #expect(
            application.subtitles[0].speakerAvatarPerformance(at: 1)
                == performance.normalized
        )
        #expect(
            application.subtitles[0]
                .speakerAvatarPerformance(at: 1)?
                .voiceEnvelope?
                .voiceActivityFrames == [0, 255, 255, 0]
        )
        #expect(application.subtitles[1].speaker == "02")
        #expect(application.styleSettings.speakerAvatarProjectConfiguration.shape == .square)
        #expect(SubtitleMetadataSidecar.currentVersion == 2)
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
