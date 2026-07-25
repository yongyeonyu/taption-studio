import Foundation
import Testing
@testable import Taption

struct SpeakerDiarizationTests {
    @Test func videoAnalysisPopupIncludesSpeakerRecognitionTab() {
        #expect(WaveformVADRunPopupView.Tab.allCases.contains(.speaker))
    }

    @Test func deterministicClusterSeparatesTwoAcousticGroups() {
        let vectors = [
            [1.0, 0.0, 0.1],
            [0.9, 0.1, 0.0],
            [1.1, -0.1, 0.1],
            [-1.0, 0.0, -0.1],
            [-0.9, -0.1, 0.0],
            [-1.1, 0.1, -0.1]
        ]

        let result = OnDeviceSpeakerDiarizer.clusterForTesting(
            vectors: vectors,
            maximumSpeakers: 2
        )

        #expect(result.labels == [0, 0, 0, 1, 1, 1])
        #expect(result.score >= OnDeviceSpeakerDiarizer.minimumAcceptedClusterScore)
    }

    @Test func acousticFrameFeatureIsFiniteAndEnergyIndependent() throws {
        let quiet = sineWave(sampleCount: 1_280, amplitude: 2_000, cycles: 20)
        let loud = sineWave(sampleCount: 1_280, amplitude: 12_000, cycles: 20)
        let quietFeature = try #require(OnDeviceSpeakerDiarizer.frameFeatureVector(quiet[...]))
        let loudFeature = try #require(OnDeviceSpeakerDiarizer.frameFeatureVector(loud[...]))

        #expect(quietFeature.count == loudFeature.count)
        let quietIsFinite = quietFeature.allSatisfy { $0.isFinite }
        let loudIsFinite = loudFeature.allSatisfy { $0.isFinite }
        #expect(quietIsFinite)
        #expect(loudIsFinite)
        // Only the explicit log-energy dimension should materially change when
        // the same voice shape gets louder.
        let shapeDelta = zip(quietFeature.dropFirst(), loudFeature.dropFirst())
            .map { abs($0 - $1) }
            .max() ?? 0
        #expect(shapeDelta < 0.02)
    }

    @Test func subtitleUsesSpeakerWithLargestAccumulatedWindowOverlap() {
        let label = OnDeviceSpeakerDiarizer.speakerLabelForTesting(
            start: 0.8,
            end: 3.8,
            windows: [
                (start: 0.0, end: 1.0, label: 0),
                (start: 0.8, end: 2.3, label: 1),
                (start: 1.3, end: 2.8, label: 1),
                (start: 2.8, end: 4.3, label: 0)
            ]
        )

        #expect(label == 1)
    }

    @Test func existingSpeakerAssignmentsAnchorClusterNumbers() {
        let speakerThree = SubtitleSegment(
            index: 1,
            start: 0,
            end: 1.4,
            text: "Known voice",
            speaker: "02"
        )
        let speakerOne = SubtitleSegment(
            index: 2,
            start: 2,
            end: 3.4,
            text: "Another known voice",
            speaker: "00"
        )

        let mapping = OnDeviceSpeakerDiarizer.anchoredSpeakerIDMappingForTesting(
            windows: [
                (start: 0, end: 1.5, label: 0),
                (start: 2, end: 3.5, label: 1),
                (start: 4, end: 5.5, label: 2)
            ],
            subtitles: [speakerThree, speakerOne]
        )

        #expect(mapping[0] == 2)
        #expect(mapping[1] == 0)
        #expect(mapping[2] == 1)
    }

    /// Owner decision (2026-07-25): this pair used to become one merged two-line
    /// caption, which stretched the kept row's end and deleted a row. The new
    /// contract keeps both rows and both time ranges untouched.
    @Test func adjacentDifferentSpeakersStayTwoRowsWithUntouchedTiming() {
        let first = SubtitleSegment(
            index: 10,
            start: 0,
            end: 0.9,
            text: "Would you like it iced?"
        )
        let second = SubtitleSegment(
            index: 20,
            start: 1.0,
            end: 1.3,
            text: "Yes, please."
        )

        let result = SpeakerDiarizationSubtitleAssembler.apply(
            assignments: [
                SpeakerDiarizationAssignment(segmentID: first.id, speakerID: "00"),
                SpeakerDiarizationAssignment(segmentID: second.id, speakerID: "01")
            ],
            to: [first, second]
        )

        #expect(result.subtitles.count == 2)
        #expect(result.subtitles.map(\.id) == [first.id, second.id])
        #expect(result.subtitles.map(\.index) == [10, 20])
        #expect(result.subtitles.map(\.start) == [0, 1.0])
        #expect(result.subtitles.map(\.end) == [0.9, 1.3])
        #expect(result.subtitles.map(\.text) == ["Would you like it iced?", "Yes, please."])
        #expect(result.subtitles.map(\.speaker) == ["00", "01"])
        #expect(result.twoLineDialogueCount == 0)
    }

    @Test func sameSpeakerRowsKeepTheirTimingAndCount() {
        let first = SubtitleSegment(index: 1, start: 0, end: 0.9, text: "One")
        let second = SubtitleSegment(index: 2, start: 1.0, end: 1.3, text: "Two")

        let result = SpeakerDiarizationSubtitleAssembler.apply(
            assignments: [
                SpeakerDiarizationAssignment(segmentID: first.id, speakerID: "00"),
                SpeakerDiarizationAssignment(segmentID: second.id, speakerID: "00")
            ],
            to: [first, second]
        )

        #expect(result.subtitles.count == 2)
        #expect(result.subtitles.map(\.text) == ["One", "Two"])
        #expect(result.subtitles.map(\.speaker) == ["00", "00"])
        #expect(result.subtitles.map(\.start) == [0, 1.0])
        #expect(result.subtitles.map(\.end) == [0.9, 1.3])
    }

    /// A caption the author already wrote as two dialogue lines keeps its exact
    /// text and gains only the per-line attribution.
    @Test func alreadyTwoLineDialogueCaptionGainsLineAssignmentsWithoutTextEdit() {
        let segment = SubtitleSegment(
            index: 1,
            start: 0,
            end: 2,
            text: "- First turn\n- Second turn"
        )

        let result = SpeakerDiarizationSubtitleAssembler.apply(
            assignments: [
                SpeakerDiarizationAssignment(segmentID: segment.id, speakerID: "00")
            ],
            to: [segment]
        )

        #expect(result.subtitles[0].text == "- First turn\n- Second turn")
        #expect(result.subtitles[0].speakerLineAssignments == ["00", "01"])
        #expect(result.subtitles[0].start == 0)
        #expect(result.subtitles[0].end == 2)
        #expect(result.twoLineDialogueCount == 1)
    }

    /// The single-line "- A - B" form is left exactly as written: splitting it
    /// onto two lines would edit the owner's text.
    @Test func singleLineInlineTurnCaptionKeepsItsTextUnsplit() {
        let segment = SubtitleSegment(
            index: 1,
            start: 0,
            end: 2,
            text: "- First turn - Second turn"
        )

        let result = SpeakerDiarizationSubtitleAssembler.apply(
            assignments: [
                SpeakerDiarizationAssignment(segmentID: segment.id, speakerID: "00")
            ],
            to: [segment]
        )

        #expect(result.subtitles.count == 1)
        #expect(result.subtitles[0].text == "- First turn - Second turn")
        #expect(result.subtitles[0].speaker == "00")
        #expect(result.twoLineDialogueCount == 0)
    }

    @Test func gapRowsAreNeverAttributedOrReordered() {
        let first = SubtitleSegment(index: 1, start: 0, end: 1, text: "One")
        let gap = SubtitleSegment(index: 2, start: 1, end: 3, text: "", isGap: true)
        let second = SubtitleSegment(index: 3, start: 3, end: 4, text: "Two")

        let result = SpeakerDiarizationSubtitleAssembler.apply(
            assignments: [
                SpeakerDiarizationAssignment(segmentID: first.id, speakerID: "00"),
                SpeakerDiarizationAssignment(segmentID: second.id, speakerID: "01")
            ],
            to: [first, gap, second]
        )

        #expect(result.subtitles.count == 3)
        #expect(result.subtitles.map(\.id) == [first.id, gap.id, second.id])
        #expect(result.subtitles[1] == gap)
        #expect(result.twoLineDialogueCount == 0)
    }

    /// Unsorted input must come back in the caller's own order: the assembler no
    /// longer sorts, because sorting existed only to find merge neighbours.
    @Test func inputOrderIsPreservedEvenWhenUnsorted() {
        let later = SubtitleSegment(index: 2, start: 5, end: 6, text: "Later")
        let earlier = SubtitleSegment(index: 1, start: 0, end: 1, text: "Earlier")

        let result = SpeakerDiarizationSubtitleAssembler.apply(
            assignments: [
                SpeakerDiarizationAssignment(segmentID: later.id, speakerID: "01"),
                SpeakerDiarizationAssignment(segmentID: earlier.id, speakerID: "00")
            ],
            to: [later, earlier]
        )

        #expect(result.subtitles.map(\.id) == [later.id, earlier.id])
        #expect(result.subtitles.map(\.speaker) == ["01", "00"])
    }

    private func sineWave(
        sampleCount: Int,
        amplitude: Double,
        cycles: Double
    ) -> [Int16] {
        (0..<sampleCount).map { index in
            let phase = Double(index) / Double(sampleCount) * cycles * 2 * Double.pi
            return Int16(clamping: Int((sin(phase) * amplitude).rounded()))
        }
    }
}
