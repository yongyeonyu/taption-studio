import Foundation
import Testing
@testable import Taption

// FEAT-028 Phase 2. No test touches the network or a real key.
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

private struct Polisher: ExternalAITextPolishing {
    let answer: @Sendable (ExternalAIPolishChunk) async -> Result<[ExternalAIPolishLine], ExternalAITransportFailure>
    func polish(_ chunk: ExternalAIPolishChunk) async -> Result<[ExternalAIPolishLine], ExternalAITransportFailure> {
        await answer(chunk)
    }
}

private func uppercase(_ chunk: ExternalAIPolishChunk) -> Result<[ExternalAIPolishLine], ExternalAITransportFailure> {
    .success(chunk.cues.enumerated().map { ExternalAIPolishLine(n: $0.offset, text: $0.element.text.uppercased()) })
}

private final class Consent: ExternalAIConsentStoring, @unchecked Sendable {
    let projectID = UUID()
    func isConsentGranted(projectID: UUID) -> Bool { projectID == self.projectID }
    func setConsent(_ granted: Bool, projectID: UUID) {}
}

@MainActor
private final class Document {
    var revision = 1
    var consent = true
    var applied: [[ExternalAIPolishChange]] = []
    let cues: [ExternalAIPolishCue]
    init(count: Int) { cues = (0..<count).map { ExternalAIPolishCue(id: UUID(), text: "line \($0)") } }

    func coordinator(_ polisher: Polisher) -> ExternalAIPolishCoordinator {
        ExternalAIPolishCoordinator(dependencies: .init(
            snapshot: { ExternalAIPolishSnapshot(sourceRevision: self.revision, language: "en", cues: self.cues) },
            currentRevision: { self.revision },
            isConsentGranted: { self.consent },
            polisher: polisher,
            apply: { self.applied.append($0); return $0.count }
        ))
    }
}

@MainActor
struct ExternalAIPolishTests {
    private func chunk(_ cues: [ExternalAIPolishCue]) -> ExternalAIPolishChunk {
        ExternalAIPolishChunk(language: "ko", cues: cues, contextBefore: [], contextAfter: [])
    }

    @Test func chunksCoverEveryCueOnceWithinLimits() {
        let cues = (0..<150).map { ExternalAIPolishCue(id: UUID(), text: "line \($0)") }
            + [ExternalAIPolishCue(id: UUID(), text: "  ")]
        let chunks = ExternalAIChunkPlanner.chunks(for: .init(sourceRevision: 1, language: nil, cues: cues))
        #expect(chunks.flatMap(\.cues) == Array(cues.prefix(150)))
        #expect(chunks.map(\.cues.count) == [60, 60, 30])
        #expect(chunks[1].contextBefore == ["line 57", "line 58", "line 59"])
        #expect(chunks[1].contextAfter == ["line 120", "line 121", "line 122"])
        let long = (0..<3).map { _ in ExternalAIPolishCue(id: UUID(), text: String(repeating: "a", count: 3_000)) }
        #expect(ExternalAIChunkPlanner.chunks(for: .init(sourceRevision: 1, language: nil, cues: long)).count == 3)
    }

    @Test func validatorRejectsMissingExtraOrReorderedLines() {
        let source = chunk([.init(id: UUID(), text: "a"), .init(id: UUID(), text: "b")])
        #expect(ExternalAIPolishValidator.changes(from: [.init(n: 0, text: "A")], for: source) == nil)
        #expect(ExternalAIPolishValidator.changes(from: [.init(n: 1, text: "B"), .init(n: 0, text: "A")], for: source) == nil)
        #expect(ExternalAIPolishValidator.changes(
            from: [.init(n: 0, text: "A"), .init(n: 1, text: "B"), .init(n: 2, text: "C")], for: source) == nil)
    }

    @Test func validatorKeepsUnusableLinesUnchanged() {
        let source = chunk([
            .init(id: UUID(), text: "same"), .init(id: UUID(), text: "empty"),
            .init(id: UUID(), text: "a\nb", keepsLineCount: true), .init(id: UUID(), text: "time"),
            .init(id: UUID(), text: "short"), .init(id: UUID(), text: "fix")
        ])
        let texts = ["same", " ", "a b", "1 --> 2", String(repeating: "x", count: 200), "fixed!"]
        let changes = ExternalAIPolishValidator.changes(
            from: texts.enumerated().map { .init(n: $0.offset, text: $0.element) }, for: source)
        #expect(changes == [.init(id: source.cues[5].id, before: "fix", after: "fixed!")])
    }

    @Test func runProposesAndAppliesOnceOnlyAfterAccept() async {
        let document = Document(count: 70)
        let coordinator = document.coordinator(Polisher { uppercase($0) })
        coordinator.prepare()
        #expect(coordinator.state == .confirming(cues: 70, characters: document.cues.reduce(0) { $0 + $1.text.count }))
        coordinator.confirmSend()
        await coordinator.waitForRun()
        guard case .proposalReady(let proposal) = coordinator.state else { Issue.record("no proposal"); return }
        #expect(proposal.changes.count == 70)
        #expect(document.applied.isEmpty)
        coordinator.accept([document.cues[0].id, document.cues[1].id])
        #expect(document.applied.count == 1)
        #expect(document.applied[0].map(\.id) == [document.cues[0].id, document.cues[1].id])
    }

    @Test func nothingIsSentWithoutConsentOrConfirmation() async {
        let document = Document(count: 2)
        let coordinator = document.coordinator(Polisher { _ in Issue.record("sent"); return .failure(.cancelled) })
        coordinator.prepare()
        coordinator.cancel()
        coordinator.confirmSend()
        document.consent = false
        coordinator.prepare()
        #expect(coordinator.state == .consentRequired)
        document.consent = true
        coordinator.prepare()
        document.consent = false
        coordinator.confirmSend()
        await coordinator.waitForRun()
        #expect(coordinator.state == .consentRequired)
    }

    @Test func editAfterProposalMakesItStale() async {
        let document = Document(count: 2)
        let coordinator = document.coordinator(Polisher { uppercase($0) })
        coordinator.prepare()
        coordinator.confirmSend()
        await coordinator.waitForRun()
        document.revision = 2
        coordinator.accept(Set(document.cues.map(\.id)))
        #expect(coordinator.state == .stale)
        #expect(document.applied.isEmpty)
    }

    @Test func failureKeepsCompletedChunksAndFirstFailureReports() async {
        let document = Document(count: 70)
        let partial = document.coordinator(Polisher { $0.cues.count == 60 ? uppercase($0) : .failure(.rateLimited) })
        partial.prepare()
        partial.confirmSend()
        await partial.waitForRun()
        guard case .proposalReady(let proposal) = partial.state else { Issue.record("no partial proposal"); return }
        #expect(proposal.changes.count == 60)
        #expect(proposal.stoppedBy == .rateLimited)

        let failed = document.coordinator(Polisher { _ in .failure(.offline) })
        failed.prepare()
        failed.confirmSend()
        await failed.waitForRun()
        #expect(failed.state == .failed(.offline))
    }

    @Test func requestCarriesOnlyTextAndTheFixedShape() throws {
        let id = UUID()
        let transport = ExternalAIClaudeTransport(credentials: KeyStore(), http: HTTP(200, ""))
        let request = try transport.polishRequest(chunk([.init(id: id, text: "안녕")]), key: "k")
        #expect(request.httpMethod == "POST")
        #expect(request.url?.path == "/v1/messages")
        #expect(request.value(forHTTPHeaderField: "anthropic-version") == "2026-10-21")
        let body = try #require(try JSONSerialization.jsonObject(with: request.httpBody!) as? [String: Any])
        #expect(Set(body.keys) == ["model", "max_tokens", "system", "output_config", "messages"])
        let text = String(decoding: request.httpBody!, as: UTF8.self)
        #expect(text.contains("안녕"))
        #expect(!text.contains(id.uuidString))
    }

    @Test func outcomeAcceptsOnlyACompleteAnswer() async {
        func outcome(_ status: Int, _ body: String) async -> Result<[ExternalAIPolishLine], ExternalAITransportFailure> {
            await ExternalAIClaudeTransport(credentials: KeyStore(), http: HTTP(status, body))
                .polish(chunk([.init(id: UUID(), text: "a")]))
        }
        func message(_ stop: String) -> String {
            #"{"content":[{"type":"thinking","thinking":""},{"type":"text","text":"{\"lines\":[{\"n\":0,\"text\":\"A\"}]}"}],"stop_reason":"\#(stop)"}"#
        }
        #expect(await outcome(200, message("end_turn")) == .success([.init(n: 0, text: "A")]))
        #expect(await outcome(200, message("max_tokens")) == .failure(.unexpectedResponse))
        #expect(await outcome(200, message("refusal")) == .failure(.unexpectedResponse))
        #expect(await outcome(429, #"{"error":{"type":"rate_limit_error"}}"#) == .failure(.rateLimited))
    }

    private func session(_ captions: [SubtitleSegment], edit: @escaping @MainActor ([SubtitleBulkTextEdit], SubtitleBulkTextEditKind) -> SubtitleBulkTextEditOutcome) -> ExternalAIPolishSession {
        let consent = Consent()
        let session = ExternalAIPolishSession(consent: consent, polisher: Polisher { uppercase($0) })
        session.document = .init(
            captions: captions, revision: 1, language: "en", projectID: consent.projectID,
            bulkEdit: SubtitleBulkTextEditBridge(apply: edit))
        return session
    }

    @Test func sessionSendsOnlySpokenCuesAndReportsWhatWasReallyApplied() async {
        let spoken = SubtitleSegment(index: 1, start: 0, end: 1, text: "a")
        let blank = SubtitleSegment(index: 2, start: 1, end: 2, text: " ")
        let second = SubtitleSegment(index: 3, start: 2, end: 3, text: "b")
        var calls: [[SubtitleBulkTextEdit]] = []
        let session = session([spoken, blank, second]) { edits, kind in
            #expect(kind == .externalAIPolish)
            calls.append(edits)
            return SubtitleBulkTextEditOutcome(appliedCount: 1, skippedCount: 1)
        }
        #expect(session.snapshot.cues.map(\.id) == [spoken.id, second.id])
        session.coordinator.prepare()
        session.coordinator.confirmSend()
        await session.coordinator.waitForRun()
        session.coordinator.accept([spoken.id, second.id])
        #expect(calls == [[
            .init(id: spoken.id, beforeText: "a", afterText: "A"),
            .init(id: second.id, beforeText: "b", afterText: "B")
        ]])
        #expect(session.coordinator.state == .applied(count: 1))
    }

    @Test func sessionWithoutAProjectNeverSends() {
        let session = session([SubtitleSegment(index: 1, start: 0, end: 1, text: "a")]) { _, _ in .none }
        session.document.projectID = nil
        session.coordinator.prepare()
        #expect(session.coordinator.state == .consentRequired)
    }

    @Test func speakerLinesKeepTheirLineCount() {
        let cue = SubtitleSegment(
            index: 1, start: 0, end: 1, text: "a\nb", speakerLineAssignments: ["A", "B"])
        #expect(session([cue]) { _, _ in .none }.snapshot.cues.first?.keepsLineCount == true)
    }

    @Test func acceptedPolishIsOneUndoOnTheRealDocument() async {
        let model = ContentViewModel(previewMode: true)
        let cues = [
            SubtitleSegment(index: 1, start: 0, end: 1, text: "a"),
            SubtitleSegment(index: 2, start: 1, end: 2, text: "b")
        ]
        model.subtitles = cues
        let session = session(model.subtitles) { model.applySubtitleBulkTextEdits($0, kind: $1) }
        session.coordinator.prepare()
        session.coordinator.confirmSend()
        await session.coordinator.waitForRun()
        session.coordinator.accept(Set(cues.map(\.id)))
        #expect(model.subtitles.map(\.text) == ["A", "B"])
        #expect(model.subtitles.map(\.start) == [0, 1])
        #expect(model.undoSubtitleEdit())
        #expect(model.subtitles.map(\.text) == ["a", "b"])
    }
}
