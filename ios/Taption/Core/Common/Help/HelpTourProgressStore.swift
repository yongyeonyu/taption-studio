import Foundation

/// Which hands-on steps the reader has really done, per install. A step is recorded
/// only when its check passed in the editor, never on Skip, so Help's chapter list says
/// what was practised. Unknown ids (a renamed or removed step) are dropped on read and
/// refused on write, so the catalog stays the only list of steps.
nonisolated enum HelpTourProgressStore {
    static let completedKey = "help.tour.completedStepIDs"

    static func completedStepIDs(
        defaults: UserDefaults = .standard,
        known: [HelpTourStep] = HelpTourCatalog.handsOn
    ) -> Set<String> {
        let stored = defaults.stringArray(forKey: completedKey) ?? []
        let knownIDs = Set(known.map(\.id))
        return Set(stored).intersection(knownIDs)
    }

    @discardableResult
    static func markCompleted(
        _ stepID: String,
        defaults: UserDefaults = .standard,
        known: [HelpTourStep] = HelpTourCatalog.handsOn
    ) -> Set<String> {
        var completed = completedStepIDs(defaults: defaults, known: known)
        guard known.contains(where: { $0.id == stepID }) else { return completed }
        completed.insert(stepID)
        defaults.set(completed.sorted(), forKey: completedKey)
        return completed
    }

    /// Forgets `steps` only: the touch widget's Start over keeps the shortcut progress.
    static func reset(defaults: UserDefaults = .standard, steps: [HelpTourStep] = HelpTourCatalog.practice) {
        let remaining = completedStepIDs(defaults: defaults).subtracting(steps.map(\.id))
        defaults.set(remaining.sorted(), forKey: completedKey)
    }

    /// Help's chapter rows, in `HelpTourChapter` order, over the steps this device can
    /// do. Chapters with no step are left out.
    static func chapters(
        steps: [HelpTourStep],
        completed: Set<String>
    ) -> [HelpTourChapterProgress] {
        HelpTourChapter.allCases.compactMap { chapter in
            let chapterSteps = steps.filter { $0.chapter == chapter }
            guard !chapterSteps.isEmpty else { return nil }
            return HelpTourChapterProgress(
                chapter: chapter,
                steps: chapterSteps,
                doneCount: chapterSteps.filter { completed.contains($0.id) }.count
            )
        }
    }

    /// The chapter Resume opens: the first with something left to do, or nil when the
    /// set is finished (or untouched, when `requiresProgress` is set).
    static func resumeChapter(
        in chapters: [HelpTourChapterProgress]
    ) -> HelpTourChapterProgress? {
        chapters.first { !$0.isComplete }
    }
}

nonisolated struct HelpTourChapterProgress: Identifiable, Equatable, Sendable {
    let chapter: HelpTourChapter
    let steps: [HelpTourStep]
    let doneCount: Int

    var id: String { chapter.rawValue }
    var total: Int { steps.count }
    var isComplete: Bool { doneCount >= total && total > 0 }
    var titleKey: String { "help.tour.chapter.\(chapter.rawValue)" }

    static func == (lhs: HelpTourChapterProgress, rhs: HelpTourChapterProgress) -> Bool {
        lhs.chapter == rhs.chapter && lhs.steps.map(\.id) == rhs.steps.map(\.id) && lhs.doneCount == rhs.doneCount
    }
}

extension HelpTourProgressStore {
    /// The index the overlay opens at: the first step not in `completed`, or 0 when
    /// every step is done (starting the chapter over).
    static func firstIncompleteIndex(in steps: [HelpTourStep], completed: Set<String>) -> Int {
        steps.firstIndex { !completed.contains($0.id) } ?? 0
    }
}
