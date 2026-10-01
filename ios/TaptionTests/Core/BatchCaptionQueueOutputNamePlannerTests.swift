import Foundation
import Testing
@testable import Taption

struct BatchCaptionQueueOutputNamePlannerTests {
    @Test func reservesOutputPairAndAdvancesBothNamesWhenEitherIsUnavailable() {
        let first = BatchCaptionQueueOutputNamePlanner.reserve(stem: "Interview", unavailable: [])
        #expect(first == BatchCaptionQueueOutputNames(
            srtFilename: "Interview.srt",
            movieFilename: "Interview_자막.mov"
        ))

        let blockedSubtitle = BatchCaptionQueueOutputNamePlanner.reserve(
            stem: "Interview",
            unavailable: ["INTERVIEW_자막.MOV"]
        )
        #expect(blockedSubtitle == BatchCaptionQueueOutputNames(
            srtFilename: "Interview (2).srt",
            movieFilename: "Interview_자막 (2).mov"
        ))

        let blockedSRT = BatchCaptionQueueOutputNamePlanner.reserve(
            stem: "Interview",
            unavailable: ["Interview.SRT"]
        )
        #expect(blockedSRT == BatchCaptionQueueOutputNames(
            srtFilename: "Interview (2).srt",
            movieFilename: "Interview_자막 (2).mov"
        ))
    }

    @Test func sanitizesPathSeparatorsAndControlCharactersAndUsesFallbackForEmptyStem() {
        let names = BatchCaptionQueueOutputNamePlanner.reserve(
            stem: "../Take\n\\One",
            unavailable: []
        )
        #expect(names.srtFilename == ".._Take__One.srt")
        #expect(names.movieFilename == ".._Take__One_자막.mov")

        let empty = BatchCaptionQueueOutputNamePlanner.reserve(stem: " / \n ", unavailable: [])
        #expect(empty.srtFilename == "Untitled.srt")
        #expect(empty.movieFilename == "Untitled_자막.mov")
    }

    @Test func advancesPastMultipleOccupiedPairsAndNormalizesUnicodeAndCase() {
        let result = BatchCaptionQueueOutputNamePlanner.reserve(
            stem: "Cafe\u{301}",
            unavailable: [
                "CAFÉ.SRT",
                "Café_자막 (2).MOV",
                "Café (3).srt"
            ]
        )

        #expect(result.srtFilename == "Café (4).srt")
        #expect(result.movieFilename == "Café_자막 (4).mov")
    }
}
