import Foundation
import Testing
@testable import Taption

// FEAT-028 Phase 3 glossary proposals (ADR BYOA1213P3 decision 4). No test
// touches the network or a real key.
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

private final class Proposer: ExternalAIGlossaryProposing, @unchecked Sendable {
    let terms: [ExternalAIGlossaryTerm]
    private let lock = NSLock()
    private var _calls = 0
    var calls: Int { lock.withLock { _calls } }
    init(_ terms: [ExternalAIGlossaryTerm]) { self.terms = terms }
    func proposeGlossary(_ chunk: ExternalAIGlossaryChunk) async
        -> Result<[ExternalAIGlossaryTerm], ExternalAITransportFailure> {
        lock.withLock { _calls += 1 }
        return .success(terms)
    }
}

private final class Consent: ExternalAIConsentStoring, @unchecked Sendable {
    let projectID = UUID()
    var granted = true
    func isConsentGranted(projectID: UUID) -> Bool { granted && projectID == self.projectID }
    func setConsent(_ granted: Bool, projectID: UUID) {}
}

private func chunk(_ lines: [String], known: Set<String> = []) -> ExternalAIGlossaryChunk {
    ExternalAIGlossaryChunk(language: "en", lines: lines, knownWords: known)
}

private func term(_ wrong: String, _ preferred: String) -> ExternalAIGlossaryTerm {
    ExternalAIGlossaryTerm(wrong: wrong, preferred: preferred)
}

@MainActor
struct ExternalAIGlossaryTests {
    @Test func onlyNewSingleWordTermsThatOccurInTheTextBecomeProposals() throws {
        let lines = ["We met Finaleer today.", "finaleer is fast, finaleer!", "Open Taption."]
        let changes = try #require(ExternalAIGlossaryTask.changes(from: [
            term("Finaleer", "FINALiER"),
            term(" finaleer ", "Finalier"),      // repeat of the same source
            term("met today", "meet"),           // phrase
            term("Open", "Open"),                // no change
            term("Kubernetes", "K8s"),           // not in the text
            term("Taption", "Caption"),          // already in the note
            term("fast,", "quick")               // not one word
        ], for: chunk(lines, known: ["caption"])))
        #expect(changes.map(\.from) == ["Finaleer"])
        #expect(changes.first?.to == "FINALiER")
        #expect(changes.first?.occurrences == 3)
        #expect(changes.first?.example == "We met Finaleer today.")
    }

    @Test func anAnswerFarLargerThanAGlossaryIsRejected() {
        let terms = (0...ExternalAIGlossaryTask.maximumTermsPerChunk).map { term("w\($0)", "x\($0)") }
        #expect(ExternalAIGlossaryTask.changes(from: terms, for: chunk(["w0"])) == nil)
    }

    @Test func requestCarriesOnlyTheSubtitleText() throws {
        let snapshot = ExternalAIGlossarySnapshot(
            sourceRevision: 1, language: "ko", lines: ["안녕 파이널리어", "다음 줄"], knownWords: ["비밀단어"]
        )
        let first = try #require(ExternalAIGlossaryTask.chunks(for: snapshot).first)
        let request = try ExternalAIClaudeTransport(credentials: KeyStore(), http: HTTP(200, ""))
            .glossaryRequest(first, key: "k")
        #expect(request.url?.path == "/v1/messages")
        let body = try #require(try JSONSerialization.jsonObject(with: request.httpBody!) as? [String: Any])
        let messages = try #require(body["messages"] as? [[String: Any]])
        let content = try #require(messages.first?["content"] as? String)
        let payload = try #require(try JSONSerialization.jsonObject(with: Data(content.utf8)) as? [String: Any])
        #expect(Set(payload.keys) == ["language", "lines"])
        #expect(payload["lines"] as? [String] == ["안녕 파이널리어", "다음 줄"])
        #expect(!String(decoding: request.httpBody!, as: UTF8.self).contains("비밀단어"))
    }

    @Test func outcomeAcceptsOnlyACompleteAnswer() async {
        let target = chunk(["a"])
        func outcome(_ status: Int, _ body: String) async -> Result<[ExternalAIGlossaryTerm], ExternalAITransportFailure> {
            await ExternalAIClaudeTransport(credentials: KeyStore(), http: HTTP(status, body)).proposeGlossary(target)
        }
        func message(_ stop: String) -> String {
            #"{"content":[{"type":"text","text":"{\"terms\":[{\"wrong\":\"a\",\"preferred\":\"b\"}]}"}],"stop_reason":"\#(stop)"}"#
        }
        #expect(await outcome(200, message("end_turn")) == .success([term("a", "b")]))
        #expect(await outcome(200, message("max_tokens")) == .failure(.unexpectedResponse))
        #expect(await outcome(401, #"{"error":{"type":"authentication_error"}}"#) == .failure(.invalidCredential))
    }

    @Test func acceptedTermsGoToTheCorrectionNoteAndSubtitlesStayTheSame() async throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("glossary-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let note = WordCorrectionNoteEditorViewModel(directory: directory, defersPersistence: true)
        note.addRule(from: "colour", to: "color")
        let consent = Consent()
        // Every chunk proposes the same terms; the note gets each once. "color"
        // is already a target in the note, so that proposal never shows.
        let proposer = Proposer([term("Finaleer", "FINALiER"), term("Colour", "color")])
        let session = ExternalAIGlossarySession(consent: consent, proposer: proposer)
        let captions = (0..<200).map {
            SubtitleSegment(index: $0 + 1, start: Double($0), end: Double($0) + 1,
                            text: "Finaleer colour line \($0) " + String(repeating: "x", count: 40))
        }
        session.document = .init(
            captions: captions, revision: 3, language: "en", projectID: consent.projectID,
            knownWords: note.knownGlossaryWords,
            addGlossary: { note.addReviewedGlossary(data: $0) }
        )
        let coordinator = session.coordinator
        coordinator.prepare()
        #expect(proposer.calls == 0)
        coordinator.confirmSend()
        await coordinator.waitForRun()
        guard case .proposalReady(let proposal) = coordinator.state else {
            Issue.record("expected a proposal, got \(coordinator.state)")
            return
        }
        #expect(proposal.totalChunks > 1 && proposer.calls == proposal.totalChunks)
        let unique = ExternalAIGlossarySession.uniqueChanges(proposal.changes)
        #expect(unique.map(\.to) == ["FINALiER"])
        coordinator.accept(Set(proposal.changes.map(\.id)))
        #expect(coordinator.state == .applied(count: 1))
        #expect(note.rules.map(\.to) == ["color", "FINALiER"])
        #expect(note.rules.last?.match == .word)
        #expect(session.document.captions.map(\.text) == captions.map(\.text))
    }

    @Test func nothingIsSentWithoutConsent() async {
        let consent = Consent()
        consent.granted = false
        let proposer = Proposer([term("a", "b")])
        let session = ExternalAIGlossarySession(consent: consent, proposer: proposer)
        session.document = .init(
            captions: [SubtitleSegment(index: 1, start: 0, end: 1, text: "a")],
            revision: 1, projectID: consent.projectID, addGlossary: { _ in 1 }
        )
        session.coordinator.prepare()
        session.coordinator.confirmSend()
        await session.coordinator.waitForRun()
        #expect(session.coordinator.state == .consentRequired)
        #expect(proposer.calls == 0)
    }
}
