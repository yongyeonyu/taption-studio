import Foundation
import Testing
@testable import Taption

// FEAT-028 Phase 3 speaker review and the shared proposal engine (ADR
// BYOA1213P3). No test touches the network or a real key.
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

private struct Reviewer: ExternalAISpeakerReviewing {
    let answer: @Sendable (ExternalAISpeakerReviewChunk) async
        -> Result<[ExternalAISpeakerReviewFlag], ExternalAITransportFailure>
    func reviewSpeakers(_ chunk: ExternalAISpeakerReviewChunk) async
        -> Result<[ExternalAISpeakerReviewFlag], ExternalAITransportFailure> {
        await answer(chunk)
    }
}

/// Flags every row whose label is `A` as `B`.
private func flipAToB(_ chunk: ExternalAISpeakerReviewChunk)
    -> Result<[ExternalAISpeakerReviewFlag], ExternalAITransportFailure> {
    .success(chunk.lines.enumerated().compactMap { $0.element.label == "A" ? .init(n: $0.offset, speaker: "B") : nil })
}

private final class Consent: ExternalAIConsentStoring, @unchecked Sendable {
    let projectID = UUID()
    func isConsentGranted(projectID: UUID) -> Bool { projectID == self.projectID }
    func setConsent(_ granted: Bool, projectID: UUID) {}
}

private func cue(_ text: String, _ speaker: String?) -> ExternalAISpeakerReviewCue {
    ExternalAISpeakerReviewCue(id: UUID(), text: text, speaker: speaker)
}

@MainActor
private final class Document {
    var revision = 1
    var consent = true
    var applied: [[ExternalAISpeakerReviewChange]] = []
    let cues: [ExternalAISpeakerReviewCue]
    init(count: Int) { cues = (0..<count).map { cue("line \($0)", $0.isMultiple(of: 2) ? "00" : "01") } }

    func coordinator(_ reviewer: Reviewer) -> ExternalAIProposalCoordinator<ExternalAISpeakerReviewTask> {
        .init(dependencies: .init(
            snapshot: { ExternalAISpeakerReviewSnapshot(sourceRevision: self.revision, language: "ko", cues: self.cues) },
            currentRevision: { self.revision },
            isConsentGranted: { self.consent },
            request: { await reviewer.reviewSpeakers($0) },
            apply: { self.applied.append($0); return $0.count }
        ))
    }
}

@MainActor
struct ExternalAISpeakerReviewTests {
    @Test func speakersBecomeOpaqueLabelsAndOneSpeakerIsNothingToReview() throws {
        let snapshot = try #require(ExternalAISpeakerReviewSnapshot(
            sourceRevision: 1, language: nil,
            cues: [cue("hi", "01"), cue("hey", "00"), cue("so", nil), cue("ok", "01")]
        ))
        #expect(snapshot.labelBySpeaker == ["01": "A", "00": "B"])
        #expect(snapshot.labels == ["A", "B"])
        let chunk = try #require(ExternalAISpeakerReviewTask.chunks(for: snapshot).first)
        #expect(chunk.lines.map(\.label) == ["A", "B", nil, "A"])
        #expect(ExternalAISpeakerReviewSnapshot(sourceRevision: 1, language: nil, cues: [cue("a", "00"), cue("b", nil)]) == nil)
        #expect(ExternalAISpeakerReviewSnapshot.label(at: 25) == "Z")
        #expect(ExternalAISpeakerReviewSnapshot.label(at: 26) == "S27")
    }

    @Test func chunksCoverEveryRowOnceWithContext() throws {
        let document = Document(count: 170)
        let snapshot = try #require(ExternalAISpeakerReviewSnapshot(sourceRevision: 1, language: nil, cues: document.cues))
        let chunks = ExternalAISpeakerReviewTask.chunks(for: snapshot)
        #expect(chunks.flatMap(\.lines).map(\.id) == document.cues.map(\.id))
        #expect(chunks.map(\.lines.count) == [80, 80, 10])
        #expect(chunks[1].contextBefore.map(\.text) == ["line 76", "line 77", "line 78", "line 79"])
        #expect(chunks[1].contextAfter.count == 4)
    }

    @Test func answerOutsideTheContractIsRejectedAndUnusableFlagsAreDropped() throws {
        let snapshot = try #require(ExternalAISpeakerReviewSnapshot(
            sourceRevision: 1, language: nil, cues: [cue("a", "00"), cue("b", "01"), cue("c", nil)]))
        let chunk = try #require(ExternalAISpeakerReviewTask.chunks(for: snapshot).first)
        #expect(ExternalAISpeakerReviewTask.changes(from: [.init(n: 3, speaker: "A")], for: chunk) == nil)
        #expect(ExternalAISpeakerReviewTask.changes(
            from: [.init(n: 0, speaker: "B"), .init(n: 0, speaker: "B")], for: chunk) == nil)
        let changes = try #require(ExternalAISpeakerReviewTask.changes(
            from: [.init(n: 2, speaker: "A"), .init(n: 0, speaker: "A"), .init(n: 1, speaker: "Q")],
            for: chunk))
        // n=0 keeps its own label (dropped), n=1 names an unknown label (dropped).
        #expect(changes == [.init(id: chunk.lines[2].id, text: "c", beforeSpeaker: nil, afterSpeaker: "00")])
    }

    @Test func engineProposesAndAppliesOnceOnlyAfterAccept() async {
        let document = Document(count: 90)
        let coordinator = document.coordinator(Reviewer { flipAToB($0) })
        coordinator.prepare()
        #expect(coordinator.state == .confirming(.init(
            items: 90, characters: document.cues.reduce(0) { $0 + $1.text.count })))
        coordinator.confirmSend()
        await coordinator.waitForRun()
        guard case .proposalReady(let proposal) = coordinator.state else { Issue.record("no proposal"); return }
        #expect(proposal.changes.count == 45)
        #expect(proposal.changes.allSatisfy { $0.beforeSpeaker == "00" && $0.afterSpeaker == "01" })
        #expect(document.applied.isEmpty)
        coordinator.accept([document.cues[0].id])
        #expect(document.applied.map { $0.map(\.id) } == [[document.cues[0].id]])
        #expect(coordinator.state == .applied(count: 1))
    }

    @Test func engineSendsNothingWithoutConsentOrConfirmationAndRefusesStale() async {
        let document = Document(count: 4)
        let silent = document.coordinator(Reviewer { _ in Issue.record("sent"); return .failure(.cancelled) })
        silent.prepare()
        silent.cancel()
        silent.confirmSend()
        document.consent = false
        silent.prepare()
        #expect(silent.state == .consentRequired)
        document.consent = true
        silent.prepare()
        document.revision = 2
        silent.confirmSend()
        #expect(silent.state == .stale)

        let stale = document.coordinator(Reviewer { flipAToB($0) })
        stale.prepare()
        stale.confirmSend()
        await stale.waitForRun()
        document.revision = 3
        stale.accept(Set(document.cues.map(\.id)))
        #expect(stale.state == .stale)
        #expect(document.applied.isEmpty)
    }

    @Test func engineKeepsCompletedChunksAndReportsTheFirstFailure() async {
        let document = Document(count: 90)
        let partial = document.coordinator(Reviewer { $0.lines.count == 80 ? flipAToB($0) : .failure(.rateLimited) })
        partial.prepare()
        partial.confirmSend()
        await partial.waitForRun()
        guard case .proposalReady(let proposal) = partial.state else { Issue.record("no partial proposal"); return }
        #expect(proposal.completedChunks == 1)
        #expect(proposal.stoppedBy == .rateLimited)

        let failed = document.coordinator(Reviewer { _ in .failure(.offline) })
        failed.prepare()
        failed.confirmSend()
        await failed.waitForRun()
        #expect(failed.state == .failed(.offline))
    }

    @Test func requestCarriesLabelsNeverStoredSpeakersOrIDs() throws {
        let rows = [cue("안녕", "01"), cue("네", "00")]
        let snapshot = try #require(ExternalAISpeakerReviewSnapshot(sourceRevision: 1, language: "ko", cues: rows))
        let chunk = try #require(ExternalAISpeakerReviewTask.chunks(for: snapshot).first)
        let request = try ExternalAIClaudeTransport(credentials: KeyStore(), http: HTTP(200, ""))
            .speakerReviewRequest(chunk, key: "k")
        #expect(request.url?.path == "/v1/messages")
        let body = try #require(try JSONSerialization.jsonObject(with: request.httpBody!) as? [String: Any])
        let messages = try #require(body["messages"] as? [[String: Any]])
        let content = try #require(messages.first?["content"] as? String)
        let payload = try #require(try JSONSerialization.jsonObject(with: Data(content.utf8)) as? [String: Any])
        #expect(payload["speakers"] as? [String] == ["A", "B"])
        let lines = try #require(payload["lines"] as? [[String: Any]])
        #expect(lines.compactMap { $0["speaker"] as? String } == ["A", "B"])
        let text = String(decoding: request.httpBody!, as: UTF8.self)
        #expect(!rows.contains { text.contains($0.id.uuidString) })
        #expect(!text.contains(#""speaker":"00""#) && !text.contains(#""speaker":"01""#))
    }

    @Test func outcomeAcceptsOnlyACompleteAnswer() async throws {
        let snapshot = try #require(ExternalAISpeakerReviewSnapshot(
            sourceRevision: 1, language: nil, cues: [cue("a", "00"), cue("b", "01")]))
        let chunk = try #require(ExternalAISpeakerReviewTask.chunks(for: snapshot).first)
        func outcome(_ status: Int, _ body: String) async -> Result<[ExternalAISpeakerReviewFlag], ExternalAITransportFailure> {
            await ExternalAIClaudeTransport(credentials: KeyStore(), http: HTTP(status, body)).reviewSpeakers(chunk)
        }
        func message(_ stop: String) -> String {
            #"{"content":[{"type":"text","text":"{\"flags\":[{\"n\":1,\"speaker\":\"A\"}]}"}],"stop_reason":"\#(stop)"}"#
        }
        #expect(await outcome(200, message("end_turn")) == .success([.init(n: 1, speaker: "A")]))
        #expect(await outcome(200, message("max_tokens")) == .failure(.unexpectedResponse))
        #expect(await outcome(401, #"{"error":{"type":"authentication_error"}}"#) == .failure(.invalidCredential))
    }

    @Test func sessionSkipsMixedRowsAndAcceptedChangeIsOneUndoOnTheRealDocument() async throws {
        let model = ContentViewModel(previewMode: true)
        let first = SubtitleSegment(index: 1, start: 0, end: 1, text: "who are you", speaker: "00")
        let second = SubtitleSegment(index: 2, start: 1, end: 2, text: "I am the host", speaker: "00")
        let mixed = SubtitleSegment(
            index: 3, start: 2, end: 3, text: "a\nb", speaker: "01", speakerLineAssignments: ["01", "00"])
        let third = SubtitleSegment(index: 4, start: 3, end: 4, text: "welcome", speaker: "01")
        model.subtitles = [first, second, mixed, third]

        let consent = Consent()
        let session = ExternalAISpeakerReviewSession(
            consent: consent,
            reviewer: Reviewer { _ in .success([.init(n: 1, speaker: "B")]) }
        )
        session.document = .init(
            captions: model.subtitles, revision: 1, language: "en", projectID: consent.projectID,
            speakerEdit: SubtitleBulkSpeakerEditBridge { model.applySubtitleBulkSpeakerEdits($0) })
        #expect(session.snapshot?.cues.map(\.id) == [first.id, second.id, third.id])

        session.coordinator.prepare()
        session.coordinator.confirmSend()
        await session.coordinator.waitForRun()
        session.coordinator.accept([second.id])
        #expect(session.coordinator.state == .applied(count: 1))
        #expect(model.subtitles.map(\.speaker) == ["00", "01", "01", "01"])
        #expect(model.subtitles.map(\.text) == [first.text, second.text, mixed.text, third.text])
        #expect(model.subtitles.map(\.start) == [0, 1, 2, 3])
        #expect(model.undoSubtitleEdit())
        #expect(model.subtitles.map(\.speaker) == ["00", "00", "01", "01"])
    }

    @Test func bulkSpeakerEditSkipsRowsThatChangedSinceThePlan() {
        let model = ContentViewModel(previewMode: true)
        let row = SubtitleSegment(index: 1, start: 0, end: 1, text: "a", speaker: "00")
        let mixed = SubtitleSegment(
            index: 2, start: 1, end: 2, text: "a\nb", speaker: "00", speakerLineAssignments: ["00", "01"])
        model.subtitles = [row, mixed]
        let outcome = model.applySubtitleBulkSpeakerEdits([
            .init(id: row.id, beforeSpeaker: "01", afterSpeaker: "02"),
            .init(id: mixed.id, beforeSpeaker: "00", afterSpeaker: "01"),
            .init(id: UUID(), beforeSpeaker: nil, afterSpeaker: "01")
        ])
        #expect(outcome == SubtitleBulkTextEditOutcome(appliedCount: 0, skippedCount: 3))
        #expect(model.subtitles == [row, mixed])
        #expect(!model.undoSubtitleEdit())
    }
}
