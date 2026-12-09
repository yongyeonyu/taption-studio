import CoreGraphics
import Foundation
import Testing
@testable import Taption
import TaptionSubtitlePolicy

// QWNOPN1208 unit 3. No model is loaded: proposals are fixed strings.
private struct FixedPolisher: ExternalAITextPolishing {
    let pairs: [String: String]
    func polish(_ chunk: ExternalAIPolishChunk) async -> Result<[ExternalAIPolishLine], ExternalAITransportFailure> {
        .success(chunk.cues.enumerated().map {
            ExternalAIPolishLine(n: $0.offset, text: pairs[$0.element.text] ?? $0.element.text)
        })
    }
}

struct LocalLLMLineProposalTests {
    @Test func acceptsSpacingAndAFewPunctuationChangesOnly() {
        func ok(_ a: String, _ b: String) -> Bool { LocalLLMLineProposalPolicy.accepts(original: a, proposed: b) }
        #expect(ok("alot of time here", "a lot of time here"))
        #expect(ok("오늘은날씨가 좋네요", "오늘은 날씨가 좋네요"))
        #expect(ok("정말 좋네요.", "정말 좋네요!"))
        #expect(ok("안녕하세요 반갑습니다", "안녕하세요, 반갑습니다"))
        // A changed letter, a changed word, a changed order or a new line break.
        #expect(!ok("I recieve mail", "I receive mail"))
        #expect(!ok("good morning", "good evening"))
        #expect(!ok("one two", "two one"))
        #expect(!ok("first second", "first\nsecond"))
        #expect(!ok("same", "same"))
        #expect(!ok("hello", " "))
        // More punctuation than a tidy-up needs.
        #expect(!ok("wait what", "wait... what?!?!"))
    }

    @Test func textArtAndKaomojiLinesAreNeverOffered() {
        #expect(LocalLLMLineProposalPolicy.isExcluded("좋아요 (^_^)"))
        #expect(!LocalLLMLineProposalPolicy.accepts(original: "좋아요(^_^)", proposed: "좋아요 (^_^)"))
        #expect(!LocalLLMLineProposalPolicy.isExcluded("정말...?!"))
        #expect(!LocalLLMLineProposalPolicy.isExcluded("plain line, with commas."))
    }

    @Test func anchorIsTheWordAtTheFirstChangedSpot() {
        let ranges = LocalLLMLineProposalPolicy.anchorWordRanges(
            original: "see you alot today", proposed: "see you a lot today"
        )
        #expect(ranges.first == NSRange(location: 8, length: 4))
        #expect(ranges.count == 4)
    }

    @Test func providerOffersALineOnlyWhenNoWordCandidateExplainsTheChange() async {
        let spacing = UUID(), spelling = UUID(), rewrite = UUID()
        let found = await LocalLLMProofreadingProvider.candidates(
            in: [
                SubtitleProofreadingScanCue(segmentID: spacing, text: "see you alot today"),
                SubtitleProofreadingScanCue(segmentID: spelling, text: "I recieve the mail today"),
                SubtitleProofreadingScanCue(segmentID: rewrite, text: "one two three four")
            ],
            polisher: FixedPolisher(pairs: [
                "see you alot today": "see you a lot today",
                "I recieve the mail today": "I receive the mail today",
                "one two three four": "a completely different line"
            ]),
            isBlocked: { false }, finish: {}
        )
        #expect(found.first { $0.segmentID == spacing }?.lineProposal == "see you a lot today")
        #expect(found.first { $0.segmentID == spelling }?.lineProposal == nil)
        #expect(found.first { $0.segmentID == spelling }?.suggestions == ["receive"])
        #expect(!found.contains { $0.segmentID == rewrite })
    }

    private func line(_ id: UUID, _ text: String, _ proposed: String) -> SubtitleProofreadingWordCandidate {
        SubtitleProofreadingWordCandidate(
            segmentID: id, sourceText: text, language: nil,
            wordRange: NSRange(location: 0, length: 1), originalWord: "",
            suggestions: [], sources: [.localLLM], lineProposal: proposed
        )
    }

    @MainActor
    private func scan(
        _ id: UUID, _ text: String,
        deterministic: [SubtitleProofreadingWordCandidate],
        local: [SubtitleProofreadingWordCandidate],
        expecting count: Int
    ) async -> SubtitleProofreadingScanCoordinator {
        let coordinator = SubtitleProofreadingScanCoordinator(
            automaticProvider: { _ in deterministic }, localLLMProvider: { _ in local }
        )
        coordinator.scan(SubtitleProofreadingScanSnapshot(
            sourceName: "fixture.mov", sourceRevision: 1,
            cues: [SubtitleProofreadingScanCue(segmentID: id, text: text)]
        ))
        for _ in 0..<2_000 where (coordinator.findingsBySegmentID[id]?.count ?? 0) < count { await Task.yield() }
        return coordinator
    }

    @MainActor
    @Test func spellingMarkKeepsItsWordAndTheLineProposalTakesTheNearestFreeOne() async throws {
        let id = UUID()
        let text = "see you alot today"
        let alot = NSRange(location: 8, length: 4)
        let spelling = SubtitleProofreadingWordCandidate(
            segmentID: id, sourceText: text, language: nil, wordRange: alot,
            originalWord: "alot", suggestions: ["allot"], sources: [.textChecker]
        )
        let coordinator = await scan(
            id, text, deterministic: [spelling],
            local: [line(id, text, "see you a lot today"), line(id, text, "see you a lot, today")],
            expecting: 2
        )
        let findings = try #require(coordinator.findingsBySegmentID[id])
        #expect(findings.count == 2)
        let word = try #require(findings.first { $0.lineProposal == nil })
        let proposal = try #require(findings.first { $0.lineProposal != nil })
        #expect(word.wordRange == alot)
        #expect(word.suggestions == ["allot"])
        #expect(proposal.wordRange != alot)
        #expect(NSIntersectionRange(proposal.wordRange, alot).length == 0)
        #expect(proposal.lineProposal == "see you a lot today")
        #expect(proposal.suggestions.isEmpty)

        coordinator.ignoreLineProposal(segmentID: id)
        #expect(coordinator.findingsBySegmentID[id]?.map(\.wordRange) == [alot])
    }

    @MainActor
    @Test func acceptingOneProposalKeepsTheProposalOfAnotherCue() async throws {
        let first = UUID()
        let second = UUID()
        let local = [
            line(first, "alot of time", "a lot of time"),
            line(second, "see you alot", "see you a lot")
        ]
        let coordinator = SubtitleProofreadingScanCoordinator(
            automaticProvider: { _ in [] }, localLLMProvider: { _ in local },
            rescanDelayNanoseconds: 0
        )
        coordinator.scan(SubtitleProofreadingScanSnapshot(
            sourceName: "fixture.mov", sourceRevision: 1,
            cues: [
                SubtitleProofreadingScanCue(segmentID: first, text: "alot of time"),
                SubtitleProofreadingScanCue(segmentID: second, text: "see you alot")
            ]
        ))
        for _ in 0..<2_000 where coordinator.findingsBySegmentID.count < 2 { await Task.yield() }
        #expect(coordinator.findingsBySegmentID.count == 2)

        // Accept on the first cue: its text becomes the proposal.
        coordinator.invalidate(segmentID: first, sourceText: "a lot of time")
        coordinator.rebase(sourceRevision: 2, cues: [
            SubtitleProofreadingScanCue(segmentID: first, text: "a lot of time"),
            SubtitleProofreadingScanCue(segmentID: second, text: "see you alot")
        ])
        for _ in 0..<2_000 where coordinator.status == .scanning { await Task.yield() }
        #expect(coordinator.findingsBySegmentID[first] == nil)
        let kept = coordinator.findings(for: second, sourceRevision: 2, sourceText: "see you alot")
        #expect(kept.map(\.lineProposal) == ["see you a lot"])
    }

    @MainActor
    @Test func proposalBeyondSpacingAndPunctuationIsDroppedByTheCoordinator() async {
        let id = UUID()
        let text = "good morning everyone"
        let coordinator = await scan(
            id, text, deterministic: [],
            local: [line(id, text, "good evening everyone"), line(id, "stale text", "stale  text")],
            expecting: 1
        )
        #expect(coordinator.findingsBySegmentID[id] == nil)
        #expect(coordinator.status == .available)
    }

    @MainActor
    @Test func popupSessionForALineProposalAsksNothingElseAndAcceptReplacesTheLine() {
        let coordinator = SubtitleProofreadingCoordinator(sentenceSuggestionProvider: { _, _ in
            Issue.record("a line proposal must not ask for sentence suggestions")
            return (.available, [])
        })
        let id = UUID()
        coordinator.begin(SubtitleProofreadingRequest(
            segmentID: id, sourceText: "see you alot today", sourceRevision: 1,
            wordRange: NSRange(location: 8, length: 4), anchorScreenRect: .zero,
            lineProposal: "see you a lot today"
        ))
        #expect(coordinator.session?.lineProposal == "see you a lot today")
        #expect(coordinator.session?.wordSuggestions.isEmpty == true)
        // Nothing is applied by opening the popup; accept yields the new line.
        let replacement = coordinator.sentenceReplacement("see you a lot today")
        #expect(replacement?.0 == id)
        #expect(replacement?.1 == "see you a lot today")
    }

    @Test func lineProposalMarkIsADottedStraightLineNotTheSpellingWave() {
        let rect = CGRect(x: 10, y: 20, width: 40, height: 12)
        let dotted = SubtitleProofreadingUnderlineGeometry.lineProposalPath(under: rect)
        let wave = SubtitleProofreadingUnderlineGeometry.path(under: rect)
        #expect(dotted.boundingBoxOfPath.height == 0)
        #expect(wave.boundingBoxOfPath.height > 0)
        #expect(dotted.boundingBoxOfPath.minX == rect.minX)
        #expect(dotted.boundingBoxOfPath.maxX == rect.maxX)
        #expect(SubtitleProofreadingUnderlineGeometry.lineProposalDash.count == 2)
    }
}
