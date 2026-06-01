import Testing
@testable import iPadSubtitleEditor

struct SpeakerDecoratedTextLayoutTests {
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
}
