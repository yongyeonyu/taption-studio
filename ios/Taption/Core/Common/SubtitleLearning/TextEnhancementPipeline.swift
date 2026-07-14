import Foundation

/// The "AI tool harness" for subtitle text — an IN-APP Swift service chain, not
/// external CLIs/processes (iOS forbids those). Text flows through an ordered
/// list of opt-in stages; each stage is on-device. The orchestration is pure
/// and testable; framework-backed stages (spell/grammar/translate) are pluggable
/// adapters (see `TextEnhancementFrameworkStages`).
public nonisolated struct TextEnhancementStageOutcome: Equatable, Sendable {
    public let label: String
    public let text: String
    public let changed: Bool
}

public nonisolated struct TextEnhancementResult: Equatable, Sendable {
    public let originalText: String
    public let finalText: String
    public let stageOutcomes: [TextEnhancementStageOutcome]
    public var didChange: Bool { finalText != originalText }
}

/// One on-device transform stage. Async because spell/grammar/translate are
/// async framework calls; text-only (never touches timing).
public nonisolated protocol TextEnhancementStage: Sendable {
    var label: String { get }
    func enhance(_ text: String, language: String?) async -> String
}

/// Runs an ordered list of stages, each fed the previous stage's output, and
/// records a per-stage outcome for preview/diff and undo. Reversible by design:
/// the caller previews `finalText` and accepts or discards.
public nonisolated struct TextEnhancementPipeline: Sendable {
    public let stages: [any TextEnhancementStage]

    public init(stages: [any TextEnhancementStage]) {
        self.stages = stages
    }

    public func run(_ text: String, language: String?) async -> TextEnhancementResult {
        var current = text
        var outcomes: [TextEnhancementStageOutcome] = []
        for stage in stages {
            let next = await stage.enhance(current, language: language)
            outcomes.append(
                TextEnhancementStageOutcome(label: stage.label, text: next, changed: next != current)
            )
            current = next
        }
        return TextEnhancementResult(
            originalText: text,
            finalText: current,
            stageOutcomes: outcomes
        )
    }
}

/// Pure, device-free stage: applies a word-correction note. Always the first
/// stage in the harness so downstream spell/grammar sees corrected terms.
public nonisolated struct WordCorrectionStage: TextEnhancementStage {
    public let label = "correction_note"
    private let note: WordCorrectionNote

    public init(note: WordCorrectionNote) {
        self.note = note
    }

    public func enhance(_ text: String, language: String?) async -> String {
        WordCorrectionEngine.apply(note, to: text, language: language).text
    }
}
