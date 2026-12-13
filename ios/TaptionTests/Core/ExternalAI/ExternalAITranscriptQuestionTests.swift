import Foundation
import Testing
@testable import Taption

// FEAT-028 Phase 4 transcript Q&A. No test touches the network or a real key.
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

private struct Answerer: ExternalAITranscriptQuestionAnswering {
    let answer: ExternalAITranscriptQuestionAnswer
    func answerTranscriptQuestion(_ chunk: ExternalAITranscriptQuestionChunk) async
        -> Result<ExternalAITranscriptQuestionAnswer, ExternalAITransportFailure> { .success(answer) }
}

private final class Consent: ExternalAIConsentStoring, @unchecked Sendable {
    let projectID = UUID()
    func isConsentGranted(projectID: UUID) -> Bool { projectID == self.projectID }
    func setConsent(_ granted: Bool, projectID: UUID) {}
}

private func rows(_ count: Int, length: Int = 10) -> [ExternalAITranscriptRow] {
    (0..<count).map { ExternalAITranscriptRow(id: UUID(), start: Double($0) * 3, text: String(repeating: "가", count: length)) }
}

@MainActor
struct ExternalAITranscriptQuestionTests {
    @Test func blankOrLongQuestionSendsNothingAndEveryRowIsSentOnce() {
        let all = rows(1_500, length: 50)
        func snapshot(_ question: String) -> ExternalAITranscriptQuestionSnapshot {
            .init(sourceRevision: 1, language: "ko", question: question, rows: all)
        }
        #expect(ExternalAITranscriptQuestionTask.chunks(for: snapshot("   ")).isEmpty)
        #expect(ExternalAITranscriptQuestionTask.chunks(for: snapshot(String(repeating: "?", count: 301))).isEmpty)
        let chunks = ExternalAITranscriptQuestionTask.chunks(for: snapshot("  가격은?  "))
        #expect(chunks.count > 1)
        #expect(chunks.allSatisfy { $0.question == "가격은?" && $0.rows.count <= ExternalAITranscriptQuestionTask.maximumRows })
        #expect(chunks.flatMap(\.rows).map(\.id) == all.map(\.id))
    }

    @Test func matchesPointAtRowsAndAreBoundedAndDeduplicated() throws {
        let chunk = ExternalAITranscriptQuestionChunk(language: "ko", question: "q", rows: rows(10))
        #expect(ExternalAITranscriptQuestionTask.changes(from: .init(matches: [.init(n: 10, note: "x")]), for: chunk) == nil)
        let matches = try #require(ExternalAITranscriptQuestionTask.changes(from: .init(matches: [
            .init(n: 4, note: "여기\n설명"), .init(n: 4, note: "중복"), .init(n: 1, note: "a"),
            .init(n: 2, note: "b"), .init(n: 3, note: "c"), .init(n: 5, note: "d"), .init(n: 6, note: "e")
        ]), for: chunk))
        #expect(matches.map(\.rowID) == [4, 1, 2, 3, 5].map { chunk.rows[$0].id })
        #expect(matches.first?.note == "여기 설명")
        #expect(matches.first?.start == 12)
    }

    @Test func requestCarriesQuestionTextAndWholeSecondsOnly() throws {
        let chunk = ExternalAITranscriptQuestionChunk(language: "ko", question: "가격은?", rows: [
            .init(id: UUID(), start: 7.9, text: "만 원입니다")
        ])
        let request = try ExternalAIClaudeTransport(credentials: KeyStore(), http: HTTP())
            .transcriptQuestionRequest(chunk, key: "k")
        let body = try #require(try JSONSerialization.jsonObject(with: request.httpBody!) as? [String: Any])
        let content = try #require((body["messages"] as? [[String: Any]])?.first?["content"] as? String)
        let payload = try #require(try JSONSerialization.jsonObject(with: Data(content.utf8)) as? [String: Any])
        #expect(payload["question"] as? String == "가격은?")
        let lines = try #require(payload["lines"] as? [[String: Any]])
        #expect(Set(lines[0].keys) == ["n", "start_seconds", "text"])
        #expect(lines[0]["start_seconds"] as? Int == 7)
    }

    @Test func resultRowsMoveThePlayheadAndLeaveTheDocumentUnchanged() async throws {
        let model = ContentViewModel(previewMode: true)
        model.subtitles = (0..<6).map {
            SubtitleSegment(index: $0 + 1, start: Double($0) * 10, end: Double($0) * 10 + 5, text: "line \($0)")
        }
        let consent = Consent()
        let session = ExternalAITranscriptQuestionSession(
            consent: consent,
            answerer: Answerer(answer: .init(matches: [.init(n: 4, note: "답"), .init(n: 2, note: "관련")]))
        )
        var jumped: [UUID] = []
        session.document = .init(
            captions: model.subtitles, revision: 1, language: "ko", projectID: consent.projectID,
            question: "무엇?",
            navigation: ProposedChapterMarkerBridge(
                jumpToSubtitle: { id in
                    guard model.subtitle(for: id) != nil else { return false }
                    jumped.append(id)
                    model.selectSubtitleAndSyncPlayback(id)
                    return true
                },
                apply: { _ in 0 }
            )
        )
        session.coordinator.prepare()
        session.coordinator.confirmSend()
        await session.coordinator.waitForRun()
        guard case .proposalReady(let proposal) = session.coordinator.state else {
            Issue.record("expected matches, got \(session.coordinator.state)")
            return
        }
        #expect(proposal.changes.map(\.text) == ["line 4", "line 2"])
        #expect(session.jump(to: proposal.changes[0]))
        #expect(session.jump(to: proposal.changes[1]))
        #expect(jumped == [model.subtitles[4].id, model.subtitles[2].id])
        #expect(model.selectedSubtitleID == model.subtitles[2].id)
        // The list stays open for the next jump.
        #expect({ if case .proposalReady = session.coordinator.state { true } else { false } }())
        let gone = ExternalAITranscriptMatch(id: UUID(), rowID: UUID(), start: 0, text: "", note: "")
        #expect(!session.jump(to: gone))
        #expect(model.subtitles.map(\.text) == (0..<6).map { "line \($0)" })
        #expect(!model.canUndoSubtitleEdit)
    }

    @Test func questionIsPartOfTheSnapshotAndBlankQuestionCannotStart() {
        let session = ExternalAITranscriptQuestionSession(consent: Consent(), answerer: Answerer(answer: .init(matches: [])))
        session.document.captions = [SubtitleSegment(index: 1, start: 0, end: 1, text: "a")]
        #expect(session.snapshot == nil)
        session.document.question = " 무엇 "
        #expect(session.snapshot?.question == "무엇")
    }
}
