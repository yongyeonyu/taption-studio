import Foundation
import Testing
@testable import Taption

// FEAT-028 Phase 4 Shorts spans. No test touches the network or a real key.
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

private struct Proposer: ExternalAIShortsProposing {
    let answer: ExternalAIShortsAnswer
    func proposeShorts(_ chunk: ExternalAIShortsChunk) async
        -> Result<ExternalAIShortsAnswer, ExternalAITransportFailure> { .success(answer) }
}

private final class Consent: ExternalAIConsentStoring, @unchecked Sendable {
    let projectID = UUID()
    func isConsentGranted(projectID: UUID) -> Bool { projectID == self.projectID }
    func setConsent(_ granted: Bool, projectID: UUID) {}
}

/// Rows every 10 s, each 8 s long.
private func chunk(rows: Int) -> ExternalAIShortsChunk {
    ExternalAIShortsChunk(
        language: "ko",
        cues: (0..<rows).map { ExternalAIShortsCue(start: Double($0) * 10, end: Double($0) * 10 + 8, text: "line \($0)") }
    )
}

private func clip(_ first: Int, _ last: Int, _ title: String = "훅") -> ExternalAIShortsAnswer.Clip {
    .init(first: first, last: last, title: title, reason: "이유")
}

@MainActor
struct ExternalAIShortsTests {
    @Test func spansTakeTimesFromRowsAndKeepLengthAndOverlapRules() throws {
        let target = chunk(rows: 30)
        let changes = try #require(ExternalAIShortsTask.changes(from: .init(clips: [
            clip(0, 2),        // 0–28 s: kept
            clip(1, 3),        // overlaps the first: dropped
            clip(10, 16),      // 100–168 s = 68 s: too long
            clip(20, 20),      // 200–208 s = 8 s: kept (minimum)
            clip(5, 6, " "),   // empty title: dropped
            clip(25, 26),      // kept (third)
            clip(28, 29)       // fourth: dropped
        ]), for: target))
        #expect(changes.map { [$0.start, $0.end] } == [[0, 28], [200, 208], [250, 268]])
    }

    @Test func answerOutsideTheLinesOrBackwardsIsRejected() {
        let target = chunk(rows: 5)
        #expect(ExternalAIShortsTask.changes(from: .init(clips: [clip(3, 5)]), for: target) == nil)
        #expect(ExternalAIShortsTask.changes(from: .init(clips: [clip(3, 2)]), for: target) == nil)
    }

    @Test func requestIsBoundedAndCarriesTextAndTimesOnly() throws {
        let cues = (0..<1_000).map { ExternalAIShortsCue(start: Double($0), end: Double($0) + 0.94, text: String(repeating: "말", count: 200)) }
        let only = try #require(ExternalAIShortsTask.chunks(
            for: .init(sourceRevision: 1, language: "ko", cues: cues)
        ).first)
        #expect(only.cues.reduce(0) { $0 + $1.text.count } <= ExternalAIShortsTask.maximumCharacters)
        let request = try ExternalAIClaudeTransport(credentials: KeyStore(), http: HTTP())
            .shortsRequest(only, key: "k")
        let body = try #require(try JSONSerialization.jsonObject(with: request.httpBody!) as? [String: Any])
        let content = try #require((body["messages"] as? [[String: Any]])?.first?["content"] as? String)
        let payload = try #require(try JSONSerialization.jsonObject(with: Data(content.utf8)) as? [String: Any])
        let lines = try #require(payload["lines"] as? [[String: Any]])
        #expect(Set(lines[0].keys) == ["n", "start", "end", "text"])
        #expect(lines[1]["end"] as? Double == 1.9)
    }

    @Test func acceptedSpansBecomeStartAndEndMemoMarkersInOneUndo() async throws {
        let model = ContentViewModel(previewMode: true)
        model.subtitles = (0..<12).map {
            SubtitleSegment(index: $0 + 1, start: Double($0) * 10, end: Double($0) * 10 + 8, text: "line \($0)")
        }
        let consent = Consent()
        let session = ExternalAIShortsSession(
            consent: consent, proposer: Proposer(answer: .init(clips: [clip(6, 8, "둘째"), clip(0, 2, "첫째")]))
        )
        session.document = .init(
            captions: model.subtitles, revision: 1, language: "ko", projectID: consent.projectID,
            markers: ProposedChapterMarkerBridge(
                applyMemos: { model.applyProposedMemoMarkers($0) }, apply: { _ in 0 }
            )
        )
        session.coordinator.prepare()
        session.coordinator.confirmSend()
        await session.coordinator.waitForRun()
        guard case .proposalReady(let proposal) = session.coordinator.state else {
            Issue.record("expected a proposal, got \(session.coordinator.state)")
            return
        }
        session.coordinator.accept(Set(proposal.changes.map(\.id)))
        #expect(session.coordinator.state == .applied(count: 2))
        #expect(model.timelineMarkers.markers.map(\.label) == ["Shorts 1 ▶ 첫째", "Shorts 1 ■", "Shorts 2 ▶ 둘째", "Shorts 2 ■"])
        #expect(model.timelineMarkers.markers.allSatisfy { !$0.hasChapterTitle })
        #expect(model.subtitles.map(\.text) == (0..<12).map { "line \($0)" })
        #expect(model.undoSubtitleEdit())
        #expect(model.timelineMarkers.count == 0)
    }
}
