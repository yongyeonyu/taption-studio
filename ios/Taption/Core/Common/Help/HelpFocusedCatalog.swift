import Foundation

// MARK: - Focused Help (HLPTW1029A)
//
// Help shows two chapters only: the touch widget and segment (subtitle and
// clip) editing. This file owns their page list (data only). A touch-widget page
// is one `HelpGestureSpec`; a segment page reuses one guide step's copy
// (`help.guidebook.step.<id>.*`) and, when the manifest gives it one, that
// step's gesture animation. The rest of the linear guide stays in the bundle
// but is not shown.

nonisolated enum HelpFocusedChapter: String, CaseIterable, Identifiable, Sendable {
    case touchWidget = "touch-widget"
    case segmentEditing = "segment-editing"

    /// The chapters the home screen offers. Segment editing is hidden, not
    /// removed: its pages stay in the catalog and open from `HelpFocusedCatalog`.
    static let homeChapters: [HelpFocusedChapter] = [.touchWidget]

    var id: String { rawValue }
    var titleKey: String { "help.focused.chapter.\(rawValue).title" }
    var summaryKey: String { "help.focused.chapter.\(rawValue).summary" }
    var systemImage: String {
        switch self {
        case .touchWidget: return "hand.point.up.left"
        case .segmentEditing: return "rectangle.split.3x1"
        }
    }

    var sections: [HelpFocusedSection] {
        switch self {
        case .touchWidget: return [.overview, .trackpad, .buttons, .mistakes]
        case .segmentEditing: return [.subtitle, .clip, .compare]
        }
    }
}

nonisolated enum HelpFocusedSection: String, CaseIterable, Sendable {
    /// Widget map and one-page summary.
    case overview
    case trackpad
    case buttons
    /// "Not like this" comparisons (`HelpGestureMistakeCatalog`).
    case mistakes
    case subtitle
    case clip
    /// Side-by-side rules (two-finger push vs handle dwell).
    case compare

    var titleKey: String { "help.focused.section.\(rawValue).title" }
}

nonisolated struct HelpFocusedPage: Identifiable, Equatable, Sendable {
    enum Content: Equatable, Sendable {
        /// `HelpGestureSpecCatalog` id.
        case gesture(String)
        /// `help_guide_manifest.json` step id.
        case guideStep(String)
        /// The touch widget drawn with tappable areas that open their pages.
        case widgetMap
        /// Every gesture as a small looping animation.
        case summary
        /// `HelpGestureMistakeCatalog` id.
        case mistake(String)
        /// A segment scene with no guide step of its own
        /// (`HelpSegmentSpecCatalog.spec(forStep:)` key); copy under `help.focused.page.<id>`.
        case segmentScene(String)
        /// The two-finger slice next to the playhead-handle drag.
        case splitComparison
    }

    static let widgetMapID = "touch-widget-map"
    static let summaryID = "touch-widget-summary"
    static let hiddenClipRestoreID = "clip-hidden-restore"
    static let splitComparisonID = "split-comparison"

    /// `help.focused.page.<id>.<field>` for pages that carry their own copy.
    static func pageKey(_ id: String, _ field: String) -> String {
        ["help.focused.page", id, field].joined(separator: ".")
    }

    let section: HelpFocusedSection
    let content: Content

    var id: String {
        switch content {
        case .gesture(let specID): return specID
        case .guideStep(let stepID): return stepID
        case .widgetMap: return Self.widgetMapID
        case .summary: return Self.summaryID
        case .mistake(let id): return id
        case .segmentScene(let id): return id
        case .splitComparison: return Self.splitComparisonID
        }
    }

    var titleKey: String {
        switch content {
        case .gesture(let specID), .mistake(let specID): return HelpGestureCopyKeys.title(specID: specID)
        case .guideStep(let stepID): return HelpGuideCopyKeys.title(stepID: stepID)
        case .widgetMap: return "help.focused.page.map.title"
        case .summary: return "help.focused.page.summary.title"
        case .segmentScene(let id): return Self.pageKey(id, "title")
        case .splitComparison: return Self.pageKey(Self.splitComparisonID, "title")
        }
    }
}

nonisolated enum HelpFocusedCatalog {
    static let subtitleStepIDs = [
        "guide-04-01-select", "guide-04-02-edit-text", "guide-04-03-edit-time",
        "guide-04-04-resize", "guide-04-05-move-reorder", "guide-04-06-split",
        "guide-04-09-merge-overwrite", "guide-04-07-delete", "guide-04-08-silence-row",
        "guide-04-10-align-boundary", "guide-07-07-align-cuts"
    ]

    static let clipStepIDs = [
        "guide-07-01-select-clip", "guide-07-02-split-clip", "guide-07-03-merge-clips",
        "guide-07-04-trim-clip", "guide-07-05-reorder", "guide-07-06-dissolve",
        "guide-07-08-silence-cuts"
    ]

    static func chapter(containing pageID: String) -> HelpFocusedChapter? {
        HelpFocusedChapter.allCases.first { chapter in pages(in: chapter).contains { $0.id == pageID } }
    }

    static func pages(in chapter: HelpFocusedChapter) -> [HelpFocusedPage] {
        chapter.sections.flatMap(pages(in:))
    }

    static func pages(in section: HelpFocusedSection) -> [HelpFocusedPage] {
        switch section {
        case .overview:
            return [
                HelpFocusedPage(section: section, content: .widgetMap),
                HelpFocusedPage(section: section, content: .summary)
            ]
        case .mistakes:
            return HelpGestureMistakeCatalog.all.map { HelpFocusedPage(section: section, content: .mistake($0.id)) }
        case .trackpad:
            return HelpGestureSpecCatalog.all
                .filter { $0.category == .fingerGesture }
                .map { HelpFocusedPage(section: section, content: .gesture($0.id)) }
        case .buttons:
            return HelpGestureSpecCatalog.all
                .filter { $0.category == .buttonAction }
                .map { HelpFocusedPage(section: section, content: .gesture($0.id)) }
        case .subtitle:
            return subtitleStepIDs.map { HelpFocusedPage(section: section, content: .guideStep($0)) }
        case .clip:
            return clipStepIDs.map { HelpFocusedPage(section: section, content: .guideStep($0)) }
                + [HelpFocusedPage(section: section, content: .segmentScene(HelpFocusedPage.hiddenClipRestoreID))]
        case .compare:
            return [HelpFocusedPage(section: section, content: .splitComparison)]
        }
    }
}
