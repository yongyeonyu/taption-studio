import Foundation
import Testing
@testable import Taption

// FEAT-028 Phase 4 publishing metadata: chapters, title, description and
// thumbnail copy. No test touches the network or a real key.
private final class KeyStore: ExternalAICredentialStoring, @unchecked Sendable {
    func readKey(for provider: AIProviderID) throws -> String? { "test-placeholder-key-not-real" }
    func saveKey(_ key: String, for provider: AIProviderID) throws {}
    func deleteKey(for provider: AIProviderID) throws {}
}

private final class HTTP: ExternalAIHTTPClient, @unchecked Sendable {
    let status: Int, body: String
    init(_ status: Int, _ body: String) { self.status = status; self.body = body }
    func data(for request: URLRequest) async throws -> (Data, URLResponse) {
        (Data(body.utf8), HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: nil, headerFields: nil)!)
    }
}

private struct Proposer: ExternalAIPublishingProposing {
    let answer: ExternalAIPublishingAnswer
    func proposePublishing(_ chunk: ExternalAIPublishingChunk) async
        -> Result<ExternalAIPublishingAnswer, ExternalAITransportFailure> { .success(answer) }
}

private final class Consent: ExternalAIConsentStoring, @unchecked Sendable {
    let projectID = UUID()
    func isConsentGranted(projectID: UUID) -> Bool { projectID == self.projectID }
    func setConsent(_ granted: Bool, projectID: UUID) {}
}

private func chunk(starts: [TimeInterval]) -> ExternalAIPublishingChunk {
    ExternalAIPublishingChunk(
        language: "ko", duration: 600,
        cues: starts.map { ExternalAIPublishingCue(start: $0, text: "line \($0)") },
        cueIndices: Array(starts.indices)
    )
}

private func answer(_ chapters: [(Int, String)], title: String = "제목") -> ExternalAIPublishingAnswer {
    ExternalAIPublishingAnswer(
        title: title, description: "첫 문단\n\n둘째 문단", thumbnail: "한 줄",
        chapters: chapters.map { .init(n: $0.0, title: $0.1) }
    )
}

@MainActor
struct ExternalAIPublishingTests {
    @Test func chaptersStartAtRowsMoveForwardAndKeepYouTubeSpacing() throws {
        let target = chunk(starts: [3, 8, 15, 40, 45, 90])
        let changes = try #require(ExternalAIPublishingTask.changes(from: answer([
            (1, "도입"),      // first chapter starts the video: 0 s
            (2, "너무 가까움"), // 15 s, 15 s after the first: kept
            (4, "주제 A"),     // 45 s, only 5 s after 40 s: dropped
            (3, "주제 B"),     // 40 s (answers are taken in line order)
            (5, "마무리")      // 90 s
        ]), for: target))
        let chapters = changes.compactMap { change -> String? in
            guard case .chapter(let start) = change.kind else { return nil }
            return "\(Int(start)) \(change.text)"
        }
        #expect(chapters == ["0 도입", "15 너무 가까움", "40 주제 B", "90 마무리"])
        #expect(changes.filter { $0.kind == .title }.map(\.text) == ["제목"])
        #expect(changes.contains { $0.kind == .description && $0.text.contains("\n") })
    }

    @Test func answerOutsideTheLinesIsRejectedAndBadTextIsDropped() throws {
        let target = chunk(starts: [0, 20])
        #expect(ExternalAIPublishingTask.changes(from: answer([(2, "x")]), for: target) == nil)
        let changes = try #require(ExternalAIPublishingTask.changes(
            from: answer([(0, "  "), (1, "둘")], title: String(repeating: "가", count: 101)), for: target
        ))
        #expect(!changes.contains { $0.kind == .title })
        let chapters = changes.compactMap { change -> TimeInterval? in
            guard case .chapter(let start) = change.kind else { return nil }
            return start
        }
        #expect(chapters == [0])
    }

    @Test func longTranscriptsAreSampledIntoOneBoundedRequest() throws {
        let cues = (0..<2_000).map { ExternalAIPublishingCue(start: Double($0), text: String(repeating: "말", count: 200)) }
        let snapshot = ExternalAIPublishingSnapshot(sourceRevision: 1, language: "ko", duration: 2_000, cues: cues)
        let chunks = ExternalAIPublishingTask.chunks(for: snapshot)
        #expect(chunks.count == 1)
        let only = try #require(chunks.first)
        #expect(only.cues.reduce(0) { $0 + $1.text.count } <= ExternalAIPublishingTask.maximumCharacters)
        #expect(only.cues.allSatisfy { $0.text.count <= ExternalAIPublishingTask.lineLimit })
        #expect(only.cueIndices.first == 0)
    }

    @Test func requestCarriesTextAndWholeSecondsOnly() throws {
        let request = try ExternalAIClaudeTransport(credentials: KeyStore(), http: HTTP(200, ""))
            .publishingRequest(chunk(starts: [0, 12.7]), key: "k")
        let body = try #require(try JSONSerialization.jsonObject(with: request.httpBody!) as? [String: Any])
        let messages = try #require(body["messages"] as? [[String: Any]])
        let content = try #require(messages.first?["content"] as? String)
        let payload = try #require(try JSONSerialization.jsonObject(with: Data(content.utf8)) as? [String: Any])
        let lines = try #require(payload["lines"] as? [[String: Any]])
        #expect(lines.map { Set($0.keys) } == [["n", "start_seconds", "text"], ["n", "start_seconds", "text"]])
        #expect(lines.last?["start_seconds"] as? Int == 12)
    }

    @Test func acceptedChaptersBecomeMarkersInOneUndoAndTextIsCopied() async throws {
        let model = ContentViewModel(previewMode: true)
        model.subtitles = (0..<6).map {
            SubtitleSegment(index: $0 + 1, start: Double($0) * 20, end: Double($0) * 20 + 5, text: "line \($0)")
        }
        let existing = model.createMarker(atFrame: 0, source: "test")
        let consent = Consent()
        var copied: [String] = []
        let session = ExternalAIPublishingSession(
            consent: consent, proposer: Proposer(answer: answer([(0, "시작"), (3, "중간")]))
        )
        session.document = .init(
            captions: model.subtitles, revision: 1, language: "ko", projectID: consent.projectID,
            chapters: ProposedChapterMarkerBridge { model.applyProposedChapterMarkers($0) },
            copyText: { copied.append($0) }
        )
        session.coordinator.prepare()
        session.coordinator.confirmSend()
        await session.coordinator.waitForRun()
        guard case .proposalReady(let proposal) = session.coordinator.state else {
            Issue.record("expected a proposal, got \(session.coordinator.state)")
            return
        }
        session.coordinator.accept(Set(proposal.changes.map(\.id)))
        #expect(session.coordinator.state == .applied(count: 5))
        let chapterTitles = model.timelineMarkers.markers.filter(\.hasChapterTitle).map(\.chapterTitle)
        #expect(chapterTitles == ["시작", "중간"])
        #expect(model.timelineMarkers.marker(withID: existing?.id ?? "")?.chapterTitle == "시작")
        #expect(copied == ["제목\n\n한 줄\n\n첫 문단\n\n둘째 문단"])
        #expect(model.subtitles.map(\.text) == (0..<6).map { "line \($0)" })
        #expect(model.undoSubtitleEdit())
        #expect(model.timelineMarkers.markers.filter(\.hasChapterTitle).isEmpty)
        #expect(model.timelineMarkers.count == 1)
    }
}
