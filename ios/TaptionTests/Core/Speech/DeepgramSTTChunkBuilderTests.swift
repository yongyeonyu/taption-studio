import Foundation
import Testing
@testable import Taption

/// The Deepgram route must hand the existing caption mapper the same shapes the
/// Apple route does, with absolute media timestamps and an honest source label.
struct DeepgramSTTChunkBuilderTests {
    private func responseData(
        utterances: String?,
        words: String
    ) -> Data {
        let utterancesPart = utterances.map { ",\"utterances\":\($0)" } ?? ""
        let json = """
        {
          "metadata": {"request_id": "req-1", "duration": 12.5},
          "results": {
            "channels": [
              {"alternatives": [{"transcript": "hello", "confidence": 0.9, "words": \(words)}]}
            ]\(utterancesPart)
          }
        }
        """
        return Data(json.utf8)
    }

    @Test func utteranceBecomesOneCaptionChunkWithAbsoluteTimes() throws {
        let words = """
        [
          {"word": "안녕", "punctuated_word": "안녕", "start": 1.0, "end": 1.4, "confidence": 0.98, "language": "ko"},
          {"word": "hello", "punctuated_word": "hello", "start": 1.4, "end": 2.0, "confidence": 0.95, "language": "en"}
        ]
        """
        let utterances = """
        [
          {"transcript": "안녕 hello", "start": 1.0, "end": 2.0, "confidence": 0.96, "words": \(words)}
        ]
        """
        let transcription = try DeepgramSTTResponseParser.transcription(
            from: responseData(utterances: utterances, words: words)
        )
        #expect(transcription.chunks.count == 1)
        let chunk = try #require(transcription.chunks.first)
        #expect(chunk.text == "안녕 hello")
        #expect(abs(chunk.startTime - 1.0) < 0.001)
        #expect(abs(chunk.endTime - 2.0) < 0.001)
        #expect(chunk.backend == .deepgramExternal)
        #expect(chunk.backend.sourceLabel == "Deepgram")
        #expect(chunk.isFinal)
        #expect(transcription.wordCount == 2)
        #expect(transcription.mediaDuration == 12.5)
        #expect(transcription.requestID == "req-1")
        #expect(transcription.detectedLanguages == ["en", "ko"])
    }

    @Test func rawWordsAreGroupedAtSilenceAndKeptInOrder() throws {
        let words = """
        [
          {"word": "one", "start": 0.0, "end": 0.4, "confidence": 0.9},
          {"word": "two", "start": 0.4, "end": 0.9, "confidence": 0.9},
          {"word": "three", "start": 2.5, "end": 3.0, "confidence": 0.9}
        ]
        """
        let transcription = try DeepgramSTTResponseParser.transcription(
            from: responseData(utterances: nil, words: words)
        )
        #expect(transcription.chunks.count == 2)
        #expect(transcription.chunks.map(\.text) == ["one two", "three"])
        #expect(abs(transcription.chunks[1].startTime - 2.5) < 0.001)
    }

    @Test func punctuatedWordWinsOverRawToken() {
        let word = DeepgramSTTWord(
            word: "hello",
            punctuatedWord: "Hello,",
            start: 0,
            end: 1,
            confidence: 0.9,
            speaker: nil,
            language: "en"
        )
        #expect(word.displayText == "Hello,")
    }

    @Test func emptyWordsFailClosedInsteadOfInstallingEmptyCaptions() {
        #expect(throws: DeepgramSTTError.emptyTranscript) {
            _ = try DeepgramSTTResponseParser.transcription(
                from: responseData(utterances: "[]", words: "[]")
            )
        }
    }

    @Test func unknownBodyIsRejected() {
        #expect(throws: DeepgramSTTError.invalidResponse) {
            _ = try DeepgramSTTResponseParser.transcription(
                from: Data("{\"unexpected\":true}".utf8)
            )
        }
    }

    @Test func relayStatusCodesMapToDistinctFailures() {
        let budgetBody = Data("{\"error\":\"budget_paused\"}".utf8)
        #expect(
            DeepgramSTTRelayClient.error(from: 503, body: budgetBody)
                == .budgetPaused
        )
        #expect(
            DeepgramSTTRelayClient.error(from: 401, body: Data())
                == .notAuthorized
        )
        #expect(
            DeepgramSTTRelayClient.error(from: 429, body: Data())
                == .rateLimited
        )
        #expect(
            DeepgramSTTRelayClient.error(from: 413, body: Data())
                == .recordingTooLong(seconds: 0)
        )
    }
}
