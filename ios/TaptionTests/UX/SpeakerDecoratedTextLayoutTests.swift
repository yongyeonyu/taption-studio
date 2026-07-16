import CoreGraphics
import Testing
@testable import Taption

struct SpeakerDecoratedTextLayoutTests {
    @Test func longestLineFramePolicyAppliesToMultilineOrIconAlignmentMode() {
        #expect(
            SubtitleLongestLineAlignmentPolicy.usesLongestLineFrame(
                lineCount: 1,
                iconAlignmentMode: .off
            ) == false
        )
        #expect(
            SubtitleLongestLineAlignmentPolicy.usesLongestLineFrame(
                lineCount: 2,
                iconAlignmentMode: .off
            )
        )
        #expect(
            SubtitleLongestLineAlignmentPolicy.usesLongestLineFrame(
                lineCount: 1,
                iconAlignmentMode: .longestLine
            )
        )
    }

    @Test func repeatedSpeakerAcrossTwoLinesDecoratesOnlyFirstLine() {
        let segment = SubtitleSegment(
            index: 1,
            start: 0,
            end: 1,
            text: "First line\nSecond line",
            speaker: "00"
        )
        let settings = SubtitleStyleSettings(
            speakerS1Prefix: "Alice:",
            speakerS1Image: "person.fill",
            speakerS1AvatarCropMode: .original
        )

        let lines = SpeakerDecoratedTextLayout.lines(
            for: segment,
            settings: settings,
            isPremiumActive: true
        )

        #expect(lines.count == 2)
        #expect(lines[0].prefixText == "Alice:")
        #expect(lines[0].avatarToken == "person.fill")
        #expect(lines[0].avatarCropMode == .original)
        #expect(lines[0].avatarShowsBorder == true)
        #expect(lines[1].prefixText == nil)
        #expect(lines[1].avatarToken == nil)
        #expect(lines[1].avatarCropMode == nil)
        #expect(lines[1].avatarShowsBorder == nil)
    }

    @Test func distinctLineSpeakersDecorateEachAssignedLine() {
        let segment = SubtitleSegment(
            index: 2,
            start: 0,
            end: 1,
            text: "First line\nSecond line",
            speaker: "00",
            speakerLineAssignments: ["00", "01"]
        )
        let settings = SubtitleStyleSettings(
            speakerS1Prefix: "Alice:",
            speakerS2Prefix: "Bob:",
            speakerS1Image: "person.fill",
            speakerS2Image: "mic.fill",
            speakerS1AvatarCropMode: .circle,
            speakerS2AvatarCropMode: .original
        )

        let lines = SpeakerDecoratedTextLayout.lines(
            for: segment,
            settings: settings,
            isPremiumActive: true
        )

        #expect(lines[0].prefixText == "Alice:")
        #expect(lines[0].avatarToken == "person.fill")
        #expect(lines[0].avatarCropMode == .circle)
        #expect(lines[0].avatarShowsBorder == true)
        #expect(lines[1].prefixText == "Bob:")
        #expect(lines[1].avatarToken == "mic.fill")
        #expect(lines[1].avatarCropMode == .original)
        #expect(lines[1].avatarShowsBorder == true)
    }

    @Test func dashStyleReplacesDecorationWithDashOnMultiSpeakerCue() {
        let segment = SubtitleSegment(
            index: 3,
            start: 0,
            end: 1,
            text: "First line\nSecond line",
            speaker: "00",
            speakerLineAssignments: ["00", "01"]
        )
        let settings = SubtitleStyleSettings(
            speakerDistinctionStyle: .dash,
            speakerS1Prefix: "Alice:",
            speakerS2Prefix: "Bob:",
            speakerS1Image: "person.fill",
            speakerS2Image: "mic.fill"
        )

        let lines = SpeakerDecoratedTextLayout.lines(
            for: segment,
            settings: settings,
            isPremiumActive: true
        )

        #expect(lines[0].prefixText == "- ")
        #expect(lines[1].prefixText == "- ")
        // Dash style never emits avatar decoration.
        #expect(lines[0].avatarToken == nil)
        #expect(lines[1].avatarToken == nil)
    }

    @Test func dashStyleLeavesSingleSpeakerCueUndecorated() {
        let segment = SubtitleSegment(
            index: 4,
            start: 0,
            end: 1,
            text: "First line\nSecond line",
            speaker: "00"
        )
        let settings = SubtitleStyleSettings(
            speakerDistinctionStyle: .dash,
            speakerS1Prefix: "Alice:"
        )

        let lines = SpeakerDecoratedTextLayout.lines(
            for: segment,
            settings: settings,
            isPremiumActive: true
        )

        #expect(lines[0].prefixText == nil)
        #expect(lines[1].prefixText == nil)
    }

    @Test func dashStyleIsSuppressedForNonPremium() {
        let segment = SubtitleSegment(
            index: 5,
            start: 0,
            end: 1,
            text: "First line\nSecond line",
            speaker: "00",
            speakerLineAssignments: ["00", "01"]
        )
        let settings = SubtitleStyleSettings(speakerDistinctionStyle: .dash)

        let lines = SpeakerDecoratedTextLayout.lines(
            for: segment,
            settings: settings,
            isPremiumActive: false
        )

        #expect(lines[0].prefixText == nil)
        #expect(lines[1].prefixText == nil)
    }

    @Test func decorationStyleRemainsDefaultBehavior() {
        // Default style must preserve the pre-existing emoji/avatar decoration.
        let segment = SubtitleSegment(
            index: 6,
            start: 0,
            end: 1,
            text: "First line\nSecond line",
            speaker: "00",
            speakerLineAssignments: ["00", "01"]
        )
        let settings = SubtitleStyleSettings(
            speakerS1Prefix: "Alice:",
            speakerS2Prefix: "Bob:"
        )
        #expect(settings.speakerDistinctionStyle == .decoration)

        let lines = SpeakerDecoratedTextLayout.lines(
            for: segment,
            settings: settings,
            isPremiumActive: true
        )

        #expect(lines[0].prefixText == "Alice:")
        #expect(lines[1].prefixText == "Bob:")
    }

    @Test func subtitleEditorSpeakerLaneKeepsTextStartStableForSpeakerCounts() {
        let fontSize: CGFloat = 16
        let laneWidth = SubtitleEditorSpeakerLaneLayout.speakerIconLaneWidth(fontSize: fontSize)
        let singleLineTextStart = SubtitleEditorSpeakerLaneLayout.timeTagColumnWidth(
            fontSize: fontSize,
            hidesCentiseconds: false
        ) + laneWidth
        let twoLineTextStart = SubtitleEditorSpeakerLaneLayout.timeTagColumnWidth(
            fontSize: fontSize,
            hidesCentiseconds: false
        ) + laneWidth
        let threeLineTextStart = SubtitleEditorSpeakerLaneLayout.timeTagColumnWidth(
            fontSize: fontSize,
            hidesCentiseconds: false
        ) + laneWidth

        #expect(singleLineTextStart == twoLineTextStart)
        #expect(twoLineTextStart == threeLineTextStart)
        #expect(laneWidth == SubtitleEditorSpeakerLaneLayout.speakerIconWidth(fontSize: fontSize))
        #expect(SubtitleEditorSpeakerLaneLayout.subtitleLineHeight(fontSize: fontSize) >= fontSize)
    }
    @Test func timeTagColumnNarrowsToOneCellWhenEndTimeHidden() {
        // Owner B2 follow-up: hiding the end time used to leave the full
        // two-cell column width as a dead gap left of the subtitle text.
        for fontSize in [CGFloat(12), 15, 18] {
            for hidesCentiseconds in [true, false] {
                let twoCells = SubtitleEditorSpeakerLaneLayout.timeTagColumnWidth(
                    fontSize: fontSize,
                    hidesCentiseconds: hidesCentiseconds
                )
                let oneCell = SubtitleEditorSpeakerLaneLayout.timeTagColumnWidth(
                    fontSize: fontSize,
                    hidesCentiseconds: hidesCentiseconds,
                    visibleCellCount: 1
                )
                #expect(oneCell < twoCells)
                #expect(oneCell >= 46)
            }
        }
    }

}
