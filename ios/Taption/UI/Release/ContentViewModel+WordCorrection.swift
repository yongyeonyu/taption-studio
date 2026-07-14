import Foundation

// MARK: - Word correction note application (자막학습 companion A)
//
// New extension file (no existing file edited): exposes the manual
// "re-apply corrections" entry point. Auto-apply after STT is a merge-time
// integration hook in the recognition-completion path, intentionally not wired
// here to keep the feature branch conflict-free with Dex's main.
extension ContentViewModel {
    /// Directory that backs the user's word-correction note.
    nonisolated static func wordCorrectionNoteDirectory() -> URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        return base.appendingPathComponent("SubtitleLearning", isDirectory: true)
    }

    var wordCorrectionNoteStore: WordCorrectionNoteStore {
        WordCorrectionNoteStore(directory: Self.wordCorrectionNoteDirectory())
    }

    /// Applies the stored word-correction note to the current subtitles for the
    /// given language (nil = language-agnostic rules only). Registers one undo
    /// step and returns how many segments changed; a no-op makes no mutation.
    @discardableResult
    func applyWordCorrections(language: String? = nil) -> Int {
        applyWordCorrections(note: wordCorrectionNoteStore.load(), language: language)
    }

    @discardableResult
    func applyWordCorrections(note: WordCorrectionNote, language: String?) -> Int {
        let before = subtitles
        let outcome = WordCorrectionSubtitleApplier.apply(note, to: before, language: language)
        guard outcome.didChange else { return 0 }
        subtitles = outcome.segments
        registerSubtitleEdit(before: before)
        logAutomation(
            "word_correction_applied",
            fields: [
                "changed_segment_count": .int(outcome.changedSegmentIDs.count),
                "total_corrections": .int(outcome.totalCorrections),
                "language": .string(language ?? "any"),
                "status": .string("ok")
            ]
        )
        return outcome.changedSegmentIDs.count
    }
}
