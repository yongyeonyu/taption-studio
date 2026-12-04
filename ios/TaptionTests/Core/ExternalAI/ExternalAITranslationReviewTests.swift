import Foundation
import Testing
@testable import Taption

// FEAT-028 Phase 3 (translation review). No test touches the network or a real key.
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

private struct Reviewer: ExternalAITranslationReviewing {
    let answer: @Sendable (ExternalAITranslationReviewChunk) async
        -> Result<[ExternalAIPolishLine], ExternalAITransportFailure>
    func reviewTranslation(_ chunk: ExternalAITranslationReviewChunk) async
        -> Result<[ExternalAIPolishLine], ExternalAITransportFailure> {
        await answer(chunk)
    }
}

private func improved(_ chunk: ExternalAITranslationReviewChunk)
    -> Result<[ExternalAIPolishLine], ExternalAITransportFailure> {
    .success(chunk.cues.enumerated().map { ExternalAIPolishLine(n: $0.offset, text: $0.element.translation + "!") })
}

private func makeTrack(count: Int, revision: Int = 3, stale: Bool = false, failedIndex: Int? = nil) -> SubtitleTranslationTrack {
    SubtitleTranslationTrack(
        sourceRevision: revision,
        sourceLanguage: .init(languageTag: "en", origin: .importMetadata),
        targetLanguageTag: "ko",
        providerID: .apple,
        outputStyle: .translatedOnly,
        isStale: stale,
        cues: (0..<count).map { index in
            SubtitleTranslationCue(
                sourceSegment: SubtitleSegment(
                    index: index + 1, start: Double(index), end: Double(index) + 0.9, text: "line \(index)"
                ),
                translatedText: "번역 \(index)",
                requestSucceeded: index != failedIndex,
                failureDetail: nil
            )
        }
    )
}

@MainActor
private final class Project {
    var track: SubtitleTranslationTrack
    var consent = true
    var applied: [[ExternalAIPolishChange]] = []
    init(count: Int) { track = makeTrack(count: count) }

    func coordinator(_ reviewer: Reviewer) -> ExternalAITranslationReviewCoordinator {
        ExternalAITranslationReviewCoordinator(dependencies: .init(
            snapshot: { ExternalAITranslationReviewSnapshot(track: self.track) },
            isCurrent: { ExternalAITranslationReviewSnapshot(track: self.track) == $0 },
            isConsentGranted: { self.consent },
            reviewer: reviewer,
            apply: { changes in
                guard let next = self.track.applyingReviewedTranslations(changes) else { return 0 }
                self.track = next
                self.applied.append(changes)
                return changes.count
            }
        ))
    }
}

@MainActor
struct ExternalAITranslationReviewTests {
    @Test func onlyCompleteCurrentTracksAreReviewable() {
        #expect(ExternalAITranslationReviewSnapshot(track: makeTrack(count: 2)) != nil)
        #expect(ExternalAITranslationReviewSnapshot(track: makeTrack(count: 2, stale: true)) == nil)
        #expect(ExternalAITranslationReviewSnapshot(track: makeTrack(count: 2, failedIndex: 1)) == nil)
        #expect(ExternalAITranslationReviewSnapshot(track: makeTrack(count: 0)) == nil)
    }

    @Test func chunksCoverEveryCueOnceWithSourceContext() throws {
        let snapshot = try #require(ExternalAITranslationReviewSnapshot(track: makeTrack(count: 150)))
        let chunks = ExternalAITranslationReviewChunkPlanner.chunks(for: snapshot)
        #expect(chunks.flatMap(\.cues) == snapshot.cues)
        #expect(chunks.map(\.cues.count) == [60, 60, 30])
        #expect(chunks[1].contextBefore == ["line 57", "line 58", "line 59"])
        #expect(chunks[1].contextAfter == ["line 120", "line 121", "line 122"])
        #expect(chunks.allSatisfy { $0.sourceLanguage == "en" && $0.targetLanguage == "ko" })
    }

    @Test func validatorRejectsWrongShapeAndKeepsUnusableLines() {
        let cues = [
            ExternalAITranslationReviewCue(id: UUID(), source: "a", translation: "가"),
            ExternalAITranslationReviewCue(id: UUID(), source: "b", translation: "나"),
            ExternalAITranslationReviewCue(id: UUID(), source: "c", translation: "다")
        ]
        let chunk = ExternalAITranslationReviewChunk(
            sourceLanguage: "en", targetLanguage: "ko", cues: cues, contextBefore: [], contextAfter: []
        )
        #expect(ExternalAITranslationReviewValidator.changes(from: [.init(n: 0, text: "x")], for: chunk) == nil)
        #expect(ExternalAITranslationReviewValidator.changes(
            from: [.init(n: 1, text: "x"), .init(n: 0, text: "y"), .init(n: 2, text: "z")], for: chunk) == nil)
        let changes = ExternalAITranslationReviewValidator.changes(
            from: [.init(n: 0, text: "가가"), .init(n: 1, text: "나"), .init(n: 2, text: "00:01 --> 00:02")],
            for: chunk
        )
        #expect(changes == [ExternalAIPolishChange(id: cues[0].id, before: "가", after: "가가")])
    }

    @Test func applyChangesOnlyTranslationsAndRefusesStaleChanges() throws {
        let track = makeTrack(count: 3)
        let target = track.cues[1]
        let next = try #require(track.applyingReviewedTranslations([
            .init(id: target.id, before: "번역 1", after: "고친 번역")
        ]))
        #expect(next.id == track.id)
        #expect(next.sourceRevision == track.sourceRevision)
        #expect(next.providerID == track.providerID)
        #expect(next.cues.map(\.sourceSegment) == track.cues.map(\.sourceSegment))
        #expect(next.cues.map(\.translatedText) == ["번역 0", "고친 번역", "번역 2"])
        #expect(track.applyingReviewedTranslations([.init(id: target.id, before: "다른 글", after: "x")]) == nil)
        #expect(track.applyingReviewedTranslations([.init(id: UUID(), before: "번역 1", after: "x")]) == nil)
        #expect(track.applyingReviewedTranslations([
            .init(id: target.id, before: "번역 1", after: "x"), .init(id: target.id, before: "번역 1", after: "y")
        ]) == nil)
        #expect(track.applyingReviewedTranslations([]) == nil)
    }

    @Test func runProposesAndAppliesOnceOnlyAfterAccept() async {
        let project = Project(count: 70)
        let coordinator = project.coordinator(Reviewer { improved($0) })
        coordinator.prepare()
        guard case .confirming(cues: 70, characters: _) = coordinator.state else {
            Issue.record("no confirmation"); return
        }
        coordinator.confirmSend()
        await coordinator.waitForRun()
        guard case .proposalReady(let proposal) = coordinator.state else { Issue.record("no proposal"); return }
        #expect(proposal.changes.count == 70)
        #expect(project.applied.isEmpty)
        let ids = Set(project.track.cues.prefix(2).map(\.id))
        coordinator.accept(ids)
        #expect(coordinator.state == .applied(count: 2))
        #expect(project.applied.count == 1)
        #expect(project.track.cues[0].translatedText == "번역 0!")
        #expect(project.track.cues[2].translatedText == "번역 2")
    }

    @Test func nothingIsSentWithoutConsentOrConfirmation() async {
        let project = Project(count: 2)
        let coordinator = project.coordinator(Reviewer { _ in Issue.record("sent"); return .failure(.cancelled) })
        coordinator.prepare()
        coordinator.cancel()
        coordinator.confirmSend()
        project.consent = false
        coordinator.prepare()
        #expect(coordinator.state == .consentRequired)
        project.consent = true
        coordinator.prepare()
        project.consent = false
        coordinator.confirmSend()
        await coordinator.waitForRun()
        #expect(coordinator.state == .consentRequired)
    }

    @Test func trackChangeAfterProposalMakesItStale() async {
        let project = Project(count: 2)
        let coordinator = project.coordinator(Reviewer { improved($0) })
        coordinator.prepare()
        coordinator.confirmSend()
        await coordinator.waitForRun()
        project.track = makeTrack(count: 2, revision: 4)
        coordinator.accept(Set(project.track.cues.map(\.id)))
        #expect(coordinator.state == .stale)
        #expect(project.applied.isEmpty)
    }

    @Test func failureKeepsCompletedChunks() async {
        let project = Project(count: 70)
        let partial = project.coordinator(Reviewer { $0.cues.count == 60 ? improved($0) : .failure(.rateLimited) })
        partial.prepare()
        partial.confirmSend()
        await partial.waitForRun()
        guard case .proposalReady(let proposal) = partial.state else { Issue.record("no partial proposal"); return }
        #expect(proposal.changes.count == 60)
        #expect(proposal.stoppedBy == .rateLimited)

        let failed = project.coordinator(Reviewer { _ in .failure(.offline) })
        failed.prepare()
        failed.confirmSend()
        await failed.waitForRun()
        #expect(failed.state == .failed(.offline))
    }

    @Test func requestCarriesSourceAndTranslationOnly() throws {
        let cue = ExternalAITranslationReviewCue(id: UUID(), source: "Hello", translation: "안녕")
        let transport = ExternalAIClaudeTransport(credentials: KeyStore(), http: HTTP(200, ""))
        let request = try transport.translationReviewRequest(
            .init(sourceLanguage: "en", targetLanguage: "ko", cues: [cue], contextBefore: [], contextAfter: []),
            key: "k"
        )
        #expect(request.httpMethod == "POST")
        #expect(request.url?.path == "/v1/messages")
        let body = try #require(try JSONSerialization.jsonObject(with: request.httpBody!) as? [String: Any])
        #expect(Set(body.keys) == ["model", "max_tokens", "system", "output_config", "messages"])
        #expect(body["system"] as? String == ExternalAIClaudeTransport.translationReviewInstruction)
        let text = String(decoding: request.httpBody!, as: UTF8.self)
        #expect(text.contains("Hello") && text.contains("안녕") && text.contains("target_language"))
        #expect(!text.contains(cue.id.uuidString))
    }

    @Test func transportMapsAnswerAndErrors() async {
        let chunk = ExternalAITranslationReviewChunk(
            sourceLanguage: "en", targetLanguage: "ko",
            cues: [.init(id: UUID(), source: "Hi", translation: "안녕")], contextBefore: [], contextAfter: []
        )
        let answer = #"{"lines":[{"n":0,"text":"안녕하세요"}]}"#
        let ok = try? JSONSerialization.data(withJSONObject: [
            "content": [["type": "text", "text": answer]], "stop_reason": "end_turn"
        ])
        let good = ExternalAIClaudeTransport(
            credentials: KeyStore(), http: HTTP(200, String(decoding: ok ?? Data(), as: UTF8.self))
        )
        #expect(await good.reviewTranslation(chunk) == .success([.init(n: 0, text: "안녕하세요")]))
        let limited = ExternalAIClaudeTransport(
            credentials: KeyStore(), http: HTTP(429, #"{"error":{"type":"rate_limit_error"}}"#)
        )
        #expect(await limited.reviewTranslation(chunk) == .failure(.rateLimited))
    }
}
