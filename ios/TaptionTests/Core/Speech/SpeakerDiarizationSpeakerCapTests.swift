import Foundation
import Testing
@testable import Taption

/// The speaker cap was raised from 3 to 4 on 2026-07-29.
///
/// Two things had to be true before that was safe, and both are pinned here:
/// the cap is a real knob (a second hardcoded `3` inside `bestCluster` used to
/// override the caller), and the cap can never outrun the presentation slots
/// that give a speaker its badge color and its SRT color round trip.
@Suite(.serialized)
struct SpeakerDiarizationSpeakerCapTests {
    // MARK: - The cap's contract with presentation

    @Test func speakerCapIsBoundedByPresentationSlots() {
        #expect(OnDeviceSpeakerDiarizer.maximumSpeakerCount == 4)
        #expect(
            OnDeviceSpeakerDiarizer.maximumSpeakerCount <= SpeakerPresentation.slots.count,
            "the engine may emit a speaker id that no slot can render"
        )

        var colors: Set<String> = []
        for speakerID in 0..<OnDeviceSpeakerDiarizer.maximumSpeakerCount {
            let emitted = String(format: "%02d", speakerID)
            let slot = SpeakerPresentation.slotIfKnown(for: emitted)
            #expect(slot != nil, "speaker \(emitted) has no presentation slot")
            guard let slot else { continue }
            #expect(SpeakerPresentation.colorHex(for: emitted) == slot.colorHex)
            #expect(SpeakerPresentation.speakerID(forColorHex: slot.colorHex) == emitted)
            colors.insert(SRTSpeakerColorCodec.normalizedColorHex(slot.colorHex))
        }
        #expect(
            colors.count == OnDeviceSpeakerDiarizer.maximumSpeakerCount,
            "two speakers share one SRT color, so a round trip would merge them"
        )
    }

    /// Every id the raised cap can emit has to survive export -> import. Speaker
    /// 4 was previously unreachable from recognition, so this path was only ever
    /// exercised for three speakers.
    @Test func srtColorRoundTripSurvivesEverySpeakerTheCapCanEmit() {
        for speakerID in 0..<OnDeviceSpeakerDiarizer.maximumSpeakerCount {
            let emitted = String(format: "%02d", speakerID)
            let segment = SubtitleSegment(
                index: speakerID + 1,
                start: Double(speakerID),
                end: Double(speakerID) + 1,
                text: "Line \(speakerID + 1)",
                speaker: emitted
            )
            let encoded = SRTSpeakerColorCodec.formattedLines(
                for: segment,
                mode: .speakerColorTags
            )
            #expect(encoded.count == 1)
            let decoded = SRTSpeakerColorCodec.decodeLines(
                encoded,
                speakerColorMap: SpeakerPresentation.srtColorMapByHex,
                allowsSpeakerColorMapping: true
            )
            #expect(decoded.count == 1)
            #expect(decoded.first?.text == "Line \(speakerID + 1)")
            #expect(
                decoded.first?.speakerID == emitted,
                "speaker \(emitted) did not survive the SRT color round trip"
            )
        }
    }

    /// Multi-line rows: one caption carrying one line per speaker must come back
    /// with the same per-line attribution at the raised cap.
    @Test func srtColorRoundTripKeepsPerLineSpeakersAtTheRaisedCap() {
        let ids = (0..<OnDeviceSpeakerDiarizer.maximumSpeakerCount)
            .map { String(format: "%02d", $0) }
        let segment = SubtitleSegment(
            index: 1,
            start: 0,
            end: 4,
            text: ids.indices.map { "Line \($0 + 1)" }.joined(separator: "\n"),
            speaker: ids[0],
            speakerLineAssignments: ids.map { Optional($0) }
        )
        let encoded = SRTSpeakerColorCodec.formattedLines(
            for: segment,
            mode: .speakerColorTags
        )
        #expect(encoded.count == ids.count)
        let decoded = SRTSpeakerColorCodec.decodeLines(
            encoded,
            speakerColorMap: SpeakerPresentation.srtColorMapByHex,
            allowsSpeakerColorMapping: true
        )
        #expect(decoded.compactMap(\.speakerID) == ids)
        #expect(decoded.map(\.text) == ids.indices.map { "Line \($0 + 1)" })
    }

    // MARK: - The cap is a real knob

    /// Four well-separated groups must be reachable. Before the fix `bestCluster`
    /// silently clamped every run to three clusters no matter what the caller
    /// asked for, so this returned 3.
    @Test func clusteringCanReachTheFullCapOnWellSeparatedGroups() {
        let vectors = Self.separatedVectors(groupCount: 4, perGroup: 12, spread: 0.05)
        let cluster = OnDeviceSpeakerDiarizer.clusterForTesting(vectors: vectors)
        #expect(Set(cluster.labels).count == 4)
        #expect(cluster.score >= OnDeviceSpeakerDiarizer.minimumAcceptedClusterScore)
    }

    @Test func clusteringNeverExceedsTheCap() {
        let vectors = Self.separatedVectors(groupCount: 7, perGroup: 10, spread: 0.05)
        let cluster = OnDeviceSpeakerDiarizer.clusterForTesting(vectors: vectors)
        #expect(Set(cluster.labels).count <= OnDeviceSpeakerDiarizer.maximumSpeakerCount)
    }

    /// Same input, same labels: k-means here is seeded deterministically
    /// (first vector, then farthest-point), so a rerun may not drift.
    @Test func clusteringIsDeterministicAcrossRuns() {
        let vectors = Self.separatedVectors(groupCount: 4, perGroup: 12, spread: 0.09)
        let first = OnDeviceSpeakerDiarizer.clusterForTesting(vectors: vectors)
        let second = OnDeviceSpeakerDiarizer.clusterForTesting(vectors: vectors)
        #expect(first.labels == second.labels)
        #expect(first.score == second.score)
    }

    // MARK: - The raised cap does not over-split real audio

    /// The guard that matters most: a raised ceiling must not turn one voice
    /// into several speakers. Measured 1.000 purity at every cap from 2 to 8.
    @Test func raisedCapKeepsSingleVoiceAudioAtOneSpeaker() async throws {
        let subtitles = Self.turnSubtitles(turnCount: 12)
        let audio = SpeakerDiarizationAudio(
            samples: Self.voiceSamples(pitches: [115], turnCount: 12),
            sampleRate: Self.sampleRate,
            duration: Self.turnSeconds * 12
        )

        let result = try await OnDeviceSpeakerDiarizer.analyze(
            audio: audio,
            subtitles: subtitles
        )

        // Measured 2026-08-05: k3 wins at silhouette 0.4993 (k2 0.4323,
        // k4 0.4500), minority window share 0.3143 — well above the confident
        // gate. One voice stays one speaker because every subtitle's largest
        // accumulated window overlap resolves to the same cluster, not because
        // the silhouette failed.
        #expect(result.speakerCount == 1)
        #expect(!result.acceptedSpeakerSeparation)
        #expect(!SpeakerDiarizationResultCommitPolicy.shouldApply(result))
    }

    /// Two alternating voices must still come back as exactly two speakers, with
    /// neither voice split across speakers, now that the ceiling allows four.
    @Test func raisedCapKeepsTwoAlternatingVoicesAtTwoSpeakers() async throws {
        let turnCount = 12
        let subtitles = Self.turnSubtitles(turnCount: turnCount)
        let audio = SpeakerDiarizationAudio(
            samples: Self.voiceSamples(pitches: [115, 205], turnCount: turnCount),
            sampleRate: Self.sampleRate,
            duration: Self.turnSeconds * Double(turnCount)
        )

        let result = try await OnDeviceSpeakerDiarizer.analyze(
            audio: audio,
            subtitles: subtitles
        )

        #expect(result.speakerCount == 2)
        #expect(result.acceptedSpeakerSeparation)
        let speakerByID = Dictionary(
            uniqueKeysWithValues: result.assignments.map { ($0.segmentID, $0.speakerID) }
        )
        let even = Set(stride(from: 0, to: turnCount, by: 2)
            .compactMap { speakerByID[subtitles[$0].id] })
        let odd = Set(stride(from: 1, to: turnCount, by: 2)
            .compactMap { speakerByID[subtitles[$0].id] })
        #expect(even.count == 1, "one voice was split across speakers")
        #expect(odd.count == 1, "one voice was split across speakers")
        #expect(even != odd)
    }

    /// Every emitted id stays inside the cap and inside the slot table, for real
    /// audio and not only for the arithmetic above.
    @Test func analysisOnlyEmitsRenderableSpeakerIDs() async throws {
        let turnCount = 16
        let subtitles = Self.turnSubtitles(turnCount: turnCount)
        let audio = SpeakerDiarizationAudio(
            samples: Self.voiceSamples(pitches: [110, 165, 240, 320], turnCount: turnCount),
            sampleRate: Self.sampleRate,
            duration: Self.turnSeconds * Double(turnCount)
        )

        let result = try await OnDeviceSpeakerDiarizer.analyze(
            audio: audio,
            subtitles: subtitles
        )

        #expect(result.assignments.count == subtitles.count)
        #expect(result.speakerCount <= OnDeviceSpeakerDiarizer.maximumSpeakerCount)
        for assignment in result.assignments {
            #expect(
                SpeakerPresentation.slotIfKnown(for: assignment.speakerID) != nil,
                "emitted \(assignment.speakerID) has no slot to render it"
            )
        }
    }

    // MARK: - Fixtures

    private static let sampleRate = 16_000
    private static let turnSeconds: Double = 4
    private static let speechSeconds: Double = 2

    private static func turnSubtitles(turnCount: Int) -> [SubtitleSegment] {
        (0..<turnCount).map { turn in
            SubtitleSegment(
                index: turn + 1,
                start: Double(turn) * turnSeconds + 0.2,
                end: Double(turn) * turnSeconds + speechSeconds - 0.2,
                text: "Turn \(turn + 1)"
            )
        }
    }

    /// Round-robin voices with distinct pitch and distinct harmonic balance over
    /// a ducked chord bed, deterministic LCG noise and soft compression.
    private static func voiceSamples(pitches: [Double], turnCount: Int) -> [Int16] {
        let chords: [[Double]] = [
            [196.00, 246.94, 329.63],
            [220.00, 277.18, 349.23],
            [174.61, 220.00, 293.66],
            [246.94, 311.13, 415.30]
        ]
        let rate = Double(sampleRate)
        let totalSamples = Int(rate * turnSeconds) * turnCount
        var noiseState: UInt64 = 0x5EED_1234_ABCD_0001
        var samples: [Int16] = []
        samples.reserveCapacity(totalSamples)
        var voicePhase = 0.0
        for sampleIndex in 0..<totalSamples {
            let time = Double(sampleIndex) / rate
            let turn = Int(time / turnSeconds)
            let timeInTurn = time - Double(turn) * turnSeconds
            let speechActive = timeInTurn < speechSeconds
            let chord = chords[Int(time / 2) % chords.count]
            let musicLevel = 0.55 * (speechActive ? 0.6 : 1.0)
            var value = musicLevel
                * (0.5 * sin(2 * .pi * chord[0] * time)
                    + 0.35 * sin(2 * .pi * chord[1] * time)
                    + 0.28 * sin(2 * .pi * chord[2] * time))
            if speechActive {
                let voiceIndex = turn % pitches.count
                let pitch = pitches[voiceIndex] * (1 + 0.06 * sin(2 * .pi * 5 * time))
                voicePhase += 2 * .pi * pitch / rate
                let second = 0.5 - 0.08 * Double(voiceIndex)
                let third = 0.15 + 0.08 * Double(voiceIndex)
                let voice = sin(voicePhase)
                    + second * sin(2 * voicePhase)
                    + third * sin(3 * voicePhase)
                value += 0.55 * voice / 1.75
            }
            noiseState = noiseState &* 6364136223846793005 &+ 1442695040888963407
            let noise = Double((noiseState >> 33) & 0x7FFF_FFFF) / Double(0x7FFF_FFFF) * 2 - 1
            value += 0.12 * noise
            let compressed = tanh(value * 1.6) / 1.6
            samples.append(Int16(max(-1, min(1, compressed)) * 12_000))
        }
        return samples
    }

    /// Deterministic well-separated feature groups, interleaved so first
    /// appearance order is stable and no group is contiguous.
    private static func separatedVectors(
        groupCount: Int,
        perGroup: Int,
        spread: Double
    ) -> [[Double]] {
        let dimension = 8
        var state: UInt64 = 0x0BAD_C0DE_5EED_0001
        func next() -> Double {
            state = state &* 6364136223846793005 &+ 1442695040888963407
            return Double((state >> 33) & 0x7FFF_FFFF) / Double(0x7FFF_FFFF)
        }
        var vectors: [[Double]] = []
        vectors.reserveCapacity(groupCount * perGroup)
        for index in 0..<(groupCount * perGroup) {
            let group = index % groupCount
            let center = (0..<dimension).map { dim in
                dim == group % dimension ? 6.0 : Double(group) * 0.5
            }
            vectors.append(center.map { $0 + (next() - 0.5) * spread })
        }
        return vectors
    }
}
