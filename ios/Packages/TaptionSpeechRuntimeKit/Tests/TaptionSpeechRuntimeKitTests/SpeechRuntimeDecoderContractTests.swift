import Testing
@testable import TaptionSpeechRuntimeKit

@Suite("Speech runtime decoder contract")
struct SpeechRuntimeDecoderContractTests {
    @Test("Decoding options clamp workers and preserve prompt policy")
    func decodingOptionAudit() {
        let options = SpeechRuntimeDecodingOptions(
            languageCode: "ko",
            workerCount: 0,
            promptTokens: [11, 12],
            wordTimestamps: true,
            firstTokenLogProbabilityThreshold: nil,
            timestampRulesSampleBegin: 7
        )
        let audit = SpeechRuntimeDecoder.decodingOptionAudit(options)

        #expect(audit.usePrefillPrompt)
        #expect(audit.promptTokenCount == 2)
        #expect(audit.firstTokenLogProbabilityThreshold == nil)
        #expect(audit.workerCount == 1)
        #expect(!audit.withoutTimestamps)
        #expect(audit.wordTimestamps)
    }

    @Test("Decoded values fail closed on invalid numeric input")
    func decodedValueNormalization() {
        let word = SpeechRuntimeWordTiming(
            text: "word",
            tokenIDs: [1],
            start: -.infinity,
            end: .nan,
            probability: 4
        )
        let segment = SpeechRuntimeDecodedSegment(
            start: -.infinity,
            end: .nan,
            text: "  ",
            averageLogProbability: .nan,
            noSpeechProbability: .infinity,
            wordTimings: [word],
            wordTokenCount: -1
        )

        #expect(word.start == 0)
        #expect(word.end == 0)
        #expect(word.probability == 1)
        #expect(segment.start == 0)
        #expect(segment.end == 0)
        #expect(segment.averageLogProbability == 0)
        #expect(segment.noSpeechProbability == 0)
        #expect(segment.wordTokenCount == 0)
        #expect(!segment.hasText)
    }
}
