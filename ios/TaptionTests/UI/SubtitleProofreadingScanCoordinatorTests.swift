import Foundation
import Testing
import UIKit
@testable import Taption
import TaptionSubtitlePolicy

private actor SubtitleProofreadingScanProbe {
    private var continuations: [UUID: CheckedContinuation<[SubtitleProofreadingWordCandidate], Never>] = [:]

    func candidates(
        for cues: [SubtitleProofreadingScanCue]
    ) async -> [SubtitleProofreadingWordCandidate] {
        guard let id = cues.first?.segmentID else { return [] }
        return await withCheckedContinuation { continuation in
            continuations[id] = continuation
        }
    }

    func waitUntilRequested(_ id: UUID) async {
        while continuations[id] == nil {
            await Task.yield()
        }
    }

    func resume(
        _ id: UUID,
        with candidates: [SubtitleProofreadingWordCandidate]
    ) {
        continuations.removeValue(forKey: id)?.resume(returning: candidates)
    }
}

@MainActor
struct SubtitleProofreadingScanCoordinatorTests {
    @Test func automaticRuntimeMarksEveryDuplicateDeterministicWordRange() async throws {
        let segmentID = UUID()
        let text = "되요 되요 👋"
        let candidates = await SubtitleProofreadingRuntime.scanWordCandidates(
            in: [SubtitleProofreadingScanCue(segmentID: segmentID, text: text)]
        )

        #expect(candidates.count == 2)
        #expect(candidates.map(\.originalWord) == ["되요", "되요"])
        #expect(candidates.map(\.wordRange.location) == [0, 3])
        #expect(candidates.allSatisfy { $0.suggestions.contains("돼요") })
        #expect(candidates.allSatisfy { $0.sources.contains(.deterministicRule) })
    }

    @Test func installsOnlyExactRevisionBoundActionableFindings() async throws {
        let id = UUID()
        let text = "되요"
        let range = try #require(
            SubtitleProofreadingPolicy.wordRange(
                containingUTF16Offset: 0,
                in: text
            )
        )
        let coordinator = SubtitleProofreadingScanCoordinator(automaticProvider: { _ in
            [
                Self.candidate(
                    segmentID: id,
                    text: text,
                    range: range,
                    suggestions: ["돼요"],
                    sources: [.deterministicRule]
                ),
                Self.candidate(
                    segmentID: id,
                    text: text,
                    range: NSRange(location: 1, length: 1),
                    suggestions: ["invalid"],
                    sources: [.localLLM]
                ),
                Self.candidate(
                    segmentID: id,
                    text: text,
                    range: range,
                    suggestions: [],
                    sources: [.textChecker]
                )
            ]
        })
        coordinator.scan(
            SubtitleProofreadingScanSnapshot(
                sourceName: "fixture.mov",
                sourceRevision: 7,
                cues: [SubtitleProofreadingScanCue(segmentID: id, text: text)]
            )
        )
        await waitForScan(coordinator)

        let findings = coordinator.findings(
            for: id,
            sourceRevision: 7,
            sourceText: text
        )
        #expect(findings.count == 1)
        #expect(findings.first?.wordRange == range)
        #expect(findings.first?.suggestions == ["돼요"])
        #expect(coordinator.findings(for: id, sourceRevision: 8, sourceText: text).isEmpty)
        #expect(coordinator.findings(for: id, sourceRevision: 7, sourceText: "돼요").isEmpty)
    }

    @Test func newerGenerationDiscardsAStaleProviderCompletion() async throws {
        let probe = SubtitleProofreadingScanProbe()
        let firstID = UUID()
        let secondID = UUID()
        let text = "되요"
        let range = try #require(
            SubtitleProofreadingPolicy.wordRange(
                containingUTF16Offset: 0,
                in: text
            )
        )
        let coordinator = SubtitleProofreadingScanCoordinator(automaticProvider: { cues in
            await probe.candidates(for: cues)
        })

        coordinator.scan(
            SubtitleProofreadingScanSnapshot(
                sourceName: "fixture.mov",
                sourceRevision: 1,
                cues: [SubtitleProofreadingScanCue(segmentID: firstID, text: text)]
            )
        )
        await probe.waitUntilRequested(firstID)
        coordinator.scan(
            SubtitleProofreadingScanSnapshot(
                sourceName: "fixture.mov",
                sourceRevision: 2,
                cues: [SubtitleProofreadingScanCue(segmentID: secondID, text: text)]
            )
        )
        await probe.waitUntilRequested(secondID)

        await probe.resume(
            firstID,
            with: [
                Self.candidate(
                    segmentID: firstID,
                    text: text,
                    range: range,
                    suggestions: ["stale"],
                    sources: [.localLLM]
                )
            ]
        )
        await probe.resume(
            secondID,
            with: [
                Self.candidate(
                    segmentID: secondID,
                    text: text,
                    range: range,
                    suggestions: ["돼요"],
                    sources: [.deterministicRule]
                )
            ]
        )
        await waitForScan(coordinator)

        #expect(coordinator.findingsBySegmentID[firstID] == nil)
        #expect(coordinator.findingsBySegmentID[secondID]?.first?.suggestions == ["돼요"])
        #expect(coordinator.snapshot?.sourceRevision == 2)
    }

    @Test func localLLMSelectionFailsClosedUntilAProviderIsAdmitted() {
        let coordinator = SubtitleProofreadingScanCoordinator()
        coordinator.scan(
            SubtitleProofreadingScanSnapshot(
                sourceName: "fixture.mov",
                sourceRevision: 1,
                cues: [SubtitleProofreadingScanCue(segmentID: UUID(), text: "되요")]
            ),
            providerSelection: .localLLM
        )

        #expect(coordinator.status == .providerUnavailable)
        #expect(coordinator.findingsBySegmentID.isEmpty)
    }

    @Test func textEditRevisionAndMemoryClearTransientFindings() async throws {
        let id = UUID()
        let text = "되요"
        let range = try #require(
            SubtitleProofreadingPolicy.wordRange(
                containingUTF16Offset: 0,
                in: text
            )
        )
        let coordinator = SubtitleProofreadingScanCoordinator(automaticProvider: { _ in
            [
                Self.candidate(
                    segmentID: id,
                    text: text,
                    range: range,
                    suggestions: ["돼요"],
                    sources: [.deterministicRule]
                )
            ]
        })
        coordinator.scan(
            SubtitleProofreadingScanSnapshot(
                sourceName: "fixture.mov",
                sourceRevision: 4,
                cues: [SubtitleProofreadingScanCue(segmentID: id, text: text)]
            )
        )
        await waitForScan(coordinator)
        #expect(!coordinator.findingsBySegmentID.isEmpty)

        coordinator.invalidate(segmentID: id, sourceText: "돼요")
        #expect(coordinator.findingsBySegmentID.isEmpty)
        #expect(coordinator.snapshot?.cues.isEmpty == true)

        coordinator.cancelAndClear()
        #expect(coordinator.status == .idle)
        #expect(coordinator.snapshot == nil)
        #expect(coordinator.findingsBySegmentID.isEmpty)
    }

    // QWNOPN1208: an edit clears the marks of the edited cue only.
    @Test func editedCueLosesItsMarksAndUntouchedCuesKeepTheirs() async throws {
        let edited = UUID()
        let untouched = UUID()
        let log = ProofreadingScanLog()
        let coordinator = SubtitleProofreadingScanCoordinator(automaticProvider: { cues in
            log.record(cues)
            return Self.marks("되요", in: cues)
        })
        coordinator.scan(SubtitleProofreadingScanSnapshot(
            sourceName: "fixture.mov",
            sourceRevision: 4,
            cues: [
                SubtitleProofreadingScanCue(segmentID: edited, text: "되요"),
                SubtitleProofreadingScanCue(segmentID: untouched, text: "그럼 되요")
            ]
        ))
        await waitForScan(coordinator)
        #expect(coordinator.findingsBySegmentID.count == 2)

        coordinator.invalidate(segmentID: edited, sourceText: "돼요")
        #expect(coordinator.findingsBySegmentID[edited] == nil)
        #expect(coordinator.findingsBySegmentID[untouched]?.count == 1)

        coordinator.rebase(sourceRevision: 5, cues: [
            SubtitleProofreadingScanCue(segmentID: edited, text: "돼요"),
            SubtitleProofreadingScanCue(segmentID: untouched, text: "그럼 되요")
        ])
        await waitForScan(coordinator)
        #expect(coordinator.findingsBySegmentID[edited] == nil)
        #expect(coordinator.findings(
            for: untouched, sourceRevision: 5, sourceText: "그럼 되요"
        ).count == 1)
        // The second run looked at the edited cue alone.
        #expect(log.all == [[edited, untouched], [edited]])
    }

    @Test func editedCueIsCheckedAgainAndCanGetANewMark() async throws {
        let edited = UUID()
        let untouched = UUID()
        let coordinator = SubtitleProofreadingScanCoordinator(automaticProvider: { cues in
            Self.marks("되요", in: cues)
        })
        coordinator.scan(SubtitleProofreadingScanSnapshot(
            sourceName: "fixture.mov",
            sourceRevision: 1,
            cues: [
                SubtitleProofreadingScanCue(segmentID: edited, text: "좋아요"),
                SubtitleProofreadingScanCue(segmentID: untouched, text: "그럼 되요")
            ]
        ))
        await waitForScan(coordinator)
        #expect(coordinator.findingsBySegmentID[edited] == nil)

        // No per-cue invalidation here: an undo changes the text directly.
        coordinator.rebase(sourceRevision: 2, cues: [
            SubtitleProofreadingScanCue(segmentID: edited, text: "이제 되요"),
            SubtitleProofreadingScanCue(segmentID: untouched, text: "그럼 되요")
        ])
        await waitForScan(coordinator)
        #expect(coordinator.findings(
            for: edited, sourceRevision: 2, sourceText: "이제 되요"
        ).count == 1)
        #expect(coordinator.findings(
            for: untouched, sourceRevision: 2, sourceText: "그럼 되요"
        ).count == 1)
    }

    @Test func aRewriteOfManyCuesDropsTheirMarksWithoutANewRun() async throws {
        let kept = UUID()
        let many = (0...SubtitleProofreadingScanCoordinator.maximumRescanCues).map { _ in UUID() }
        let log = ProofreadingScanLog()
        let coordinator = SubtitleProofreadingScanCoordinator(automaticProvider: { cues in
            log.record(cues)
            return Self.marks("되요", in: cues)
        })
        let before = [SubtitleProofreadingScanCue(segmentID: kept, text: "그럼 되요")]
            + many.map { SubtitleProofreadingScanCue(segmentID: $0, text: "되요") }
        coordinator.scan(SubtitleProofreadingScanSnapshot(
            sourceName: "fixture.mov", sourceRevision: 1, cues: before
        ))
        await waitForScan(coordinator)
        #expect(coordinator.findingsBySegmentID.count == before.count)

        let after = [before[0]]
            + many.map { SubtitleProofreadingScanCue(segmentID: $0, text: "다시 되요") }
        coordinator.rebase(sourceRevision: 2, cues: after)
        await waitForScan(coordinator)
        #expect(Array(coordinator.findingsBySegmentID.keys) == [kept])
        #expect(log.all.count == 1)

        // Nothing left in common: the scan state goes away as before.
        coordinator.rebase(sourceRevision: 3, cues: [])
        #expect(coordinator.status == .idle)
        #expect(coordinator.snapshot == nil)
    }

    @Test func normalAndActiveUnderlineGeometryUsesTheExactMarkedRange() throws {
        let id = UUID()
        let text = "alpha 되요 alpha"
        let range = try #require(
            SubtitleProofreadingPolicy.wordRange(
                containingUTF16Offset: (text as NSString).range(of: "되요").location,
                in: text
            )
        )
        let finding = SubtitleProofreadingFinding(
            segmentID: id,
            sourceText: text,
            sourceRevision: 3,
            language: "ko",
            wordRange: range,
            originalWord: "되요",
            suggestions: ["돼요"],
            sources: [.deterministicRule]
        )
        let size = CGSize(width: 260, height: 48)
        let layouts = SubtitleProofreadingTextHitLayout.markedWordLayouts(
            sourceText: text,
            displayLines: [text],
            findings: [finding],
            font: .systemFont(ofSize: 20),
            textAlignment: .left,
            lineSpacing: 0,
            lineHeight: SubtitleEditorSpeakerLaneLayout.subtitleLineHeight(fontSize: 20),
            size: size
        )
        #expect(layouts.count == 1)
        #expect(layouts.first?.finding.wordRange == range)

        let textView = SubtitleMultilineUITextView(
            frame: CGRect(origin: .zero, size: size),
            textContainer: nil
        )
        textView.font = .systemFont(ofSize: 20)
        textView.text = text
        textView.layoutIfNeeded()
        let activeRect = try #require(textView.proofreadingRect(for: range))
        #expect(activeRect.width > 0)
        #expect(activeRect.height > 0)
    }

    @Test func activeUnderlineSplitsASoftWrappedWordIntoGlyphLineFragments() throws {
        let text = "supercalifragilisticexpialidocious"
        let range = try #require(
            SubtitleProofreadingPolicy.wordRange(
                containingUTF16Offset: 0,
                in: text
            )
        )
        let textView = SubtitleMultilineUITextView(
            frame: CGRect(x: 0, y: 0, width: 88, height: 100),
            textContainer: nil
        )
        textView.font = .systemFont(ofSize: 20)
        textView.textContainer.lineBreakMode = .byCharWrapping
        textView.text = text
        textView.layoutIfNeeded()

        let rects = textView.proofreadingRects(for: range)
        #expect(rects.count >= 2)
        #expect(
            zip(rects, rects.dropFirst()).allSatisfy { pair in
                pair.0.maxY <= pair.1.maxY
            }
        )
    }

    @Test func finalAutoCaptionOwnerEmitsOnlyTheImmutableFinalCueTrigger() throws {
        let iosRoot = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let source = try String(
            contentsOf: iosRoot.appendingPathComponent(
                "Taption/UI/Release/ContentViewModel+WhisperProgressiveRecognition.swift"
            ),
            encoding: .utf8
        )

        #expect(source.contains("if packet.isFinal"))
        #expect(source.contains("SubtitleProofreadingScanSnapshot("))
        #expect(source.contains("generatedSegments: visibleGeneratedSegments"))
        #expect(source.contains(".filter { !$0.isGap }"))
        #expect(source.contains("SubtitleProofreadingScanCoordinator.shared.cancelAndClear()"))
    }

    @Test func markedSingleTapConsumesOnlyAnExactFindingAfterDoubleTapFails() throws {
        let iosRoot = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let source = try String(
            contentsOf: iosRoot.appendingPathComponent(
                "Taption/UI/Release/SubtitleMultilineTextInputView.swift"
            ),
            encoding: .utf8
        )

        #expect(source.contains("proofreadingMarkedTap.cancelsTouchesInView = true"))
        #expect(source.contains("proofreadingMarkedTap.require(toFail: proofreadingDoubleTap)"))
        #expect(source.contains("shouldReceive touch: UITouch"))
        #expect(source.contains("return proofreadingFinding("))
        #expect(source.contains("gestureRecognizer === proofreadingMarkedTapRecognizer"))
    }

    nonisolated private static func marks(
        _ word: String,
        in cues: [SubtitleProofreadingScanCue]
    ) -> [SubtitleProofreadingWordCandidate] {
        cues.compactMap { cue in
            let range = (cue.text as NSString).range(of: word)
            guard range.location != NSNotFound else { return nil }
            return candidate(
                segmentID: cue.segmentID,
                text: cue.text,
                range: range,
                suggestions: ["돼요"],
                sources: [.deterministicRule]
            )
        }
    }

    nonisolated private static func candidate(
        segmentID: UUID,
        text: String,
        range: NSRange,
        suggestions: [String],
        sources: [SubtitleProofreadingFindingSource]
    ) -> SubtitleProofreadingWordCandidate {
        SubtitleProofreadingWordCandidate(
            segmentID: segmentID,
            sourceText: text,
            language: "ko",
            wordRange: range,
            originalWord: range.location >= 0 && NSMaxRange(range) <= (text as NSString).length
                ? (text as NSString).substring(with: range)
                : "",
            suggestions: suggestions,
            sources: sources
        )
    }

    private func waitForScan(
        _ coordinator: SubtitleProofreadingScanCoordinator
    ) async {
        for _ in 0..<500 where coordinator.status == .scanning {
            await Task.yield()
        }
        #expect(coordinator.status != .scanning)
    }
}

/// Records which cues each provider run was given.
private final class ProofreadingScanLog: @unchecked Sendable {
    private let lock = NSLock()
    private var calls: [[UUID]] = []

    func record(_ cues: [SubtitleProofreadingScanCue]) {
        lock.lock()
        calls.append(cues.map(\.segmentID))
        lock.unlock()
    }

    var all: [[UUID]] {
        lock.lock()
        defer { lock.unlock() }
        return calls
    }
}
