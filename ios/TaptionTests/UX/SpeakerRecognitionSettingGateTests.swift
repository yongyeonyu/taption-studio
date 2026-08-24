import CryptoKit
import Foundation
import TaptionCoreEngine
import Testing
@testable import Taption

/// Owner instruction 5: Settings owns one Speaker Recognition on/off menu, and
/// turning it on must reach the real on-device engine.
///
/// A build cannot prove either half, so these pin the three facts that matter:
/// the persisted gate defaults to off, the off branch starts no engine work at
/// all, and the on branch produces speaker attributes without moving canonical
/// subtitle timing.
@MainActor
struct SpeakerRecognitionSettingGateTests {
    // MARK: - Persisted gate

    @Test func speakerRecognitionDefaultsOffAndExplicitOnRoundTrips() throws {
        #expect(!EditorInterfaceSettings().speakerRecognitionEnabled)
        #expect(!EditorInterfaceSettings.defaultSpeakerRecognitionEnabled)
        #expect(
            EditorInterfaceSettings().speakerRecognitionMaximumSpeakerCount
                == EditorInterfaceSettings.defaultSpeakerRecognitionMaximumSpeakerCount
        )

        let enabled = EditorInterfaceSettings().updatingSpeakerRecognitionEnabled(true)
        #expect(enabled.speakerRecognitionEnabled)
        // `normalized` rebuilds the value through a positional initializer, so
        // the gate has to survive that rebuild or every apply would drop it.
        #expect(enabled.normalized.speakerRecognitionEnabled)

        let decoded = try JSONDecoder().decode(
            EditorInterfaceSettings.self,
            from: try JSONEncoder().encode(enabled)
        )
        #expect(decoded.speakerRecognitionEnabled)

        let turnedBackOff = decoded.updatingSpeakerRecognitionEnabled(false)
        #expect(!turnedBackOff.speakerRecognitionEnabled)
        #expect(!turnedBackOff.normalized.speakerRecognitionEnabled)

        let twoSpeakers = decoded.updatingSpeakerRecognitionMaximumSpeakerCount(2)
        #expect(twoSpeakers.speakerRecognitionMaximumSpeakerCount == 2)
        let countRoundTrip = try JSONDecoder().decode(
            EditorInterfaceSettings.self,
            from: try JSONEncoder().encode(twoSpeakers)
        )
        #expect(countRoundTrip.speakerRecognitionMaximumSpeakerCount == 2)
        #expect(
            decoded.updatingSpeakerRecognitionMaximumSpeakerCount(0)
                .speakerRecognitionMaximumSpeakerCount == 1
        )
        #expect(
            decoded.updatingSpeakerRecognitionMaximumSpeakerCount(9)
                .speakerRecognitionMaximumSpeakerCount == 4
        )
    }

    @Test func settingsWrittenBeforeTheMergedGatesDecodeToFactoryValues() throws {
        let legacy = try JSONDecoder().decode(
            EditorInterfaceSettings.self,
            from: Data(#"{"waveformVADEnabled":true}"#.utf8)
        )
        #expect(!legacy.speakerRecognitionEnabled)
        #expect(legacy.waveformVADEnabled)
        #expect(
            legacy.speakerRecognitionMaximumSpeakerCount
                == EditorInterfaceSettings.defaultSpeakerRecognitionMaximumSpeakerCount
        )
    }

    // MARK: - Pipeline branch

    @Test func offSettingSkipsTheEngineAndLeavesSubtitlesUntouched() {
        let recorder = AutomationEventRecorder()
        let model = ContentViewModel(
            previewMode: false,
            editorInterfaceSettings: EditorInterfaceSettings()
                .updatingSpeakerRecognitionEnabled(false),
            automationLogger: { event, fields in recorder.append(event, fields: fields) }
        )
        let before = [
            SubtitleSegment(index: 1, start: 0, end: 1, text: "One"),
            SubtitleSegment(index: 2, start: 1.2, end: 2, text: "Two")
        ]
        model.subtitles = before

        let started = model.startSpeakerDiarization()

        #expect(!started)
        #expect(!model.isSpeakerRecognitionEnabled)
        // Off is the zero-cost state: no detached task, no progress surface and
        // no continued-analysis registration.
        #expect(model.speakerDiarizationTask == nil)
        #expect(model.speakerDiarizationRequestID == nil)
        #expect(model.speakerDiarizationProgress == nil)
        #expect(model.subtitles == before)
        #expect(model.subtitles.allSatisfy { $0.speaker == nil })

        let skipped = recorder.events.filter { $0.0 == "speaker_diarization_skipped" }
        #expect(skipped.count == 1)
        #expect(skipped.first?.1["status"] == .string("disabled_in_settings"))
        #expect(skipped.first?.1["engine_started"] == .bool(false))
        #expect(!recorder.events.contains { $0.0 == "speaker_diarization_started" })
    }

    @Test func onSettingPassesTheGateAndReachesTheEngineInputGuards() {
        let recorder = AutomationEventRecorder()
        let model = ContentViewModel(
            previewMode: false,
            editorInterfaceSettings: EditorInterfaceSettings()
                .updatingSpeakerRecognitionEnabled(true),
            automationLogger: { event, fields in recorder.append(event, fields: fields) }
        )
        model.subtitles = []

        let started = model.startSpeakerDiarization()

        #expect(!started)
        #expect(model.isSpeakerRecognitionEnabled)
        // Passing the settings gate is what moves the skip reason from the gate
        // to the engine's own input requirement.
        let skipped = recorder.events.filter { $0.0 == "speaker_diarization_skipped" }
        #expect(skipped.count == 1)
        #expect(skipped.first?.1["status"] == .string("missing_subtitles"))
    }

    // MARK: - Engine result reaches the subtitle speaker field

    @Test func twoSpeakerAudioProducesSpeakerAttributesWithoutMovingTiming() async throws {
        let sampleRate = 16_000
        // Each row sits inside its own 3 s speaker turn, and consecutive rows are
        // only 0.6 s apart — well inside the window the retired merge used to fire
        // in. Under the owner's timing-preserving contract these four cross-speaker
        // rows must survive as four untouched rows, so this fixture doubles as the
        // regression guard for the removed merge.
        let subtitles = [
            SubtitleSegment(index: 1, start: 0.2, end: 2.6, text: "First voice"),
            SubtitleSegment(index: 2, start: 3.2, end: 5.6, text: "Second voice"),
            SubtitleSegment(index: 3, start: 6.2, end: 8.6, text: "First voice again"),
            SubtitleSegment(index: 4, start: 9.2, end: 11.6, text: "Second voice again")
        ]
        let audio = SpeakerDiarizationAudio(
            samples: Self.alternatingVoiceSamples(
                sampleRate: sampleRate,
                turnSeconds: 3,
                turnCount: 4
            ),
            sampleRate: sampleRate,
            duration: 12
        )

        let result = try await OnDeviceSpeakerDiarizer.analyze(
            audio: audio,
            subtitles: subtitles,
            maximumSpeakers: 2
        )

        #expect(result.analyzedSegmentCount == subtitles.count)
        #expect(result.speakerCount == 2)
        let speakerBySegment = Dictionary(
            uniqueKeysWithValues: result.assignments.map { ($0.segmentID, $0.speakerID) }
        )
        // Alternating turns must land on alternating speakers.
        #expect(speakerBySegment[subtitles[0].id] == speakerBySegment[subtitles[2].id])
        #expect(speakerBySegment[subtitles[1].id] == speakerBySegment[subtitles[3].id])
        #expect(speakerBySegment[subtitles[0].id] != speakerBySegment[subtitles[1].id])

        let assembled = SpeakerDiarizationSubtitleAssembler.apply(
            assignments: result.assignments,
            to: subtitles
        )
        // N in, N out, and one digest over every canonical field the owner said
        // must not move. A single changed frame or character flips the hash.
        #expect(assembled.subtitles.count == subtitles.count)
        #expect(Self.canonicalTimingDigest(assembled.subtitles)
            == Self.canonicalTimingDigest(subtitles))
        #expect(assembled.subtitles.map(\.id) == subtitles.map(\.id))
        #expect(assembled.subtitles.map(\.index) == subtitles.map(\.index))
        // The only permitted difference: every row now carries a speaker.
        #expect(subtitles.allSatisfy { $0.speaker == nil })
        #expect(assembled.subtitles.allSatisfy { $0.speaker != nil })
        #expect(assembled.subtitles.map { $0.updatingSpeaker(nil) }
            == subtitles.map { $0.updatingSpeaker(nil) })
    }

    @Test func oneSpeakerLimitPublishesSpeakerOneWithoutModelClustering() async throws {
        let subtitle = SubtitleSegment(index: 1, start: 0, end: 1, text: "One voice")
        let result = try await OnDeviceSpeakerDiarizer.analyze(
            audio: SpeakerDiarizationAudio(
                samples: [1],
                sampleRate: 16_000,
                duration: 1
            ),
            subtitles: [subtitle],
            maximumSpeakers: 1
        )

        #expect(result.speakerCount == 1)
        #expect(result.assignments.map(\.speakerID) == ["00"])
        #expect(result.separationConfidence == .confident)
        #expect(SpeakerDiarizationResultCommitPolicy.shouldApply(result))
    }

    /// Replaces the retired merge-window boundary test. The owner's contract has
    /// no gap-dependent exception left, so the property under test is that the
    /// digest is invariant at *every* spacing — including the spacings that used
    /// to merge.
    @Test func attributionIsTimingNeutralAtEveryGapIncludingFormerlyMergingOnes() {
        for gap in [0.05, 0.5, 1.0, 1.45, 1.5, 1.55, 3.0] as [TimeInterval] {
            let first = SubtitleSegment(index: 1, start: 0, end: 1.25, text: "Editable one")
            let second = SubtitleSegment(
                index: 2,
                start: 1.25 + gap,
                end: 1.25 + gap + 1.5,
                text: "Editable two"
            )
            let input = [first, second]

            let result = SpeakerDiarizationSubtitleAssembler.apply(
                assignments: [
                    SpeakerDiarizationAssignment(segmentID: first.id, speakerID: "00"),
                    SpeakerDiarizationAssignment(segmentID: second.id, speakerID: "01")
                ],
                to: input
            )

            #expect(result.subtitles.count == 2)
            #expect(Self.canonicalTimingDigest(result.subtitles)
                == Self.canonicalTimingDigest(input))
            #expect(result.subtitles.map(\.id) == input.map(\.id))
            #expect(result.subtitles.map(\.speaker) == ["00", "01"])
            #expect(result.twoLineDialogueCount == 0)
        }
    }

    // MARK: - Fixture

    /// SHA-256 over the canonical fields speaker recognition must never move:
    /// row count, order, start, end and text.
    private static func canonicalTimingDigest(_ subtitles: [SubtitleSegment]) -> String {
        let canonical = subtitles
            .map { "\($0.start)|\($0.end)|\($0.text)" }
            .joined(separator: "\u{1F}")
        let digest = SHA256.hash(data: Data(canonical.utf8))
        return digest.map { String(format: "%02x", $0) }.joined()
    }

    /// Two synthetic voices with clearly different pitch, alternating in fixed
    /// turns. The diarizer's features are energy-independent pitch/shape
    /// proxies, so equal-amplitude tones are separated by shape alone.
    private static func alternatingVoiceSamples(
        sampleRate: Int,
        turnSeconds: Double,
        turnCount: Int
    ) -> [Int16] {
        let pitches: [Double] = [110, 260]
        let samplesPerTurn = Int(Double(sampleRate) * turnSeconds)
        var samples: [Int16] = []
        samples.reserveCapacity(samplesPerTurn * turnCount)
        for turn in 0..<turnCount {
            let fundamental = pitches[turn % pitches.count]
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
