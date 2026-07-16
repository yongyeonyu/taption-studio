import Foundation
import Testing
@testable import Taption

struct TTSProsodyAnnotatorTests {
    @Test func splitsSentencesAndClassifiesTerminalPunctuation() {
        let sentences = TTSProsodyAnnotator.sentences(in: "Hello there. How are you? Great!")
        #expect(sentences.count == 3)
        #expect(sentences[0].kind == .statement)
        #expect(sentences[1].kind == .question)
        #expect(sentences[2].kind == .exclamation)
        #expect(sentences[1].text == "How are you?")
    }

    @Test func recognizesFullWidthCJKPunctuation() {
        let sentences = TTSProsodyAnnotator.sentences(in: "안녕하세요。 잘 지내요？")
        #expect(sentences.count == 2)
        #expect(sentences[0].kind == .statement)
        #expect(sentences[1].kind == .question)
    }

    @Test func asciiTripleDotAndEllipsisAreTrailing() {
        #expect(TTSProsodyAnnotator.sentences(in: "well...").first?.kind == .trailing)
        #expect(TTSProsodyAnnotator.sentences(in: "well\u{2026}").first?.kind == .trailing)
    }

    @Test func mixedTerminalRunTakesQuestionOverExclamation() {
        // "?!" collapses to a single boundary; question wins by precedence.
        let sentences = TTSProsodyAnnotator.sentences(in: "Really?!")
        #expect(sentences.count == 1)
        #expect(sentences[0].kind == .question)
    }

    @Test func trailingTextWithoutPunctuationIsAStatement() {
        let sentences = TTSProsodyAnnotator.sentences(in: "no terminal punctuation here")
        #expect(sentences.count == 1)
        #expect(sentences[0].kind == .statement)
    }

    @Test func questionRaisesPitchRelativeToStatement() {
        #expect(TTSSentenceKind.question.profile.pitchMultiplier > TTSSentenceKind.statement.profile.pitchMultiplier)
        #expect(TTSSentenceKind.trailing.profile.postUtteranceDelay > TTSSentenceKind.statement.profile.postUtteranceDelay)
    }

    @Test func annotatedRequestsApplyProfileToBase() {
        let base = TTSSynthesisRequest(text: "", voiceID: "v1", languageBCP47: "en-US", rate: 0.5, pitchMultiplier: 1.0)
        let requests = TTSProsodyAnnotator.annotatedRequests(text: "Hi. Really?", base: base)
        #expect(requests.count == 2)
        #expect(requests[0].voiceID == "v1")
        // The question keeps a higher pitch than the statement.
        #expect(requests[1].pitchMultiplier > requests[0].pitchMultiplier)
    }

    @Test func emptyTextYieldsNoRequests() {
        let base = TTSSynthesisRequest(text: "seed")
        #expect(TTSProsodyAnnotator.annotatedRequests(text: "   ", base: base).isEmpty)
    }
}
