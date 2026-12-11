import Foundation
import TaptionSpeechRuntimeKit
import TaptionSubtitlePolicy

/// Turns the local model's polished lines into word-level proofreading
/// candidates (`QWNOPN1208`). The model only proposes: every candidate is one
/// word of the original cue with one replacement, and the scan coordinator
/// validates the range and the word again before it shows anything. A line the
/// model rewrote, re-spaced or re-ordered yields no candidate at all.
nonisolated enum LocalLLMProofreadingProvider {
    static let maximumWordLength = 64

    /// Used by the shared scan coordinator. It waits for recognition and
    /// export to finish, runs on the installed model only, and frees the model
    /// when it is done.
    static func candidates(
        in cues: [SubtitleProofreadingScanCue]
    ) async -> [SubtitleProofreadingWordCandidate] {
        await candidates(
            in: cues,
            polisher: LocalLLMPolishRuntime(),
            isBlocked: { WordCorrectionAppleReviewRuntime.hasPriorityWork },
            finish: { await LocalLLMRuntimePool.shared.unload() }
        )
    }

    static func candidates(
        in cues: [SubtitleProofreadingScanCue],
        polisher: any ExternalAITextPolishing,
        isBlocked: @Sendable () -> Bool,
        waitNanoseconds: UInt64 = 500_000_000,
        maximumWaits: Int = 120,
        finish: @Sendable () async -> Void
    ) async -> [SubtitleProofreadingWordCandidate] {
        // Recognition and export own the memory first.
        var waits = 0
        while isBlocked() {
            guard waits < maximumWaits, !Task.isCancelled else { return [] }
            waits += 1
            try? await Task.sleep(nanoseconds: waitNanoseconds)
        }
        let chunks = ExternalAIChunkPlanner.chunks(for: ExternalAIPolishSnapshot(
            sourceRevision: 0,
            language: nil,
            cues: cues.map { ExternalAIPolishCue(id: $0.segmentID, text: $0.text, keepsLineCount: true) }
        ))
        guard !chunks.isEmpty else { return [] }
        var results: [SubtitleProofreadingWordCandidate] = []
        // Any polish call may load the model, so a failed or cancelled first
        // chunk still has to free it.
        var didGenerate = false
        for chunk in chunks {
            guard !Task.isCancelled, !isBlocked() else { break }
            didGenerate = true
            guard case .success(let lines) = await polisher.polish(chunk) else { break }
            guard let changes = ExternalAIPolishValidator.changes(from: lines, for: chunk) else { break }
            for change in changes {
                let words = wordCandidates(segmentID: change.id, text: change.before, polished: change.after)
                results += words
                if words.isEmpty, let line = lineCandidate(
                    segmentID: change.id, text: change.before, polished: change.after
                ) {
                    results.append(line)
                }
            }
        }
        if didGenerate { await finish() }
        return Task.isCancelled ? [] : results
    }

    /// A whole-line proposal when the model changed spacing or punctuation
    /// only. Anything beyond that is rejected by the policy.
    static func lineCandidate(
        segmentID: UUID,
        text: String,
        polished: String
    ) -> SubtitleProofreadingWordCandidate? {
        guard LocalLLMLineProposalPolicy.accepts(original: text, proposed: polished),
              let anchor = LocalLLMLineProposalPolicy
                .anchorWordRanges(original: text, proposed: polished).first else {
            return nil
        }
        return SubtitleProofreadingWordCandidate(
            segmentID: segmentID,
            sourceText: text,
            language: SubtitleProofreadingRuntime.language(for: text),
            wordRange: anchor,
            originalWord: (text as NSString).substring(with: anchor),
            suggestions: [],
            sources: [.localLLM],
            lineProposal: polished
        )
    }

    /// One candidate per word that changed in place. Empty unless both texts
    /// have the same words in the same positions apart from a minority of
    /// replaced ones.
    static func wordCandidates(
        segmentID: UUID,
        text: String,
        polished: String
    ) -> [SubtitleProofreadingWordCandidate] {
        let ranges = SubtitleProofreadingPolicy.wordRanges(in: text)
        let polishedRanges = SubtitleProofreadingPolicy.wordRanges(in: polished)
        guard !ranges.isEmpty, ranges.count == polishedRanges.count else { return [] }
        let source = text as NSString
        let target = polished as NSString
        let changed = zip(ranges, polishedRanges).filter {
            source.substring(with: $0) != target.substring(with: $1)
        }
        guard !changed.isEmpty, changed.count <= max(1, ranges.count / 2) else { return [] }
        let language = SubtitleProofreadingRuntime.language(for: text)
        return changed.compactMap { range, polishedRange in
            let word = source.substring(with: range)
            let replacement = target.substring(with: polishedRange)
            guard replacement.count <= maximumWordLength,
                  replacement.count <= word.count * 3 + 4 else { return nil }
            return SubtitleProofreadingWordCandidate(
                segmentID: segmentID,
                sourceText: text,
                language: language,
                wordRange: range,
                originalWord: word,
                suggestions: [replacement],
                sources: [.localLLM]
            )
        }
    }
}
