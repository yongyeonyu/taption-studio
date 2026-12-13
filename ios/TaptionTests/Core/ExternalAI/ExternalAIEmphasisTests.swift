import Foundation
import Testing
@testable import Taption

// EMPHDS1213 stage 3 AI emphasis proposals. No test touches the network or a real key.
private final class KeyStore: ExternalAICredentialStoring, @unchecked Sendable {
    func readKey(for provider: AIProviderID) throws -> String? { "test-placeholder-key-not-real" }
    func saveKey(_ key: String, for provider: AIProviderID) throws {}
    func deleteKey(for provider: AIProviderID) throws {}
}

private final class HTTP: ExternalAIHTTPClient, @unchecked Sendable {
    func data(for request: URLRequest) async throws -> (Data, URLResponse) {
        (Data(), HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!)
    }
}

private struct Proposer: ExternalAIEmphasisProposing {
    let answer: ExternalAIEmphasisAnswer
    func proposeEmphasis(_ chunk: ExternalAIEmphasisChunk) async
        -> Result<ExternalAIEmphasisAnswer, ExternalAITransportFailure> { .success(answer) }
}

private final class Consent: ExternalAIConsentStoring, @unchecked Sendable {
    let projectID = UUID()
    func isConsentGranted(projectID: UUID) -> Bool { projectID == self.projectID }
    func setConsent(_ granted: Bool, projectID: UUID) {}
}

private func item(_ n: Int, _ phrase: String, _ style: String = "bold", line: Int = 0) -> ExternalAIEmphasisAnswer.Item {
    .init(n: n, line: line, phrase: phrase, style: style)
}

@MainActor
struct ExternalAIEmphasisTests {
    @Test func validatorKeepsOnlyWordsOnTheLineAndTwoPlacesPerLine() throws {
        let first = ExternalAIEmphasisCue(id: UUID(), text: "오늘 매출은 300만 원입니다\n정말 놀랍죠")
        let second = ExternalAIEmphasisCue(id: UUID(), text: "그냥 평범한 줄")
        let chunk = ExternalAIEmphasisChunk(language: "ko", cues: [first, second])
        let changes = try #require(ExternalAIEmphasisTask.changes(from: .init(spans: [
            item(0, "300만 원", "color"),        // kept, palette colour
            item(0, " 매출 ", "bold"),           // trimmed, kept: second place
            item(0, "300만 원", "bold"),         // same place, style added
            item(0, "오늘", "italic"),           // third place on line 0: dropped
            item(0, "놀랍죠", "underline", line: 1), // kept on line 1
            item(0, "없는 말"),                  // not on the line: dropped
            item(0, "정말", line: 5),            // no such line: dropped
            item(0, "매출은 300", "bold"),       // crosses a span: dropped
            item(1, "그냥 평범한 줄"),           // whole line: dropped
            item(1, "평범한", "shout")           // unknown style: dropped
        ]), for: chunk))
        #expect(changes.map(\.id) == [first.id])
        let spans = changes[0].spans
        #expect(Set(spans.map(\.phrase)) == ["300만 원", "매출", "놀랍죠"])
        #expect(spans.first { $0.style == .color }?.colorHex == ExternalAIEmphasisTask.proposedColorHex)
        #expect(spans.filter { $0.phrase == "300만 원" }.count == 2)
        #expect(!spans.contains { $0.phrase == "오늘" })
    }

    @Test func answerPointingOutsideTheChunkIsRejected() {
        let chunk = ExternalAIEmphasisChunk(language: nil, cues: [.init(id: UUID(), text: "하나")])
        #expect(ExternalAIEmphasisTask.changes(from: .init(spans: [item(1, "하나")]), for: chunk) == nil)
    }

    @Test func requestIsBoundedAndCarriesCaptionLinesOnly() throws {
        let cues = (0..<500).map { ExternalAIEmphasisCue(id: UUID(), text: "첫 줄 \($0)\n둘째 줄") }
        let chunks = ExternalAIEmphasisTask.chunks(for: .init(sourceRevision: 1, language: "ko", cues: cues))
        #expect(chunks.allSatisfy { $0.cues.count <= ExternalAIEmphasisTask.maximumCues })
        #expect(chunks.reduce(0) { $0 + $1.cues.count } == 500)
        let request = try ExternalAIClaudeTransport(credentials: KeyStore(), http: HTTP())
            .emphasisRequest(chunks[0], key: "k")
        let body = try #require(try JSONSerialization.jsonObject(with: request.httpBody!) as? [String: Any])
        let content = try #require((body["messages"] as? [[String: Any]])?.first?["content"] as? String)
        let payload = try #require(try JSONSerialization.jsonObject(with: Data(content.utf8)) as? [String: Any])
        let captions = try #require(payload["captions"] as? [[String: Any]])
        #expect(Set(captions[0].keys) == ["n", "lines"])
        #expect(captions[0]["lines"] as? [String] == ["첫 줄 0", "둘째 줄"])
    }

    @Test func acceptedEmphasisIsOneUndoAndSkipsTypingLines() async throws {
        let model = ContentViewModel(previewMode: true)
        let plain = SubtitleSegment(index: 1, start: 0, end: 2, text: "정말 중요한 말")
        let typed = SubtitleSegment(index: 2, start: 3, end: 5, text: "타자 효과 줄")
        model.subtitles = [plain, typed]
        model.setSubtitleTypingEffect(true, for: typed.id)
        let undoBefore = model.subtitleEditHistory.undoCount
        let consent = Consent()
        let session = ExternalAIEmphasisSession(
            consent: consent,
            proposer: Proposer(answer: .init(spans: [item(0, "중요한"), item(1, "효과")]))
        )
        session.document = .init(
            captions: model.subtitles, revision: 1, language: "ko", projectID: consent.projectID,
            markers: ProposedChapterMarkerBridge(model: model)
        )
        session.coordinator.prepare()
        session.coordinator.confirmSend()
        await session.coordinator.waitForRun()
        guard case .proposalReady(let proposal) = session.coordinator.state else {
            Issue.record("expected a proposal, got \(session.coordinator.state)")
            return
        }
        #expect(proposal.changes.count == 2)
        session.coordinator.accept(Set(proposal.changes.map(\.id)))
        #expect(session.coordinator.state == .applied(count: 1))
        #expect(model.subtitleEmphasisSpans(for: plain.id).map(\.phrase) == ["중요한"])
        #expect(model.subtitleEmphasisSpans(for: typed.id).isEmpty)
        #expect(model.subtitles.map(\.text) == ["정말 중요한 말", "타자 효과 줄"])
        #expect(model.subtitleEditHistory.undoCount == undoBefore + 1)
        #expect(model.undoSubtitleEdit())
        #expect(model.subtitleEmphasis.isEmpty)
    }
}
