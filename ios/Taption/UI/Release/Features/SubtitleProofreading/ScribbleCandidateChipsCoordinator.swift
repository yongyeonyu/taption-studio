import Combine
import Foundation
import TaptionSpeechPolicy
import TaptionSubtitlePolicy
import UIKit

/// Negative-check switch for SCRCHP1215 (FEAT-031 Phase 3 Step 1):
/// `false` disables on-device Scribble candidate chip resolution.
nonisolated enum ScribbleCandidateChipsPolicy {
    static let isEnabled = true
    /// PENCIL1128 5.1: show chips after a 400 ms pause following Scribble input.
    static let pauseDebounceNanoseconds: UInt64 = 400_000_000
    /// PENCIL1128 5.1 / `ContextCorrectionProposalValidator.maxCandidates`.
    static let maximumChips = ContextCorrectionProposalValidator.maxCandidates
}

nonisolated struct ScribbleCandidateChipsRequest: Equatable, Sendable {
    let segmentID: UUID
    let sourceText: String
    let sourceRevision: Int
    let wordRange: NSRange
    let anchorScreenRect: CGRect
    let protectedTextScreenRect: CGRect
    var glossaryCandidates: [String]
    var seedProofreadingCandidates: [String]
    var pastCorrectionCandidates: [String]
    var cloudCandidates: [String]
    var rawScribbleText: String?

    init(
        segmentID: UUID,
        sourceText: String,
        sourceRevision: Int,
        wordRange: NSRange,
        anchorScreenRect: CGRect,
        protectedTextScreenRect: CGRect? = nil,
        glossaryCandidates: [String] = [],
        seedProofreadingCandidates: [String] = [],
        pastCorrectionCandidates: [String] = [],
        cloudCandidates: [String] = [],
        rawScribbleText: String? = nil
    ) {
        self.segmentID = segmentID
        self.sourceText = sourceText
        self.sourceRevision = sourceRevision
        self.wordRange = wordRange
        self.anchorScreenRect = anchorScreenRect
        self.protectedTextScreenRect = protectedTextScreenRect ?? anchorScreenRect
        self.glossaryCandidates = glossaryCandidates
        self.seedProofreadingCandidates = seedProofreadingCandidates
        self.pastCorrectionCandidates = pastCorrectionCandidates
        self.cloudCandidates = cloudCandidates
        self.rawScribbleText = rawScribbleText
    }
}

nonisolated struct ScribbleCandidateChipsSession: Equatable, Identifiable, Sendable {
    let id: UUID
    let segmentID: UUID
    let sourceText: String
    let sourceRevision: Int
    let wordRange: NSRange
    let originalWord: String
    let anchorScreenRect: CGRect
    let protectedTextScreenRect: CGRect
    let chips: [String]
}

nonisolated struct ScribbleCandidateChipsPlacement: Equatable, Sendable {
    static let barHeight: CGFloat = 48
    static let maximumWidth: CGFloat = 320
    static let minimumWidth: CGFloat = 148
    static let margin: CGFloat = 8
    static let verticalGap: CGFloat = 6

    let maxWidth: CGFloat
    let x: CGFloat
    let y: CGFloat

    static func resolve(
        panelFrame: CGRect,
        anchorScreenRect: CGRect,
        protectedTextScreenRect: CGRect? = nil
    ) -> Self {
        let anchor = anchorScreenRect.offsetBy(dx: -panelFrame.minX, dy: -panelFrame.minY)
        let protectedRect: CGRect
        if let protectedTextScreenRect,
           protectedTextScreenRect.width > 0,
           protectedTextScreenRect.height > 0 {
            protectedRect = protectedTextScreenRect.union(anchorScreenRect)
        } else {
            protectedRect = anchorScreenRect
        }
        let protected = protectedRect.offsetBy(dx: -panelFrame.minX, dy: -panelFrame.minY)
        let maxWidth = min(maximumWidth, max(minimumWidth, panelFrame.width - margin * 2))
        let x = min(
            max(margin, anchor.midX - maxWidth / 2),
            max(margin, panelFrame.width - maxWidth - margin)
        )
        let aboveY = protected.minY - verticalGap - barHeight
        let belowY = protected.maxY + verticalGap
        let y: CGFloat
        if aboveY >= margin {
            y = aboveY
        } else if belowY + barHeight <= panelFrame.height - margin {
            y = belowY
        } else {
            y = max(margin, min(panelFrame.height - barHeight - margin, aboveY))
        }
        return Self(maxWidth: maxWidth, x: x, y: y)
    }
}

/// On-device Scribble candidate chips owner (`SCRCHP1215`, `FEAT-031` Phase 3 Step 1).
///
/// Waits for a 400 ms pause after Scribble finishes, merges up to 3 candidates
/// through `ContextCorrectionCandidateMerger` in PENCIL1128 5.1 source order
/// (glossary → on-device proofreading → user's past corrections → pre-fetched
/// cloud context → raw Scribble text) with zero network calls, and validates
/// snapshot revision and text before producing a single-undo word replacement.
@MainActor
final class ScribbleCandidateChipsCoordinator: ObservableObject {
    typealias WordSuggestionProvider = @MainActor (
        _ text: String,
        _ range: NSRange,
        _ language: String?
    ) -> [String]

    typealias PastCorrectionsProvider = @MainActor (
        _ originalWord: String,
        _ language: String?
    ) -> [String]

    @Published private(set) var session: ScribbleCandidateChipsSession?

    private let debounceNanoseconds: UInt64
    private let wordSuggestionProvider: WordSuggestionProvider
    private let pastCorrectionsProvider: PastCorrectionsProvider
    private var pendingTask: Task<Void, Never>?
    private var generation = 0

    init(
        debounceNanoseconds: UInt64 = ScribbleCandidateChipsPolicy.pauseDebounceNanoseconds,
        wordSuggestionProvider: @escaping WordSuggestionProvider = { text, range, language in
            SubtitleProofreadingRuntime.wordSuggestions(
                text: text,
                range: range,
                language: language
            )
        },
        pastCorrectionsProvider: @escaping PastCorrectionsProvider = { originalWord, language in
            ScribbleCandidateChipsCoordinator.defaultPastCorrections(for: originalWord, language: language)
        }
    ) {
        self.debounceNanoseconds = debounceNanoseconds
        self.wordSuggestionProvider = wordSuggestionProvider
        self.pastCorrectionsProvider = pastCorrectionsProvider
    }

    func schedule(_ request: ScribbleCandidateChipsRequest) {
        pendingTask?.cancel()
        pendingTask = nil
        generation &+= 1
        guard ScribbleCandidateChipsPolicy.isEnabled else {
            session = nil
            return
        }
        guard SubtitleProofreadingPolicy.wordRange(
            validating: request.wordRange,
            in: request.sourceText
        ) != nil else {
            session = nil
            return
        }
        let expected = generation
        let delay = debounceNanoseconds
        pendingTask = Task { [weak self] in
            if delay > 0 {
                try? await Task.sleep(nanoseconds: delay)
            }
            guard !Task.isCancelled, let self, self.generation == expected else { return }
            self.publish(request)
        }
    }

    /// Awaits any scheduled debounce task; tests use this instead of sleeping.
    func waitForScheduledTask() async {
        await pendingTask?.value
    }

    private func publish(_ request: ScribbleCandidateChipsRequest) {
        pendingTask = nil
        guard ScribbleCandidateChipsPolicy.isEnabled,
              let validatedRange = SubtitleProofreadingPolicy.wordRange(
                validating: request.wordRange,
                in: request.sourceText
              ) else {
            session = nil
            return
        }
        let originalWord = (request.sourceText as NSString).substring(with: validatedRange)
        let language = SubtitleProofreadingRuntime.language(for: request.sourceText)
        let onDeviceProofreading = request.seedProofreadingCandidates
            + wordSuggestionProvider(request.sourceText, validatedRange, language)
        let pastCorrections = request.pastCorrectionCandidates
            + pastCorrectionsProvider(originalWord, language)
        let rawScribble = request.rawScribbleText.map { [$0] } ?? []

        // PENCIL1128 5.1 source order:
        // glossary → on-device proofreading → user's past corrections → cloud context → raw Scribble.
        let chips = ContextCorrectionCandidateMerger.merge(
            [
                request.glossaryCandidates,
                onDeviceProofreading,
                pastCorrections,
                request.cloudCandidates,
                rawScribble
            ],
            original: originalWord,
            limit: ScribbleCandidateChipsPolicy.maximumChips
        )
        guard !chips.isEmpty else {
            session = nil
            return
        }
        session = ScribbleCandidateChipsSession(
            id: UUID(),
            segmentID: request.segmentID,
            sourceText: request.sourceText,
            sourceRevision: request.sourceRevision,
            wordRange: validatedRange,
            originalWord: originalWord,
            anchorScreenRect: request.anchorScreenRect,
            protectedTextScreenRect: request.protectedTextScreenRect,
            chips: chips
        )
    }

    /// Returns the replaced full subtitle text when the session still matches
    /// the live revision and text; refuses stale snapshots.
    func wordReplacement(
        _ chip: String,
        currentRevision: Int,
        currentText: String
    ) -> (segmentID: UUID, replacedText: String)? {
        guard let session,
              session.sourceRevision == currentRevision,
              session.sourceText == currentText,
              session.chips.contains(chip),
              let replaced = SubtitleProofreadingPolicy.replacingWord(
                in: session.sourceText,
                range: session.wordRange,
                with: chip
              ) else {
            return nil
        }
        return (session.segmentID, replaced)
    }

    func invalidate(sourceRevision: Int) {
        if let session, session.sourceRevision != sourceRevision {
            dismiss()
        } else if pendingTask != nil {
            cancelPending()
        }
    }

    func invalidate(targetSegmentID: UUID?) {
        if let session, session.segmentID != targetSegmentID {
            dismiss()
        } else if pendingTask != nil {
            cancelPending()
        }
    }

    func invalidate(segmentID: UUID, sourceText: String) {
        if let session, session.segmentID == segmentID, session.sourceText != sourceText {
            dismiss()
        } else if pendingTask != nil {
            cancelPending()
        }
    }

    func dismiss() {
        cancelPending()
        session = nil
    }

    private func cancelPending() {
        pendingTask?.cancel()
        pendingTask = nil
        generation &+= 1
    }

    deinit {
        pendingTask?.cancel()
    }

    /// Reads matching `from -> to` rules from the user's persisted word-correction
    /// note (on-device only, fail-open).
    static func defaultPastCorrections(
        for originalWord: String,
        language: String?,
        note: WordCorrectionNote? = nil
    ) -> [String] {
        let trimmed = originalWord.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return [] }
        let resolvedNote: WordCorrectionNote
        if let note {
            resolvedNote = note
        } else if let appSupport = FileManager.default.urls(
            for: .applicationSupportDirectory,
            in: .userDomainMask
        ).first {
            resolvedNote = WordCorrectionNoteStore(directory: appSupport).load()
        } else {
            return []
        }
        let lowered = trimmed.lowercased()
        return resolvedNote
            .applicableRules(forLanguage: language)
            .compactMap { rule in
                let matches = rule.caseSensitive
                    ? (rule.from == trimmed)
                    : (rule.from.lowercased() == lowered)
                return matches ? rule.to : nil
            }
    }
}
