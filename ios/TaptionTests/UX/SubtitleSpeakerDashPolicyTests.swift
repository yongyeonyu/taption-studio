import Foundation
import Testing
@testable import Taption

struct SubtitleSpeakerDashPolicyTests {
    @Test func singleSpeakerCueGetsNoDash() {
        let prefixes = SubtitleSpeakerDashPolicy.dashPrefixes(forLineSpeakerIDs: ["00", "00"])
        #expect(prefixes == [nil, nil])
        #expect(SubtitleSpeakerDashPolicy.hasMultipleSpeakers(["00", "00"]) == false)
    }

    @Test func twoSpeakerCueDashesEachSpeakerTurn() {
        let prefixes = SubtitleSpeakerDashPolicy.dashPrefixes(forLineSpeakerIDs: ["00", "01"])
        #expect(prefixes == ["- ", "- "])
        #expect(SubtitleSpeakerDashPolicy.hasMultipleSpeakers(["00", "01"]))
    }

    @Test func dashMarksOnlyTheFirstLineOfEachSpeakerRun() {
        // Speaker A holds two lines, then speaker B — only the run starts are dashed.
        let prefixes = SubtitleSpeakerDashPolicy.dashPrefixes(
            forLineSpeakerIDs: ["00", "00", "01"]
        )
        #expect(prefixes == ["- ", nil, "- "])
    }

    @Test func nilSpeakerLinesAreNeverDashedButStillCountTowardTheCue() {
        // A leading unassigned line, then two distinct speakers.
        let prefixes = SubtitleSpeakerDashPolicy.dashPrefixes(
            forLineSpeakerIDs: [nil, "00", "01"]
        )
        #expect(prefixes == [nil, "- ", "- "])
    }

    @Test func aBackToBackAlternationDashesEveryTurn() {
        let prefixes = SubtitleSpeakerDashPolicy.dashPrefixes(
            forLineSpeakerIDs: ["00", "01", "00"]
        )
        #expect(prefixes == ["- ", "- ", "- "])
    }

    @Test func emptyAndAllNilInputsProduceNoDashes() {
        #expect(SubtitleSpeakerDashPolicy.dashPrefixes(forLineSpeakerIDs: []) == [])
        #expect(
            SubtitleSpeakerDashPolicy.dashPrefixes(forLineSpeakerIDs: [nil, nil]) == [nil, nil]
        )
        #expect(SubtitleSpeakerDashPolicy.hasMultipleSpeakers([nil, nil]) == false)
    }
}
