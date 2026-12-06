import Foundation
import Testing
@testable import Taption

// FEAT-028 Phase 3 translation review session. No test touches the network or a real key.
private final class Consent: ExternalAIConsentStoring, @unchecked Sendable {
    let projectID = UUID()
    func isConsentGranted(projectID: UUID) -> Bool { projectID == self.projectID }
    func setConsent(_ granted: Bool, projectID: UUID) {}
}

private final class NoKey: ExternalAICredentialStoring, @unchecked Sendable {
    func readKey(for provider: AIProviderID) throws -> String? { nil }
    func saveKey(_ key: String, for provider: AIProviderID) throws {}
    func deleteKey(for provider: AIProviderID) throws {}
}

private struct Reviewer: ExternalAITranslationReviewing {
    let answer: @Sendable (ExternalAITranslationReviewChunk) async
        -> Result<[ExternalAIPolishLine], ExternalAITransportFailure>
    func reviewTranslation(_ chunk: ExternalAITranslationReviewChunk) async
        -> Result<[ExternalAIPolishLine], ExternalAITransportFailure> {
        await answer(chunk)
    }

    static let exclaim = Reviewer { chunk in
        .success(chunk.cues.enumerated().map {
            ExternalAIPolishLine(n: $0.offset, text: $0.element.translation + "!")
        })
    }
}

@MainActor
private struct Fixture {
    let model = ContentViewModel(previewMode: false)
    let consent = Consent()
    let source: [SubtitleSegment]
    let session: ExternalAITranslationReviewSession

    init(reviewer: Reviewer = .exclaim) throws {
        source = [
            SubtitleSegment(index: 1, start: 0, end: 1, text: "원문 하나", speaker: "화자 1"),
            SubtitleSegment(index: 2, start: 1, end: 2, text: "원문 둘", speaker: "화자 2")
        ]
        model.subtitles = source
        model.setSubtitleTranslationEnabled(true)
        _ = model.addSubtitleTranslationTarget("en")
        let revision = model.subtitleSourceRevision
        let track = try #require(SubtitleTranslationTrackBuilder.build(
            sourceSegments: source,
            sourceRevision: revision,
            sourceLanguage: .init(languageTag: "ko", origin: .importMetadata),
            targetLanguageTag: "en",
            providerID: model.subtitleTranslationState.providerID,
            outputStyle: model.subtitleTranslationState.outputStyle,
            responses: source.enumerated().map {
                .init(clientIdentifier: $0.element.id.uuidString, translatedText: "line \($0.offset)")
            }
        ))
        try #require(model.installSubtitleTranslationRunResult(SubtitleTranslationRunResult(
            generationID: UUID(), sourceRevision: revision, tracks: [track], failures: [:]
        )))
        session = ExternalAITranslationReviewSession(
            consent: consent, credentials: NoKey(), reviewer: reviewer
        )
        session.document.projectID = consent.projectID
        session.document.bridge = SubtitleTranslationReviewBridge(projectURL: nil) { [model] in
            model.replaceReviewedSubtitleTranslationTrack($0)
        }
        refresh()
    }

    func refresh() {
        session.document.state = model.subtitleTranslationState
    }

    var track: SubtitleTranslationTrack? { model.subtitleTranslationState.activeTrack }

    /// Runs a review and accepts every change; returns the applied track.
    func applyAll() async throws -> SubtitleTranslationTrack {
        let coordinator = session.coordinator
        coordinator.prepare()
        coordinator.confirmSend()
        await coordinator.waitForRun()
        guard case .proposalReady(let proposal) = coordinator.state else {
            throw CocoaError(.featureUnsupported)
        }
        coordinator.accept(Set(proposal.changes.map(\.id)))
        #expect(coordinator.state == .applied(count: proposal.changes.count))
        refresh()
        return try #require(track)
    }

    /// Saves the translation state the way a project save does and reads the
    /// sidecar back: the translated texts of the first stored track.
    func savedAndReopenedTexts() throws -> [String] {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("BYOA1204P3-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let projectURL = root.appendingPathComponent("Undo.fcpxml")
        #expect(SubtitleTranslationTrackStore.save(model.subtitleTranslationState, projectURL: projectURL))
        let restored = try #require(SubtitleTranslationTrackStore.restore(projectURL: projectURL))
        return restored.tracks.first?.cues.map(\.translatedText) ?? []
    }
}

@MainActor
@Suite("External AI translation review session")
struct ExternalAITranslationReviewSessionTests {
    @Test func withoutConsentNothingIsPreparedOrSent() async throws {
        let fixture = try Fixture(reviewer: Reviewer { _ in
            Issue.record("sent without consent")
            return .failure(.cancelled)
        })
        fixture.session.document.projectID = UUID()
        let coordinator = fixture.session.coordinator
        coordinator.prepare()
        #expect(coordinator.state == .consentRequired)
        coordinator.confirmSend()
        await coordinator.waitForRun()
        #expect(coordinator.state == .consentRequired)

        fixture.session.document.projectID = nil
        coordinator.prepare()
        #expect(coordinator.state == .consentRequired)
    }

    @Test func applyRewritesOnlyTheActiveTrackAndKeepsSourceSubtitles() async throws {
        let fixture = try Fixture()
        let before = try #require(fixture.track)
        let coordinator = fixture.session.coordinator
        coordinator.prepare()
        guard case .confirming(cues: 2, characters: _) = coordinator.state else {
            Issue.record("no confirmation: \(coordinator.state)"); return
        }
        coordinator.confirmSend()
        await coordinator.waitForRun()
        guard case .proposalReady(let proposal) = coordinator.state else {
            Issue.record("no proposal: \(coordinator.state)"); return
        }
        #expect(proposal.changes.count == 2)
        #expect(fixture.track == before)

        coordinator.accept([before.cues[0].id])
        #expect(coordinator.state == .applied(count: 1))
        let after = try #require(fixture.track)
        #expect(after.id == before.id)
        #expect(after.cues.map(\.translatedText) == ["line 0!", "line 1"])
        #expect(after.cues.map(\.sourceSegment) == before.cues.map(\.sourceSegment))
        #expect(fixture.model.subtitles == fixture.source)
        #expect(fixture.model.hasUnsavedSubtitleTranslationChanges)
    }

    @Test func applyIsOneUndoStepAndRedoAppliesItAgain() async throws {
        let fixture = try Fixture()
        let model = fixture.model
        let before = try #require(fixture.track)
        let savedState = model.subtitleTranslationState
        model.savedSubtitleTranslationState = savedState
        model.hasUnsavedSubtitleTranslationChanges = false
        let revision = model.subtitleSourceRevision
        let undoCount = model.subtitleEditHistory.undoCount

        let applied = try await fixture.applyAll()
        #expect(applied.cues.map(\.translatedText) == ["line 0!", "line 1!"])
        #expect(model.subtitleEditHistory.undoCount == undoCount + 1)
        #expect(model.canUndoSubtitleEdit)
        #expect(model.hasUnsavedSubtitleTranslationChanges)

        #expect(model.undoSubtitleEdit())
        #expect(fixture.track == before)
        #expect(model.subtitleTranslationState == savedState)
        #expect(!model.hasUnsavedSubtitleTranslationChanges)
        #expect(model.subtitles == fixture.source)
        #expect(model.subtitleSourceRevision == revision)
        #expect(model.activeSubtitleTranslationSegments()?.map(\.text) == ["line 0", "line 1"])
        #expect(model.subtitleEditHistory.undoCount == undoCount)
        #expect(try fixture.savedAndReopenedTexts() == ["line 0", "line 1"])

        #expect(model.redoSubtitleEdit())
        #expect(fixture.track == applied)
        #expect(model.hasUnsavedSubtitleTranslationChanges)
        #expect(model.subtitles == fixture.source)
        #expect(model.subtitleSourceRevision == revision)
        #expect(model.activeSubtitleTranslationSegments()?.map(\.text) == ["line 0!", "line 1!"])
        #expect(try fixture.savedAndReopenedTexts() == ["line 0!", "line 1!"])

        #expect(model.undoSubtitleEdit())
        #expect(fixture.track == before)
    }

    /// Retained preview/timeline rows are keyed by this token, so it has to
    /// follow the translated text while the track ID and source stay the same.
    @Test func presentationRevisionFollowsTheTranslatedTextThroughApplyUndoAndRedo() async throws {
        let fixture = try Fixture()
        let model = fixture.model
        let sourceRevision = model.subtitleSourceRevision
        let original = try #require(model.subtitleTranslationPresentationRevision)

        let appliedTrack = try await fixture.applyAll()
        let applied = try #require(model.subtitleTranslationPresentationRevision)
        #expect(applied != original)
        #expect(appliedTrack.id == fixture.track?.id)
        #expect(model.subtitleSourceRevision == sourceRevision)

        #expect(model.undoSubtitleEdit())
        #expect(model.subtitleTranslationPresentationRevision == original)
        #expect(model.redoSubtitleEdit())
        #expect(model.subtitleTranslationPresentationRevision == applied)
    }

    @Test func undoLeavesARemovedOrChangedTrackAlone() async throws {
        let fixture = try Fixture()
        let model = fixture.model
        let applied = try await fixture.applyAll()

        // A text that no longer matches the entry: nothing is restored.
        let other = try #require(applied.applyingReviewedTranslations([
            .init(id: applied.cues[0].id, before: "line 0!", after: "other")
        ]))
        var state = model.subtitleTranslationState
        state.tracks = [other]
        model.publishSubtitleTranslationState(state)
        #expect(model.undoSubtitleEdit())
        #expect(fixture.track == other)

        #expect(model.redoSubtitleEdit())
        #expect(fixture.track == other)
        model.removeSubtitleTranslationTarget("en")
        #expect(model.undoSubtitleEdit())
        #expect(model.subtitleTranslationState.tracks.isEmpty)
        #expect(model.subtitles == fixture.source)
    }

    @Test func sourceEditAfterProposalIsStaleAndAppliesNothing() async throws {
        let fixture = try Fixture()
        let coordinator = fixture.session.coordinator
        coordinator.prepare()
        coordinator.confirmSend()
        await coordinator.waitForRun()
        guard case .proposalReady(let proposal) = coordinator.state else {
            Issue.record("no proposal: \(coordinator.state)"); return
        }
        fixture.model.subtitles[0] = fixture.model.subtitles[0].updatingText("수정")
        fixture.refresh()
        coordinator.accept(Set(proposal.changes.map(\.id)))
        #expect(coordinator.state == .stale)
        #expect(fixture.model.subtitleTranslationState.tracks.allSatisfy {
            $0.cues.allSatisfy { !$0.translatedText.hasSuffix("!") }
        })
    }

    @Test func ownerRefusesTracksThatChangeSourceOrAreUnknown() throws {
        let fixture = try Fixture()
        let track = try #require(fixture.track)
        var foreign = try #require(track.applyingReviewedTranslations([
            .init(id: track.cues[0].id, before: "line 0", after: "x")
        ]))
        foreign = SubtitleTranslationTrack(
            sourceRevision: foreign.sourceRevision,
            sourceLanguage: foreign.sourceLanguage,
            targetLanguageTag: foreign.targetLanguageTag,
            providerID: foreign.providerID,
            outputStyle: foreign.outputStyle,
            isStale: false,
            cues: foreign.cues
        )
        #expect(!fixture.model.replaceReviewedSubtitleTranslationTrack(foreign))

        let tampered = SubtitleTranslationTrack(
            id: track.id,
            sourceTrackID: track.sourceTrackID,
            sourceRevision: track.sourceRevision,
            sourceLanguage: track.sourceLanguage,
            targetLanguageTag: track.targetLanguageTag,
            providerID: track.providerID,
            outputStyle: track.outputStyle,
            createdAt: track.createdAt,
            isStale: false,
            cues: track.cues.map {
                SubtitleTranslationCue(
                    sourceSegment: $0.sourceSegment.updatingText("바뀐 원문"),
                    translatedText: $0.translatedText,
                    requestSucceeded: true,
                    failureDetail: nil
                )
            }
        )
        #expect(!fixture.model.replaceReviewedSubtitleTranslationTrack(tampered))
        #expect(fixture.track == track)
        #expect(fixture.model.subtitles == fixture.source)
    }

    @Test func stateWithoutEnabledActiveTrackOffersNothing() throws {
        let fixture = try Fixture()
        #expect(fixture.session.snapshot != nil)
        fixture.session.document.state.isEnabled = false
        #expect(fixture.session.snapshot == nil)
        #expect(!fixture.session.hasStoredKey)
    }
}
