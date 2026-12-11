import Foundation
import Testing
@testable import Taption
import TaptionSpeechRuntimeKit
import TaptionSubtitlePolicy

// QWNOPN1208. The model is a fake polisher: nothing is loaded or downloaded.
private struct FakePolisher: ExternalAITextPolishing {
    let answer: @Sendable (ExternalAIPolishChunk) -> Result<[ExternalAIPolishLine], ExternalAITransportFailure>
    func polish(_ chunk: ExternalAIPolishChunk) async -> Result<[ExternalAIPolishLine], ExternalAITransportFailure> {
        answer(chunk)
    }
}

private final class Flag: @unchecked Sendable {
    private let lock = NSLock()
    private var value = 0
    func bump() { lock.withLock { value += 1 } }
    var count: Int { lock.withLock { value } }
}

private func replacing(_ pairs: [String: String]) -> FakePolisher {
    FakePolisher { chunk in
        .success(chunk.cues.enumerated().map { ExternalAIPolishLine(n: $0.offset, text: pairs[$0.element.text] ?? $0.element.text) })
    }
}

struct LocalLLMProofreadingProviderTests {
    @Test func changedWordBecomesOneCandidateOnTheOriginalRange() {
        let id = UUID()
        let found = LocalLLMProofreadingProvider.wordCandidates(
            segmentID: id, text: "I recieve the mail today", polished: "I receive the mail today"
        )
        #expect(found.count == 1)
        #expect(found.first?.originalWord == "recieve")
        #expect(found.first?.suggestions == ["receive"])
        #expect(found.first?.wordRange == NSRange(location: 2, length: 7))
        #expect(found.first?.sources == [.localLLM])
        #expect(found.first?.sourceText == "I recieve the mail today")
    }

    @Test func rewrittenRespacedOrReorderedLinesGiveNoCandidate() {
        let id = UUID()
        func found(_ text: String, _ polished: String) -> Int {
            LocalLLMProofreadingProvider.wordCandidates(segmentID: id, text: text, polished: polished).count
        }
        #expect(found("this is fine", "this is fine") == 0)
        #expect(found("alot of time here", "a lot of time here") == 0)
        #expect(found("one two three four", "uno dos tres four") == 0)
        #expect(found("short", String(repeating: "x", count: 80)) == 0)
    }

    @Test func modelFailureOrBusyDeviceAddsNothingAndKeepsTheModelUntouched() async {
        let cues = [SubtitleProofreadingScanCue(segmentID: UUID(), text: "I recieve the mail today")]
        let finished = Flag()
        let unavailable = await LocalLLMProofreadingProvider.candidates(
            in: cues, polisher: FakePolisher { _ in .failure(.modelUnavailable) },
            isBlocked: { false }, finish: { finished.bump() }
        )
        #expect(unavailable.isEmpty)
        // A polish call was made, so the pool is released (a no-op when empty).
        #expect(finished.count == 1)
        let asked = Flag()
        let busy = await LocalLLMProofreadingProvider.candidates(
            in: cues, polisher: FakePolisher { _ in asked.bump(); return .failure(.cancelled) },
            isBlocked: { true }, waitNanoseconds: 1, maximumWaits: 3, finish: { finished.bump() }
        )
        #expect(busy.isEmpty)
        #expect(asked.count == 0)
        // The busy run never called polish, so it never touched the model.
        #expect(finished.count == 1)
    }

    /// The model is loaded inside `polish`, so a first chunk that fails or is
    /// cancelled after loading must still free it.
    @Test func failedFirstChunkStillReleasesTheLoadedModel() async {
        let cues = [SubtitleProofreadingScanCue(segmentID: UUID(), text: "I recieve the mail today")]
        let asked = Flag()
        let finished = Flag()
        let found = await LocalLLMProofreadingProvider.candidates(
            in: cues,
            polisher: FakePolisher { _ in asked.bump(); return .failure(.cancelled) },
            isBlocked: { false }, finish: { finished.bump() }
        )
        #expect(found.isEmpty)
        #expect(asked.count == 1)
        #expect(finished.count == 1)
    }

    @Test func successfulPassReturnsCandidatesAndReleasesTheModelOnce() async {
        let id = UUID()
        let finished = Flag()
        let found = await LocalLLMProofreadingProvider.candidates(
            in: [
                SubtitleProofreadingScanCue(segmentID: id, text: "I recieve the mail today"),
                SubtitleProofreadingScanCue(segmentID: UUID(), text: "all good here")
            ],
            polisher: replacing(["I recieve the mail today": "I receive the mail today"]),
            isBlocked: { false }, finish: { finished.bump() }
        )
        #expect(found.map(\.segmentID) == [id])
        #expect(finished.count == 1)
    }

    @MainActor
    @Test func automaticScanKeepsDeterministicFindingsAndMergesTheLocalOnes() async throws {
        let id = UUID()
        let text = "되요 recieve"
        let first = try #require(SubtitleProofreadingPolicy.wordRange(containingUTF16Offset: 0, in: text))
        let second = try #require(SubtitleProofreadingPolicy.wordRange(containingUTF16Offset: 3, in: text))
        func candidate(_ range: NSRange, _ suggestion: String, _ source: SubtitleProofreadingFindingSource) -> SubtitleProofreadingWordCandidate {
            SubtitleProofreadingWordCandidate(
                segmentID: id, sourceText: text, language: nil, wordRange: range,
                originalWord: (text as NSString).substring(with: range),
                suggestions: [suggestion], sources: [source]
            )
        }
        let deterministic = [candidate(first, "돼요", .deterministicRule)]
        let local = [
            candidate(second, "receive", .localLLM), candidate(first, "돼요", .localLLM),
            // Not a word of the cue: dropped by the coordinator's own check.
            SubtitleProofreadingWordCandidate(
                segmentID: id, sourceText: text, language: nil, wordRange: second,
                originalWord: "other", suggestions: ["x"], sources: [.localLLM])
        ]
        let coordinator = SubtitleProofreadingScanCoordinator(
            automaticProvider: { _ in deterministic },
            localLLMProvider: { _ in local }
        )
        coordinator.scan(SubtitleProofreadingScanSnapshot(
            sourceName: "fixture.mov", sourceRevision: 1,
            cues: [SubtitleProofreadingScanCue(segmentID: id, text: text)]
        ))
        for _ in 0..<2_000 where (coordinator.findingsBySegmentID[id]?.count ?? 0) < 2 { await Task.yield() }
        let findings = try #require(coordinator.findingsBySegmentID[id])
        #expect(findings.map(\.originalWord) == ["되요", "recieve"])
        #expect(findings[0].sources == [.deterministicRule, .localLLM])
        #expect(findings[1].suggestions == ["receive"])
        #expect(coordinator.status == .available)
    }

    @MainActor
    @Test func scanWithoutLocalProviderBehavesAsBefore() async throws {
        let id = UUID()
        let text = "되요"
        let range = try #require(SubtitleProofreadingPolicy.wordRange(containingUTF16Offset: 0, in: text))
        let coordinator = SubtitleProofreadingScanCoordinator(automaticProvider: { _ in
            [SubtitleProofreadingWordCandidate(
                segmentID: id, sourceText: text, language: nil, wordRange: range,
                originalWord: text, suggestions: ["돼요"], sources: [.deterministicRule])]
        })
        coordinator.scan(SubtitleProofreadingScanSnapshot(
            sourceName: "fixture.mov", sourceRevision: 1,
            cues: [SubtitleProofreadingScanCue(segmentID: id, text: text)]
        ))
        for _ in 0..<2_000 where coordinator.status == .scanning { await Task.yield() }
        #expect(coordinator.findingsBySegmentID[id]?.first?.suggestions == ["돼요"])
    }

    @Test func noticeFollowsMemoryFloorAndInstalledModel() {
        let floor = LocalLLMProofreadingNotice.minimumPhysicalMemory
        #expect(LocalLLMProofreadingNotice.resolve(physicalMemory: floor - 1, installedModel: nil) == .none)
        #expect(LocalLLMProofreadingNotice.resolve(physicalMemory: floor - 1, installedModel: .recommended) == .none)
        #expect(LocalLLMProofreadingNotice.resolve(physicalMemory: floor, installedModel: nil) == .downloadAvailable)
        #expect(LocalLLMProofreadingNotice.resolve(physicalMemory: floor, installedModel: .recommended) == .active)
    }

    @Test func installedModelPrefersTheRecommendedOneAndIsNilWithoutAny() {
        #expect(LocalLLMProofreadingNotice.installedModelID(isInstalled: { _ in false }) == nil)
        #expect(LocalLLMProofreadingNotice.installedModelID(isInstalled: { _ in true }) == .recommended)
        #expect(LocalLLMProofreadingNotice.installedModelID(isInstalled: { $0 == .qwen3_4b_4bit }) == .qwen3_4b_4bit)
    }

    /// The local notice lives in the proofreading popup, which ships. The AI
    /// tab that hosts Claude polish opens only with a DEBUG launch argument
    /// this run does not pass, and the registry still admits no Claude feature.
    @MainActor
    @Test func claudePolishSurfaceStaysClosedWhileLocalNoticeIsAvailable() {
        #expect(!EditorSettingsPopupView.showsExternalAIConnectionPreview)
        #expect(AIProviderCapabilityRegistry.current.provider(.claude)?.capabilities.isEmpty == true)
        #expect(LocalLLMProofreadingNotice.resolve(
            physicalMemory: LocalLLMProofreadingNotice.minimumPhysicalMemory, installedModel: nil
        ) == .downloadAvailable)
        #expect(AppUIStrings.subtitleProofreadingLocalModelDownloadMessage.contains("nothing is sent"))
    }
}
