import Foundation
import Testing
import TaptionSubtitlePolicy

struct SubtitleProofreadingPolicyTests {
    @Test func validationRejectsOutOfBoundsRangesWithoutAddingTheirEndpoints() {
        let text = "hello world"
        let valid = NSRange(location: 0, length: 5)
        #expect(SubtitleProofreadingPolicy.wordRange(validating: valid, in: text) == valid)
        for range in [NSRange(location: 1, length: Int.max),
                      NSRange(location: Int.max - 1, length: 10),
                      NSRange(location: NSNotFound, length: 1),
                      NSRange(location: 11, length: 1)] {
            #expect(SubtitleProofreadingPolicy.wordRange(validating: range, in: text) == nil)
        }
    }

    @Test func singleWordLookupAgreesWithFullTokenizationAcrossUnicodeOffsets() {
        let text = "Hello 👋🏽 한글 자막 123, café!"
        let words = SubtitleProofreadingPolicy.wordRanges(in: text)
        for offset in 0..<(text as NSString).length {
            let expected = words.first { NSLocationInRange(offset, $0) }
            let result = SubtitleProofreadingPolicy.wordRange(containingUTF16Offset: offset, in: text)
            #expect(result == expected)
        }
    }
}
