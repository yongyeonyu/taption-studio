import Foundation

// MARK: - Why this file exists
//
// The Help screen used to be a *reference*: four tabs (main menu, touch widget,
// special buttons, canvas bars) that each listed a feature and described it.
// That answered "what does this button do?" but never "how do I finish a
// video?" — a first-time reader had to guess an order.
//
// This file turns Help into a *tutorial*: one ordered list of steps that starts
// on the Home screen and ends with a finished export. Following the steps in
// order produces a real, complete edit. Every step is one page and carries
//   1. the real UI screenshot for that state, and
//   2. a recorded example clip of the app performing the step,
// with the detailed operator surface (trackpad gestures, keyboard shortcuts)
// attached to the step where the reader actually needs it.
//
// The step copy is authored in `Language/screens/help_tutorial.json` as ordinary Help
// topics whose id starts with `help-tutorial-`. That keeps one authoring
// pipeline, one translation pipeline and one cache contract. This file owns
// only the ORDER and the cross-references — never the sentences.

// MARK: - Phases

/// The six acts of the tutorial. Steps are grouped under these in the step list
/// so a reader can see how far along the edit they are.
enum HelpTutorialPhase: String, CaseIterable, Identifiable, Equatable, Sendable {
    case start
    case navigate
    case caption
    case edit
    case controls
    case deliver

    var id: String { rawValue }

    var titleKey: String { "help.tutorial.phase.\(rawValue)" }

    var fallbackTitle: String {
        switch self {
        case .start: return "1. Start a project"
        case .navigate: return "2. Move around the timeline"
        case .caption: return "3. Create subtitles"
        case .edit: return "4. Edit subtitles"
        case .controls: return "5. Trackpad and clips"
        case .deliver: return "6. Style and export"
        }
    }
}

// MARK: - Step model

/// One tutorial page.
///
/// `title`/`goal`/`bullets` are localized by the existing Help pipeline, so they
/// arrive already translated. `screenshotName` and `clipName` are
/// language-independent media identities: the same asset illustrates the step in
/// every language, exactly like the pre-existing Help screenshots.
struct HelpTutorialStep: Identifiable, Equatable, Sendable {
    let id: String
    let phase: HelpTutorialPhase
    /// 1-based position in the tutorial.
    let index: Int
    let title: String
    /// What the reader accomplishes by the end of this page.
    let goal: String
    let bullets: [HelpSlide]
    /// Real UI screenshot asset name. `nil` when the step is purely textual.
    let screenshotName: String?
    /// Recorded example clip name (without extension). `nil` when none exists.
    let clipName: String?
    /// Touch-widget / canvas-bar slide ids whose illustrations and descriptions
    /// are shown as this step's " details" surface.
    let gestureSlideIDs: [String]
    /// `KeyboardShortcutCatalog.Shortcut.id` values relevant to this step.
    let shortcutIDs: [String]
}

// MARK: - Descriptors

/// The static, non-copy half of a step: its phase and which existing detail
/// surfaces belong to it. Authoring copy happens in `help.json`; re-ordering or
/// re-homing a step happens here.
struct HelpTutorialStepDescriptor: Equatable, Sendable {
    let id: String
    let phase: HelpTutorialPhase
    let gestureSlideIDs: [String]
    let shortcutIDs: [String]
}

extension HelpTutorialPhase {
    func localizedTitle(using localization: AppUILocalization) -> String {
        localization.text(key: titleKey, source: fallbackTitle)
    }
}

enum HelpTutorialCatalog {

    static let stepPrefix = "help-tutorial-"

    /// Declaration order is the tutorial order. A step present in the catalog
    /// but missing here keeps its catalog order and lands in `.start`; a step
    /// present here but missing from the catalog is simply not rendered.
    nonisolated static let descriptors: [HelpTutorialStepDescriptor] = [
        // 1. Start a project — home screen through first playback.
        descriptor("help-tutorial-01-welcome", .start, []),
        descriptor("help-tutorial-02-open-media", .start, []),
        descriptor("help-tutorial-03-editor-tour", .start, []),
        descriptor("help-tutorial-04-playback", .start, [],
                   shortcutIDs: ["play_pause", "stop_playback"]),

        // 2. Move around the timeline.
        descriptor("help-tutorial-05-timeline-overview", .navigate, []),
        descriptor("help-tutorial-06-zoom", .navigate, ["help-touch-widget-slide-10"]),
        descriptor("help-tutorial-07-scrub", .navigate, [
            "help-touch-widget-slide-1",
            "help-touch-widget-slide-4"
        ]),
        descriptor("help-tutorial-08-precise-scrub", .navigate, [
            "help-touch-widget-slide-2",
            "help-touch-widget-slide-3"
        ], shortcutIDs: ["step_frame", "jump_playback_boundary"]),
        descriptor("help-tutorial-09-playback-nav", .navigate, [
            "help-touch-widget-slide-17",
            "help-touch-widget-slide-18",
            "help-touch-widget-slide-19"
        ], shortcutIDs: ["move_subtitle"]),

        // 3. Create subtitles.
        descriptor("help-tutorial-10-auto-caption", .caption, []),
        descriptor("help-tutorial-11-recognition-progress", .caption, []),
        descriptor("help-tutorial-12-video-analysis", .caption, []),
        descriptor("help-tutorial-13-align-cuts", .caption, ["help-touch-widget-slide-23"],
                   shortcutIDs: ["snap_boundary"]),

        // 4. Edit subtitles.
        descriptor("help-tutorial-14-select-and-edit", .edit, [],
                   shortcutIDs: ["edit_text", "delete_subtitle"]),
        descriptor("help-tutorial-15-resize-and-move", .edit, [],
                   shortcutIDs: ["adjust_start", "adjust_end", "overwrite_neighbor"]),
        descriptor("help-tutorial-16-split-and-merge", .edit, [
            "help-touch-widget-slide-6",
            "help-touch-widget-slide-11",
            "help-touch-widget-slide-15",
            "help-touch-widget-slide-16"
        ], shortcutIDs: ["slice", "confirm_cancel", "overwrite_neighbor_chord"]),
        descriptor("help-tutorial-17-keyboard-shortcuts", .edit, [
            "help-touch-widget-slide-7"
        ], shortcutIDs: KeyboardShortcutCatalog.shortcuts.map(\.id)),
        descriptor("help-tutorial-18-text-input", .edit, [],
                   shortcutIDs: ["soft_break", "select_text", "popup_navigation"]),

        // 5. Trackpad and clips — the full operator surface.
        descriptor("help-tutorial-19-trackpad-gestures", .controls, [
            "help-touch-widget-slide-1",
            "help-touch-widget-slide-2",
            "help-touch-widget-slide-3",
            "help-touch-widget-slide-4",
            "help-touch-widget-slide-5",
            "help-touch-widget-slide-11",
            "help-touch-widget-slide-12",
            "help-touch-widget-slide-13",
            "help-touch-widget-slide-14"
        ]),
        descriptor("help-tutorial-20-special-buttons", .controls, [
            "help-touch-widget-slide-8",
            "help-touch-widget-slide-9",
            "help-touch-widget-slide-20",
            "help-touch-widget-slide-21",
            "help-touch-widget-slide-22",
            "help-touch-widget-slide-23",
            "help-touch-widget-slide-24",
            "help-touch-widget-slide-25",
            "help-touch-widget-slide-26",
            "help-touch-widget-slide-27",
            "help-touch-widget-slide-28",
            "help-touch-widget-slide-29",
            "help-touch-widget-slide-30",
            "help-touch-widget-slide-31",
            "help-touch-widget-slide-32",
            "help-touch-widget-slide-33",
            "help-touch-widget-slide-34"
        ]),
        descriptor("help-tutorial-21-clips-and-cuts", .controls, [
            "help-touch-widget-slide-12"
        ], shortcutIDs: ["split_clip", "trim_clip_to_playhead", "move_clip"]),
        descriptor("help-tutorial-22-markers-and-chapters", .controls, [],
                   shortcutIDs: ["toggle_marker", "jump_marker"]),

        // 6. Style and export.
        descriptor("help-tutorial-23-subtitle-style", .deliver, []),
        descriptor("help-tutorial-24-save-subtitles", .deliver, []),
        descriptor("help-tutorial-25-export-video", .deliver, []),
        descriptor("help-tutorial-26-final-cut-project", .deliver, []),
        descriptor("help-tutorial-27-save-and-reopen", .deliver, []),
        descriptor("help-tutorial-28-finish", .deliver, [])
    ]

    nonisolated static func descriptor(for stepID: String) -> HelpTutorialStepDescriptor? {
        descriptors.first { $0.id == stepID }
    }

    nonisolated static func isStep(_ topic: HelpTopic) -> Bool {
        topic.id.hasPrefix(stepPrefix)
    }

    /// Turns whichever Help topics are tutorial steps into ordered steps.
    ///
    /// Returns an empty array when the catalog has no tutorial topics, so a
    /// missing or unreadable catalog degrades to the previous reference layout
    /// instead of showing an empty tutorial.
    nonisolated static func steps(from topics: [HelpTopic]) -> [HelpTutorialStep] {
        let stepTopics = topics.filter { isStep($0) && !$0.slides.isEmpty }
        guard !stepTopics.isEmpty else { return [] }

        let ordered = stepTopics.sorted { lhs, rhs in
            (order(of: lhs.id), lhs.id) < (order(of: rhs.id), rhs.id)
        }

        return ordered.enumerated().map { offset, topic in
            let descriptor = descriptor(for: topic.id)
            let firstSlide = topic.slides.first
            return HelpTutorialStep(
                id: topic.id,
                phase: descriptor?.phase ?? .start,
                index: offset + 1,
                title: topic.title,
                goal: topic.summary,
                bullets: topic.slides,
                screenshotName: Self.trim(firstSlide?.imageName),
                clipName: Self.trim(firstSlide?.clipName),
                gestureSlideIDs: descriptor?.gestureSlideIDs ?? [],
                shortcutIDs: descriptor?.shortcutIDs ?? []
            )
        }
    }

    /// Steps grouped into phases, preserving tutorial order inside each phase.
    nonisolated static func phases(from steps: [HelpTutorialStep]) -> [HelpTutorialPhase] {
        var seen: [HelpTutorialPhase] = []
        for step in steps where !seen.contains(step.phase) {
            seen.append(step.phase)
        }
        return seen
    }

    nonisolated private static func order(of stepID: String) -> Int {
        descriptor(for: stepID).flatMap { descriptors.firstIndex(of: $0) } ?? Int.max
    }

    nonisolated private static func trim(_ value: String?) -> String? {
        guard let value else { return nil }
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    nonisolated private static func descriptor(
        _ id: String,
        _ phase: HelpTutorialPhase,
        _ gestureSlideIDs: [String],
        shortcutIDs: [String] = []
    ) -> HelpTutorialStepDescriptor {
        HelpTutorialStepDescriptor(
            id: id,
            phase: phase,
            gestureSlideIDs: gestureSlideIDs,
            shortcutIDs: shortcutIDs
        )
    }
}

// MARK: - Media policy

enum HelpTutorialMediaPolicy {

    /// Resource bundle holding one recorded clip per tutorial step.
    static let clipBundleName = "HelpTutorialClips"

    /// A step's clip URL, or `nil` when the clip is not bundled yet.
    ///
    /// Missing media is a normal state, not an error: the capture campaign fills
    /// these in over time and the page renders text-only until then, exactly
    /// like the pre-existing screenshot guard.
    nonisolated static func clipURL(for step: HelpTutorialStep) -> URL? {
        guard let bundle = Bundle.main.url(
            forResource: clipBundleName,
            withExtension: "bundle"
        ).flatMap(Bundle.init(url:)) else {
            return nil
        }
        return bundle.url(forResource: step.clipName ?? step.id, withExtension: "mp4")
    }

    /// Resolves a step's screenshot only when the asset is actually present, so
    /// an un-captured step never renders an empty image box.
    nonisolated static func resolvedScreenshotName(
        for step: HelpTutorialStep,
        assetExists: (String) -> Bool
    ) -> String? {
        guard let name = step.screenshotName, assetExists(name) else { return nil }
        return name
    }
}
