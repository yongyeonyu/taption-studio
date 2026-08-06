import Foundation
import Testing
@testable import Taption

/// Owner instruction 6: 화자 이모지 (emoji speaker badges) and 화자학습
/// (remembered voices).
///
/// The emoji cases pin the gap that actually existed — rendering and storage
/// already worked, selection did not — plus the save/reopen survival the owner
/// asked to confirm. The learning cases pin the persistence schema and, most
/// importantly, prove re-identification with an A/B that only a real memory can
/// pass: the same two voices in reversed speaking order.
@MainActor
struct SpeakerEmojiAndLearningTests {
    // MARK: - Emoji badges

    @Test func emojiTokensAreSelectableValidatedAndNamed() {
        let tokens = SpeakerAvatarCatalog.emojiTokens
        #expect(tokens.count == 12)
        #expect(Set(tokens).count == tokens.count)
        // The picker may only offer tokens the library will accept back.
        #expect(tokens.allSatisfy { SpeakerAvatarCatalog.isBuiltInToken($0) })
        #expect(tokens.allSatisfy { SpeakerAvatarCatalog.isEmojiToken($0) })
        #expect(tokens.allSatisfy { SpeakerAvatarCatalog.displayName(for: $0)?.isEmpty == false })
        // Emoji carry no PNG, which is what routes them to the Text render path.
        #expect(tokens.allSatisfy { SpeakerAvatarCatalog.builtInAvatar(for: $0) == nil })
        #expect(tokens.allSatisfy { SpeakerAvatarCatalog.imageURL(for: $0) == nil })

        let imageToken = SpeakerAvatarCatalog.builtInToken(for: "male_01_square")
        #expect(!SpeakerAvatarCatalog.isEmojiToken(imageToken))
        #expect(!tokens.contains(imageToken))
    }

    @Test func emojiSpeakerAssignmentSurvivesSaveAndReopen() throws {
        let emoji = try #require(SpeakerAvatarCatalog.emojiTokens.first { $0 == "🦊" })
        var settings = SubtitleStyleSettings.desktopDefault
        settings.setSpeakerImage(emoji, for: 0)
        settings.setSpeakerImage("🤖", for: 2)

        // Normalization must not sanitize a multi-scalar emoji away.
        #expect(settings.normalized.speakerImage(for: 0) == emoji)
        #expect(settings.normalized.speakerImage(for: 2) == "🤖")

        let reopened = try JSONDecoder().decode(
            SubtitleStyleSettings.self,
            from: try JSONEncoder().encode(settings)
        )
        #expect(reopened.speakerImage(for: 0) == emoji)
        #expect(reopened.speakerImage(for: 1) == "")
        #expect(reopened.speakerImage(for: 2) == "🤖")
    }

    @Test func legacyEmojiTokenStaysRenderableButIsNotAddedToPixelOnlyFavorites() throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("speaker-emoji-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = SpeakerAvatarLibraryStore(baseDirectoryURL: directory)

        var snapshot = SpeakerAvatarLibrarySnapshot(importedAssets: [], favoriteTokens: [])
        snapshot.toggleFavorite(token: "🎧")
        #expect(snapshot.containsToken("🎧"))
        #expect(!snapshot.normalized.favoriteTokens.contains("🎧"))

        try store.saveSnapshot(snapshot)
        let reloaded = try store.loadSnapshot()
        #expect(!reloaded.favoriteTokens.contains("🎧"))
    }

    // MARK: - Remembered-voice persistence schema

    @Test func voiceProfileMergeUsesWeightedIncrementalMeanAndCapsItsWeight() {
        let library = SpeakerVoiceProfileLibrary.empty.merging(
            ["00": SpeakerVoiceObservation(centroid: [0, 0], windowCount: 1)]
        )
        #expect(library.profiles.count == 1)
        #expect(library.profile(for: "00")?.centroid == [0, 0])
        #expect(library.profile(for: "00")?.observationCount == 1)

        // One prior window at 0 plus three new windows at 4 lands at 3, not 4:
        // history is kept, not overwritten.
        let blended = library.merging(
            ["00": SpeakerVoiceObservation(centroid: [4, 4], windowCount: 3)]
        )
        #expect(blended.profile(for: "00")?.centroid == [3, 3])
        #expect(blended.profile(for: "00")?.observationCount == 4)

        let saturated = blended.merging(
            ["00": SpeakerVoiceObservation(
                centroid: [1, 1],
                windowCount: SpeakerVoiceProfileLibrary.maximumObservationWeight * 4
            )]
        )
        #expect(
            saturated.profile(for: "00")?.observationCount
                == SpeakerVoiceProfileLibrary.maximumObservationWeight
        )
    }

    @Test func incompatibleLayoutOrDimensionIsIgnoredRatherThanMatched() {
        let stale = SpeakerVoiceProfileLibrary(
            schemaVersion: SpeakerVoiceProfileLibrary.currentSchemaVersion,
            featureLayoutVersion: SpeakerVoiceProfileLibrary.currentFeatureLayoutVersion + 1,
            profiles: [
                SpeakerVoiceProfile(
                    speakerID: "00",
                    centroid: [1, 2, 3],
                    observationCount: 10,
                    updatedAt: Date()
                )
            ]
        )
        // A profile written by a different feature layout is numerically decodable
        // but semantically wrong, so it must not survive normalization.
        #expect(!stale.isCompatibleWithCurrentEngine)
        #expect(stale.normalized.profiles.isEmpty)
        #expect(stale.matchableProfiles(dimension: 3).isEmpty)

        let current = SpeakerVoiceProfileLibrary(profiles: [
            SpeakerVoiceProfile(
                speakerID: "00",
                centroid: [1, 2, 3],
                observationCount: 10,
                updatedAt: Date()
            )
        ])
        #expect(current.matchableProfiles(dimension: 3).count == 1)
        // Data-dependent dimension changes are caught separately from layout ones.
        #expect(current.matchableProfiles(dimension: 4).isEmpty)
    }

    @Test func voiceProfileStoreRoundTripsAndForgetsOnReset() throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("speaker-voice-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = SpeakerVoiceProfileStore(baseDirectoryURL: directory)

        #expect(store.loadLibrary().profiles.isEmpty)

        let library = SpeakerVoiceProfileLibrary.empty.merging(
            [
                "00": SpeakerVoiceObservation(centroid: [0.5, -0.25], windowCount: 6),
                "01": SpeakerVoiceObservation(centroid: [-0.5, 0.25], windowCount: 4)
            ]
        )
        try store.saveLibrary(library)
        let reloaded = store.loadLibrary()
        #expect(reloaded.profiles.count == 2)
        #expect(reloaded.profile(for: "00")?.centroid == [0.5, -0.25])
        #expect(reloaded.profile(for: "01")?.observationCount == 4)

        try store.reset()
        #expect(store.loadLibrary().profiles.isEmpty)
    }

    // MARK: - Settings gate

    @Test func speakerLearningDefaultsOffRequiresRecognitionAndRoundTrips() throws {
        #expect(!EditorInterfaceSettings().speakerLearningEnabled)
        #expect(!EditorInterfaceSettings.defaultSpeakerLearningEnabled)

        // Learning on with recognition off is inert, not half-on.
        let learningOnly = EditorInterfaceSettings()
            .updatingSpeakerRecognitionEnabled(false)
            .updatingSpeakerLearningEnabled(true)
        #expect(learningOnly.speakerLearningEnabled)
        #expect(!learningOnly.resolvedSpeakerLearningEnabled)

        let both = learningOnly.updatingSpeakerRecognitionEnabled(true)
        #expect(both.resolvedSpeakerLearningEnabled)
        #expect(both.normalized.resolvedSpeakerLearningEnabled)

        let decoded = try JSONDecoder().decode(
            EditorInterfaceSettings.self,
            from: try JSONEncoder().encode(both)
        )
        #expect(decoded.resolvedSpeakerLearningEnabled)

        let legacy = try JSONDecoder().decode(
            EditorInterfaceSettings.self,
            from: Data(#"{"speakerRecognitionEnabled":true}"#.utf8)
        )
        #expect(legacy.speakerRecognitionEnabled)
        #expect(!legacy.speakerLearningEnabled)
    }

    @Test func viewModelLearningGateFollowsBothSwitches() {
        let learningOnly = ContentViewModel(
            previewMode: false,
            editorInterfaceSettings: EditorInterfaceSettings()
                .updatingSpeakerRecognitionEnabled(false)
                .updatingSpeakerLearningEnabled(true)
        )
        #expect(!learningOnly.isSpeakerLearningEnabled)

        let both = ContentViewModel(
            previewMode: false,
            editorInterfaceSettings: EditorInterfaceSettings()
                .updatingSpeakerRecognitionEnabled(true)
                .updatingSpeakerLearningEnabled(true)
        )
        #expect(both.isSpeakerLearningEnabled)
    }

    // MARK: - Re-identification accuracy

    /// Learned identity remains measurable when the speaking order reverses,
    /// while presentation slots always follow first appearance. The first voice
    /// in every automatic run is S1 even when that voice was S2 elsewhere.
    @Test func rememberedVoicesSurviveAReversedSpeakingOrderInASecondVideo() async throws {
        let firstVideo = try await Self.analyze(pitchOrder: [.low, .high, .low, .high])
        #expect(firstVideo.result.speakerCount == 2)
        #expect(firstVideo.result.reidentifiedSpeakerCount == 0)

        let lowSpeakerID = try #require(firstVideo.speakerID(atTurn: 0))
        let highSpeakerID = try #require(firstVideo.speakerID(atTurn: 1))
        #expect(lowSpeakerID != highSpeakerID)

        let learned = SpeakerVoiceProfileLibrary.empty
            .merging(firstVideo.result.learnedObservations)
        #expect(learned.profiles.count == 2)
        #expect(learned.profiles.allSatisfy { $0.observationCount > 0 })

        // Control: the same reversed video with no memory numbers by order, so the
        // low voice loses the id it had in the first video.
        let unlearned = try await Self.analyze(pitchOrder: [.high, .low, .high, .low])
        #expect(unlearned.result.reidentifiedSpeakerCount == 0)
        #expect(unlearned.speakerID(atTurn: 0) == lowSpeakerID)
        #expect(unlearned.speakerID(atTurn: 1) == highSpeakerID)

        // With memory the engine still recognizes both voices, but visible slot
        // numbering remains chronological by owner contract.
        let reidentified = try await Self.analyze(
            pitchOrder: [.high, .low, .high, .low],
            learnedProfiles: learned
        )
        #expect(reidentified.result.reidentifiedSpeakerCount == 2)
        #expect(reidentified.speakerID(atTurn: 0) == lowSpeakerID)
        #expect(reidentified.speakerID(atTurn: 1) == highSpeakerID)
        #expect(reidentified.speakerID(atTurn: 2) == lowSpeakerID)
        #expect(reidentified.speakerID(atTurn: 3) == highSpeakerID)
    }

    @Test func anEmptyOrIncompatibleMemoryLeavesAssignmentsExactlyAsBefore() async throws {
        let baseline = try await Self.analyze(pitchOrder: [.low, .high, .low, .high])
        let incompatible = SpeakerVoiceProfileLibrary(
            schemaVersion: SpeakerVoiceProfileLibrary.currentSchemaVersion,
            featureLayoutVersion: SpeakerVoiceProfileLibrary.currentFeatureLayoutVersion + 1,
            profiles: [
                SpeakerVoiceProfile(
                    speakerID: "01",
                    centroid: Array(repeating: 0.1, count: 17),
                    observationCount: 50,
                    updatedAt: Date()
                )
            ]
        )
        let guarded = try await Self.analyze(
            pitchOrder: [.low, .high, .low, .high],
            learnedProfiles: incompatible
        )

        #expect(guarded.result.reidentifiedSpeakerCount == 0)
        #expect(guarded.result.assignments.map(\.speakerID)
            == baseline.result.assignments.map(\.speakerID))
        #expect(guarded.result.speakerCount == baseline.result.speakerCount)
    }

    // MARK: - Fixture

    private enum VoicePitch: Double {
        case low = 110
        case high = 260
    }

    private struct AnalyzedVideo {
        let subtitles: [SubtitleSegment]
        let result: SpeakerDiarizationAnalysisResult

        /// Speaker id assigned to the subtitle sitting inside the given turn.
        func speakerID(atTurn index: Int) -> String? {
            guard subtitles.indices.contains(index) else { return nil }
            return result.assignments
                .first { $0.segmentID == subtitles[index].id }?
                .speakerID
        }
    }

    private static let sampleRate = 16_000
    private static let turnSeconds: Double = 3

    private static func analyze(
        pitchOrder: [VoicePitch],
        learnedProfiles: SpeakerVoiceProfileLibrary = .empty
    ) async throws -> AnalyzedVideo {
        // One subtitle per turn, spaced 1.8 s apart so the assembler's dialogue
        // merge never fires and each row maps to exactly one voice.
        let subtitles = pitchOrder.indices.map { index in
            SubtitleSegment(
                index: index + 1,
                start: Double(index) * turnSeconds + 0.2,
                end: Double(index) * turnSeconds + 1.4,
                text: "Turn \(index + 1)"
            )
        }
        let audio = SpeakerDiarizationAudio(
            samples: voiceSamples(pitchOrder: pitchOrder),
            sampleRate: sampleRate,
            duration: Double(pitchOrder.count) * turnSeconds
        )
        let result = try await OnDeviceSpeakerDiarizer.analyze(
            audio: audio,
            subtitles: subtitles,
            maximumSpeakers: 2,
            learnedProfiles: learnedProfiles
        )
        return AnalyzedVideo(subtitles: subtitles, result: result)
    }

    private static func voiceSamples(pitchOrder: [VoicePitch]) -> [Int16] {
        let samplesPerTurn = Int(Double(sampleRate) * turnSeconds)
        var samples: [Int16] = []
        samples.reserveCapacity(samplesPerTurn * pitchOrder.count)
        for pitch in pitchOrder {
            let fundamental = pitch.rawValue
            for index in 0..<samplesPerTurn {
                let time = Double(index) / Double(sampleRate)
                let value = sin(2 * .pi * fundamental * time)
                    + 0.5 * sin(4 * .pi * fundamental * time)
                    + 0.25 * sin(6 * .pi * fundamental * time)
                samples.append(Int16(max(-1, min(1, value / 1.75)) * 9_000))
            }
        }
        return samples
    }
}
