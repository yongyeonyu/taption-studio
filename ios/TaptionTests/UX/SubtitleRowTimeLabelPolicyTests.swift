import Testing
@testable import Taption

struct SubtitleRowTimeLabelPolicyTests {
    private let fps = 30.0

    @Test func ClockFormatMatchesTheExistingClockFormatter() {
        let text = SubtitleRowTimeLabelPolicy.label(
            forSeconds: 1.0,
            fps: fps,
            format: .clock,
            includesCentiseconds: true
        )

        #expect(text == SubtitleTimeEditing.displayString(for: 1.0, includesCentiseconds: true))
    }

    @Test func FrameFormatRendersTheAbsoluteFrameNumber() {
        let text = SubtitleRowTimeLabelPolicy.label(
            forSeconds: 1.0,
            fps: fps,
            format: .frame,
            includesCentiseconds: true
        )

        #expect(text == "30")
    }

    @Test func BothCellsShowWhenStartAndEndEnabled() {
        let display = SubtitleRowTimeLabelPolicy.display(
            startSeconds: 1.0,
            endSeconds: 2.0,
            fps: fps,
            showsStart: true,
            showsEnd: true,
            format: .frame,
            includesCentiseconds: true
        )

        #expect(display.startText == "30")
        #expect(display.endText == "60")
        #expect(display.showsDivider)
        #expect(display.showsAnyLabel)
    }

    @Test func StartOnlyHidesTheEndCell() {
        let display = SubtitleRowTimeLabelPolicy.display(
            startSeconds: 1.0,
            endSeconds: 2.0,
            fps: fps,
            showsStart: true,
            showsEnd: false,
            format: .clock,
            includesCentiseconds: false
        )

        #expect(display.startText == "00:01")
        #expect(display.endText == nil)
        #expect(!display.showsDivider)
        #expect(display.showsAnyLabel)
    }

    @Test func HidingStartCascadesTheEndCellOff() {
        let display = SubtitleRowTimeLabelPolicy.display(
            startSeconds: 1.0,
            endSeconds: 2.0,
            fps: fps,
            showsStart: false,
            showsEnd: true,
            format: .clock,
            includesCentiseconds: true
        )

        #expect(display.startText == nil)
        #expect(display.endText == nil)
        #expect(!display.showsAnyLabel)
    }
}
