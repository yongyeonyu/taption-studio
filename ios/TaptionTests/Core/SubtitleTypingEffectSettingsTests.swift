import Foundation
import Testing
@testable import Taption

/// JAM1125A01: the typing effect is keyed by line id, never changes the
/// caption, and preview and SRT use the same states.
struct SubtitleTypingEffectSettingsTests {
    private let lineID = UUID(uuidString: "00000000-0000-0000-0000-0000000000A1")!
    private let otherID = UUID(uuidString: "00000000-0000-0000-0000-0000000000B2")!

    private func line(_ text: String = "표현을", start: Double = 1, end: Double = 3) -> SubtitleSegment {
        SubtitleSegment(id: lineID, index: 1, start: start, end: end, text: text, speaker: "A")
    }

    @Test func settingsRoundTripAndOldDocumentsDecodeAsEmpty() throws {
        let settings = SubtitleTypingEffectSettings.empty.setting(lineID, enabled: true).withSpeed(1.5)
        let data = try JSONEncoder().encode(settings)
        #expect(try JSONDecoder().decode(SubtitleTypingEffectSettings.self, from: data) == settings)
        let old = try JSONDecoder().decode(SubtitleTypingEffectSettings.self, from: Data("{}".utf8))
        #expect(old == .empty)
    }

    @Test func speedIsClampedAndIdsAreOrderIndependent() {
        let a = SubtitleTypingEffectSettings(lineIDs: [lineID, otherID], speed: 99)
        let b = SubtitleTypingEffectSettings(lineIDs: [otherID, lineID, lineID], speed: 3)
        #expect(a == b)
        #expect(SubtitleTypingEffectSettings(lineIDs: [], speed: .nan).speed == 1)
    }

    @Test func speedPresetsAreDistinctInRangeAndMatchBack() {
        let speeds = SubtitleTypingEffectSpeedPreset.allCases.map(\.speed)
        #expect(speeds == speeds.sorted())
        #expect(Set(speeds).count == speeds.count)
        for preset in SubtitleTypingEffectSpeedPreset.allCases {
            #expect(SubtitleTypingEffectSettings.speedRange.contains(preset.speed))
            let stored = SubtitleTypingEffectSettings.empty.withSpeed(preset.speed).speed
            #expect(SubtitleTypingEffectSpeedPreset.matching(stored) == preset)
        }
        #expect(SubtitleTypingEffectSpeedPreset.matching(SubtitleTypingEffectSettings.empty.speed) == .normal)
        #expect(SubtitleTypingEffectSpeedPreset.matching(1.2) == nil)
    }

    @Test func pruningDropsDeletedLines() {
        let settings = SubtitleTypingEffectSettings(lineIDs: [lineID, otherID], speed: 1)
        #expect(settings.pruned(to: [line()]).lineIDs == [lineID])
    }

    @Test func lineWithoutTheEffectShowsItsTextUnchanged() {
        let text = SubtitleTypingEffectPresentation.displayedText(
            for: line(), at: 1.01, fps: 30, settings: .empty
        )
        #expect(text == "표현을")
    }

    @Test func previewShowsTheTypingStateForTheFrame() {
        let settings = SubtitleTypingEffectSettings.empty.setting(lineID, enabled: true)
        let segment = line()
        #expect(SubtitleTypingEffectPresentation.displayedText(for: segment, at: 1.0, fps: 30, settings: settings) == "ㅍ")
        #expect(SubtitleTypingEffectPresentation.displayedText(for: segment, at: 2.99, fps: 30, settings: settings) == "표현을")
        // The caption itself is never rewritten.
        #expect(segment.text == "표현을")
    }

    @Test func exportExpandsOnlySelectedLinesAndCoversTheirTimeExactly() {
        let other = SubtitleSegment(id: otherID, index: 2, start: 3, end: 4, text: "그대로")
        let settings = SubtitleTypingEffectSettings.empty.setting(lineID, enabled: true)
        let rows = SubtitleTypingEffectPresentation.expandedForExport([line(), other], fps: 30, settings: settings)
        let typed = rows.dropLast()
        #expect(typed.map(\.text) == ["ㅍ", "표", "푷", "표혀", "표현", "표현ㅇ", "표현으", "표현을"])
        #expect(typed.first?.start == 1)
        #expect(typed.last?.end == 3)
        #expect(typed.last?.id == lineID)
        for (a, b) in zip(typed, typed.dropFirst()) {
            #expect(abs(a.end - b.start) < 1e-9)
        }
        #expect(Set(typed.map(\.id)).count == typed.count)
        #expect(typed.allSatisfy { $0.speaker == "A" })
        #expect(rows.last == other)
    }

    @Test func expansionIsDeterministic() {
        let settings = SubtitleTypingEffectSettings.empty.setting(lineID, enabled: true)
        let first = SubtitleTypingEffectPresentation.expandedForExport([line()], fps: 24, settings: settings)
        let second = SubtitleTypingEffectPresentation.expandedForExport([line()], fps: 24, settings: settings)
        #expect(first == second)
    }

    @Test func srtOfTheExpandedRowsIsCumulative() {
        let settings = SubtitleTypingEffectSettings.empty.setting(lineID, enabled: true)
        let rows = SubtitleTypingEffectPresentation.expandedForExport([line("가나")], fps: 30, settings: settings)
        let srt = SRTFormatter.format(rows)
        #expect(srt.hasPrefix("1\n00:00:01,000 --> "))
        #expect(srt.contains("\nㄱ\n"))
        #expect(srt.contains("\n가나"))
        #expect(srt.components(separatedBy: "\n\n").count == 4)
    }
}
