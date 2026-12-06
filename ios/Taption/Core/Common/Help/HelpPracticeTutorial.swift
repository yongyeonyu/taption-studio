import Foundation

/// The tutorial follows the first feature tour by itself, once per install rather than per
/// version: starting it means opening the sample.
nonisolated enum HelpPracticeStore {
    static let seenKey = "help.practice.seen"

    static func shouldAutoStart(defaults: UserDefaults = .standard) -> Bool {
        !defaults.bool(forKey: seenKey)
    }

    static func markSeen(defaults: UserDefaults = .standard) {
        defaults.set(true, forKey: seenKey)
    }
}

/// Where the throwaway sample lives, and the one test that keeps it out of the reader's
/// records: a media session whose subtitle or video sits under this directory is the
/// tutorial's, so no recent entry, autosave backup or project is made for it.
/// The practice sample's two speakers and their built-in avatars (owner 2026-11-07),
/// so the face button has a speaker with expressions and the expression step can pass.
/// Pure values: the caller assigns them without an undo entry and puts the reader's
/// own style back when the practice ends.
nonisolated enum HelpPracticeSampleSpeakers {
    static let speakerIDs = HelpStartStateCatalog.narratorSpeakerIDs

    /// Real rows alternate between the two speakers; silence rows keep no speaker.
    static func seeded(_ subtitles: [SubtitleSegment]) -> [SubtitleSegment] {
        var rowIndex = 0
        return subtitles.map { segment in
            guard !segment.isGap, !segment.isBlankSubtitle else { return segment }
            defer { rowIndex += 1 }
            return segment.updatingSpeaker(speakerIDs[rowIndex % speakerIDs.count])
        }
    }

    static func seeded(_ style: SubtitleStyleSettings) -> SubtitleStyleSettings {
        var style = style
        style.setSpeakerAvatarCharacter(SpeakerAvatarBuiltInPacks.tapti.character, for: 0)
        style.setSpeakerAvatarCharacter(SpeakerAvatarBuiltInPacks.ownerCat.character, for: 1)
        return style
    }
}

nonisolated enum HelpPracticeSampleLocation {
    static let directoryName = "HelpPractice"

    static func directory(in base: URL = FileManager.default.temporaryDirectory) -> URL {
        base.appendingPathComponent(directoryName, isDirectory: true)
    }

    static func contains(_ url: URL?, base: URL = FileManager.default.temporaryDirectory) -> Bool {
        guard let url else { return false }
        let root = directory(in: base).standardizedFileURL.path
        let path = url.standardizedFileURL.path
        return path == root || path.hasPrefix(root + "/")
    }
}

/// What the tutorial reads from the editor. A value, so a step's check is a pure test.
nonisolated struct HelpPracticeObservation: Equatable, Sendable {
    var playheadFrame = 0
    var zoomScale = 1.0
    var subtitleCount = 0
    var subtitleBoundaries: [Int] = []
    /// Texts and speaker avatar choices of the real subtitles, folded to one number so a
    /// cover (overwrite) or an expression change is visible without the rows.
    var subtitleContentSignature = 0
    var clipCount = 0
    var visibleClipCount = 0
    /// The video clips in timeline order; a reorder changes it without changing the count.
    var clipOrder: [String] = []
    var transitionCount = 0
    var undoDepth = 0
    var redoDepth = 0
    var searchMode = ""
    /// The playback speed on the transport's speed slider (1 = normal).
    var playbackRate = 1.0
    var sliceTarget = ""
    var eraserTarget = ""
    var isKeyboardVisible = false
    var selectedSubtitleID = ""
    var selectedClipID = ""
    var isPlaying = false
    var isLoopPlaybackActive = false
    var markerCount = 0
    var controlColumnSide = ""
    /// `WidgetRepositionGesturePolicy.Target.rawValue` while a widget is held for moving.
    var repositionTarget = ""
    // Mirrored from `HelpPracticeSignalLedger`: the editor's own routes and sources.
    var trackpadGestureCount = 0
    var lastTrackpadGesture = ""
    var lastTrackpadRoute = ""
    var editCount = 0
    var lastEditSource = ""
    var subtitleMoveModeActivationCount = 0
    var subtitleStepCount = 0
    var shortcutCount = 0
    var lastShortcutActionID = ""
    var selectionActionCount = 0
    var lastSelectionActionSource = ""
    var softwareKeyboardToolbarActionCount = 0
}

/// Observation-only mirror of editor signals the tutorial cannot read from
/// `ContentViewModel`: the touch widget's resolved route, the source of a slice or erase,
/// the special-area move-mode chord, the selection popup and the software keyboard
/// toolbar. Written on the main thread where the editor already acts (one assignment,
/// no publishing, no view invalidation) and read by the tutorial's poll. It changes no
/// behaviour: nothing reads it back into the editor.
final class HelpPracticeSignalLedger {
    static let shared = HelpPracticeSignalLedger()

    private(set) var trackpadGestureCount = 0
    private(set) var lastTrackpadGesture = ""
    /// `TouchWidgetTrackpadGestureRoute.rawValue` of the last touch-widget gesture.
    private(set) var lastTrackpadRoute = ""
    private(set) var editCount = 0
    private(set) var lastEditSource = ""
    private(set) var subtitleMoveModeActivationCount = 0
    /// Special `<<`/`>>` moves to the previous or next subtitle
    /// (`selectAdjacentSubtitleSegment` / `selectAdjacentVoiceScriptSegment`).
    private(set) var subtitleStepCount = 0
    /// Hardware-keyboard shortcuts the editor ran, as remappable action IDs
    /// (`HelpShortcutPractice.actionID(forRoute:)`).
    private(set) var shortcutCount = 0
    private(set) var lastShortcutActionID = ""
    private(set) var selectionActionCount = 0
    private(set) var lastSelectionActionSource = ""
    private(set) var softwareKeyboardToolbarActionCount = 0
    /// Set by a control that is about to request the selection popup, so the request
    /// itself can name the control instead of the timeline.
    var nextSelectionActionSource: String?

    init() {}

    func recordTrackpadGesture(_ gesture: String, route: String) {
        trackpadGestureCount += 1
        lastTrackpadGesture = gesture
        lastTrackpadRoute = route
    }

    func recordEdit(source: String) {
        editCount += 1
        lastEditSource = source
    }

    func recordSubtitleStep() {
        subtitleStepCount += 1
    }

    func recordShortcut(_ actionID: String) {
        shortcutCount += 1
        lastShortcutActionID = actionID
    }

    func recordSubtitleMoveMode(isActive: Bool) {
        if isActive { subtitleMoveModeActivationCount += 1 }
    }

    func recordSelectionActionRequested() {
        selectionActionCount += 1
        lastSelectionActionSource = nextSelectionActionSource ?? "timeline"
        nextSelectionActionSource = nil
    }


    func recordSoftwareKeyboardToolbarAction() {
        softwareKeyboardToolbarActionCount += 1
    }
}
