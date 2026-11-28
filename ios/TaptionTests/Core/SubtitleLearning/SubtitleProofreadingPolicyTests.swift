import Foundation
import Testing
@testable import Taption
import TaptionSubtitlePolicy

struct SubtitleProofreadingPolicyTests {
    @Test func mapsUTF16OffsetsAcrossKoreanEnglishAndRTLWords() throws {
        let korean = "어떻해 해야 할까요"
        let koreanRange = try #require(
            SubtitleProofreadingPolicy.wordRange(
                containingUTF16Offset: 2,
                in: korean
            )
        )
        #expect((korean as NSString).substring(with: koreanRange) == "어떻해")

        let english = "Fix teh caption"
        let englishOffset = (english as NSString).range(of: "teh").location + 1
        let englishRange = try #require(
            SubtitleProofreadingPolicy.wordRange(
                containingUTF16Offset: englishOffset,
                in: english
            )
        )
        #expect((english as NSString).substring(with: englishRange) == "teh")

        let rtl = "مرحبا بالعالم"
        let rtlOffset = (rtl as NSString).range(of: "بالعالم").location + 2
        let rtlRange = try #require(
            SubtitleProofreadingPolicy.wordRange(
                containingUTF16Offset: rtlOffset,
                in: rtl
            )
        )
        #expect((rtl as NSString).substring(with: rtlRange) == "بالعالم")
    }

    @Test func whitespacePunctuationAndEmojiDoNotRetargetAWord() {
        let text = "hello, 👨‍👩‍👧‍👦 world"
        let source = text as NSString
        #expect(
            SubtitleProofreadingPolicy.wordRange(
                containingUTF16Offset: source.range(of: ",").location,
                in: text
            ) == nil
        )
        #expect(
            SubtitleProofreadingPolicy.wordRange(
                containingUTF16Offset: source.range(of: "👨").location,
                in: text
            ) == nil
        )
        #expect(
            SubtitleProofreadingPolicy.wordRange(
                containingUTF16Offset: source.range(of: " ").location,
                in: text
            ) == nil
        )
    }

    @Test func deterministicKoreanCandidateAndExactRangeReplacementPreserveRest() throws {
        let text = "이렇게 하면 되요."
        let range = try #require(
            SubtitleProofreadingPolicy.wordRange(
                containingUTF16Offset: (text as NSString).range(of: "되요").location,
                in: text
            )
        )
        #expect(
            SubtitleProofreadingPolicy.deterministicWordSuggestions(for: "되요")
                == ["돼요"]
        )
        #expect(
            SubtitleProofreadingPolicy.replacingWord(
                in: text,
                range: range,
                with: "돼요"
            ) == "이렇게 하면 돼요."
        )
    }

    @Test func multilineUTF16RangeStaysOnTheTouchedWord() throws {
        let text = "첫 줄\nsecond line"
        let location = (text as NSString).range(of: "second").location + 3
        let range = try #require(
            SubtitleProofreadingPolicy.wordRange(
                containingUTF16Offset: location,
                in: text
            )
        )
        #expect((text as NSString).substring(with: range) == "second")
    }
}
