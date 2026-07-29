import Testing
@testable import Taption

struct SpeakerPresentationTests {
    @Test func defaultSpeakerSlotsMatchDesktopPalette() {
        #expect(SpeakerPresentation.slots.map(\.id) == ["00", "01", "02", "03"])
        #expect(SpeakerPresentation.slots.map(\.name) == ["Speaker 1", "Speaker 2", "Speaker 3", "Speaker 4"])
        #expect(SpeakerPresentation.slots.map(\.colorHex) == ["#579DFF", "#75C76B", "#FF9F2F", "#D682FF"])
    }

    @Test func normalizesDesktopSpeakerLabels() {
        #expect(SpeakerPresentation.normalizedID(nil) == nil)
        #expect(SpeakerPresentation.normalizedID("00") == "00")
        #expect(SpeakerPresentation.normalizedID("spk2") == "01")
        #expect(SpeakerPresentation.normalizedID("Speaker 3") == "02")
    }

    @Test func nextSpeakerCyclesThroughVisibleSlots() {
        #expect(SpeakerPresentation.nextSpeakerID(after: nil) == "01")
        #expect(SpeakerPresentation.nextSpeakerID(after: "00") == "01")
        #expect(SpeakerPresentation.nextSpeakerID(after: "01") == "02")
        // Owner 2026-07-29: the cycle used to wrap here, so a row the engine put
        // on S4 jumped to S2 on the first badge tap and S4 was unreachable.
        #expect(SpeakerPresentation.nextSpeakerID(after: "02") == "03")
        #expect(SpeakerPresentation.nextSpeakerID(after: "03") == "00")
    }

    @Test func nextLineSpeakerCyclesThroughEverySlotAndNone() {
        #expect(SpeakerPresentation.nextLineSpeakerID(after: nil) == "00")
        #expect(SpeakerPresentation.nextLineSpeakerID(after: "00") == "01")
        #expect(SpeakerPresentation.nextLineSpeakerID(after: "01") == "02")
        #expect(SpeakerPresentation.nextLineSpeakerID(after: "02") == "03")
        #expect(SpeakerPresentation.nextLineSpeakerID(after: "03") == nil)
    }
}
