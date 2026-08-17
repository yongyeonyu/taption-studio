import Testing
@testable import Taption

struct SubtitleTimeEditingTests {
    @Test func formatsShortAndLongTimesAsMinuteSecondCentiseconds() {
        #expect(SubtitleTimeEditing.displayString(for: 65) == "01:05.00")
        #expect(SubtitleTimeEditing.displayString(for: 83.219) == "01:23.22")
        #expect(SubtitleTimeEditing.displayString(for: 3723.5) == "62:03.50")
        #expect(SubtitleTimeEditing.displayString(for: 83.219, includesCentiseconds: false) == "01:23")
    }

    @Test func parsesMinuteSecondCentisecondAndHourInputs() {
        #expect(SubtitleTimeEditing.parse("01:05.00") == 65)
        #expect(abs((SubtitleTimeEditing.parse("01:23.22") ?? 0) - 83.22) < 0.0001)
        #expect(SubtitleTimeEditing.parse("01:02:03") == 3723)
        #expect(SubtitleTimeEditing.parse("01:02:03.5") == 3723.5)
        #expect(SubtitleTimeEditing.parse("not a time") == nil)
        #expect(SubtitleTimeEditing.parse("-00:01.50") == -1.5)
        #expect(SubtitleTimeEditing.parse("frame:-45", fps: 30) == -1.5)
    }

    @Test func signedFrameFormattingAndConversionRoundTrips() {
        #expect(SubtitleTimeEditing.displayString(for: -65.25) == "-01:05.25")
        #expect(SubtitleTimeEditing.frameInputString(-17) == "frame:-17")
        #expect(SubtitleTimeEditing.signedFrame(for: -1.5, fps: 30) == -45)
        #expect(SubtitleTimeEditing.signedTime(for: -45, fps: 30) == -1.5)
    }

    @Test func splitsAndComposesCentiseconds() {
        let split = SubtitleTimeEditing.split(3723.5)
        #expect(split.minutes == 62)
        #expect(split.seconds == 3)
        #expect(split.centiseconds == 50)

        let composed = SubtitleTimeEditing.time(from: split)
        #expect(abs(composed - 3723.5) < 0.0001)

        let clamped = SubtitleTimeEditing.components(minutes: 1, seconds: 125, centiseconds: 142)
        #expect(clamped.minutes == 3)
        #expect(clamped.seconds == 6)
        #expect(clamped.centiseconds == 42)
    }
}
