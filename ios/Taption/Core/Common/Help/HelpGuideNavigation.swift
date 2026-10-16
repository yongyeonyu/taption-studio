import Foundation

// MARK: - Help guide navigation
//
// Pure logic, no UI. The guide is ONE linear book: chapters in manifest order,
// steps in manifest order inside each chapter. Previous/next, progress and the
// chapter list all read this one order, so iPad's contents column, iPhone's
// chapter sheet and the prev/next buttons can never disagree.

nonisolated struct HelpGuideProgress: Equatable, Sendable {
    /// 1-based position of the step in the visible book.
    let position: Int
    let total: Int

    /// 0...1 for the progress bar.
    var fraction: Double {
        total > 0 ? Double(position) / Double(total) : 0
    }
}

nonisolated struct HelpGuideChapterSection: Equatable, Identifiable, Sendable {
    let chapter: HelpGuideChapter
    let steps: [HelpGuideStep]

    var id: String { chapter.id }
}

nonisolated struct HelpGuideNavigation: Equatable, Sendable {
    let filter: HelpGuideAvailabilityFilter
    /// Visible chapters (chapters without a visible step are dropped).
    let sections: [HelpGuideChapterSection]
    /// The one linear order.
    let steps: [HelpGuideStep]

    init(manifest: HelpGuideManifest, filter: HelpGuideAvailabilityFilter = .all) {
        self.filter = filter
        let visible = manifest.steps.filter { filter.includes($0.availability) }
        let grouped = Dictionary(grouping: visible, by: \.chapterID)
        let sections = manifest.chapters.compactMap { chapter -> HelpGuideChapterSection? in
            guard let chapterSteps = grouped[chapter.id], !chapterSteps.isEmpty else { return nil }
            return HelpGuideChapterSection(chapter: chapter, steps: chapterSteps)
        }
        self.sections = sections
        self.steps = sections.flatMap(\.steps)
    }

    var isEmpty: Bool { steps.isEmpty }
    var firstStepID: String? { steps.first?.id }

    func index(of stepID: String) -> Int? {
        steps.firstIndex(where: { $0.id == stepID })
    }

    func step(id stepID: String) -> HelpGuideStep? {
        index(of: stepID).map { steps[$0] }
    }

    /// `stepID` when it is visible, otherwise the first visible step.
    func resolvedStepID(_ stepID: String) -> String? {
        index(of: stepID) != nil ? stepID : firstStepID
    }

    func previousStepID(of stepID: String) -> String? {
        guard let index = index(of: stepID), index > 0 else { return nil }
        return steps[index - 1].id
    }

    func nextStepID(of stepID: String) -> String? {
        guard let index = index(of: stepID), index + 1 < steps.count else { return nil }
        return steps[index + 1].id
    }

    func progress(of stepID: String) -> HelpGuideProgress? {
        index(of: stepID).map { HelpGuideProgress(position: $0 + 1, total: steps.count) }
    }

    func section(containing stepID: String) -> HelpGuideChapterSection? {
        sections.first(where: { $0.steps.contains(where: { $0.id == stepID }) })
    }

    /// 1-based position of the step inside its chapter, with the chapter size.
    func chapterProgress(of stepID: String) -> HelpGuideProgress? {
        guard let section = section(containing: stepID),
              let index = section.steps.firstIndex(where: { $0.id == stepID }) else { return nil }
        return HelpGuideProgress(position: index + 1, total: section.steps.count)
    }
}
