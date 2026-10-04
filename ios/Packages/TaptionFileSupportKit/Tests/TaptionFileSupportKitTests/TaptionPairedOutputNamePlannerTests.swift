import Testing
import TaptionFileSupportKit

struct TaptionPairedOutputNamePlannerTests {
    private func reserve(_ stem: String, occupied: Set<String> = []) -> TaptionPairedOutputNamePlanner.Names {
        TaptionPairedOutputNamePlanner.reserve(stem: stem, firstExtension: "srt",
            secondStemSuffix: "_자막", secondExtension: "mov", unavailable: occupied)
    }

    @Test func pairSharesCollisionSuffixWhenEitherOutputExists() {
        let plain = reserve("Interview")
        #expect(plain.first == "Interview.srt" && plain.second == "Interview_자막.mov")
        let occupied = reserve("Interview", occupied: ["INTERVIEW_자막.MOV"])
        #expect(occupied.first == "Interview (2).srt" && occupied.second == "Interview_자막 (2).mov")
        #expect(plain != occupied)
    }

    @Test func separatorsControlsAndEmptyStemCannotEscapeDirectory() {
        let names = reserve("../Take\n\\One")
        #expect(names.first == ".._Take__One.srt")
        #expect(names.second == ".._Take__One_자막.mov")
        for stem in [" / \n ", ".", "..", ""] { #expect(reserve(stem).first == "Untitled.srt") }
    }

    @Test func unicodeAndCaseCollisionsAdvancePastBothOutputNames() {
        let names = reserve("Cafe\u{301}", occupied: ["CAFÉ.SRT", "Café_자막 (2).MOV", "Café (3).srt"])
        #expect(names.first == "Café (4).srt" && names.second == "Café_자막 (4).mov")
    }

    @Test func untrustedFormatComponentsStayWithinOneFilename() {
        let names = TaptionPairedOutputNamePlanner.reserve(stem: "clip", firstExtension: "../srt",
            secondStemSuffix: "/../sub", secondExtension: "\\mov\n", unavailable: [])
        for name in [names.first, names.second] {
            #expect(!name.contains("/") && !name.contains("\\") && !name.contains("\n"))
        }
    }
}
