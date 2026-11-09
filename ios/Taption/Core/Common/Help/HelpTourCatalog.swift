import Foundation

/// Every step of the feature tour and the hands-on tutorial, as data. A step is one
/// entry here plus its two copy entries in `Language/screens/help_tutorial_core.json`;
/// a step that needs a new editor signal also adds one `HelpPracticeObservation` field
/// and a condition reading it. Nothing here touches UI: the overlays read the lists.
nonisolated enum HelpTourCatalog {
    /// The tell-only feature tour, in the order the overlay walks it.
    static let coreTour: [HelpTourStep] = [
        .tell("exampleRecent", chapter: .start, anchors: [.recentExample]),
        .tell(exampleOpenStepID, chapter: .start, anchors: [.openProject]),
        .tell("welcome", chapter: .start, anchors: .none),
        .tell("playback", chapter: .tools, anchors: [.playbackTransport]),
        .tell("specialColumn", chapter: .tools, anchors: [.specialColumn], prefersLeadingCard: true),
        .tell("zoomButtons", chapter: .zoom, anchors: [.zoomIn, .zoomOut], prefersLeadingCard: true),
        .tell("zoomWindow", chapter: .zoom, anchors: [.zoomWindow, .zoomFit], prefersLeadingCard: true),
        .tell("specialSkip", chapter: .navigation, anchors: [.specialPrevious, .specialNext], prefersLeadingCard: true),
        .tell("specialPlayRepeat", chapter: .tools, anchors: [.specialPlayback, .specialRepeat], prefersLeadingCard: true),
        .tell("specialMarkerSpeaker", chapter: .tools, anchors: [.specialMarkerMemo, .specialSpeakerExpression], prefersLeadingCard: true),
        .tell("specialClipEdit", chapter: .timeline, anchors: [.specialClipReorder, .specialClipTransition], prefersLeadingCard: true),
        .tell("specialHistory", chapter: .history, anchors: [.specialUndo, .specialRedo], prefersLeadingCard: true, hasPhoneDetail: true),
        .tell("clip", chapter: .timeline, anchors: [.clipTimeline]),
        .tell("subtitleSegment", chapter: .timeline, anchors: [.subtitleTrack]),
        .tell("subtitleText", chapter: .timeline, anchors: [.subtitleTrack]),
        .tell("subtitleTiming", chapter: .timeline, anchors: [.subtitleTrack]),
        .tell("splitMerge", chapter: .cutting, anchors: [.clipTimeline]),
        .tell("generate", chapter: .tools, anchors: [.autoCaption]),
        .tell("done", chapter: .finish, anchors: .none),
    ]

    /// The tour step whose Next opens the example project from Home.
    static let exampleOpenStepID = "exampleOpen"

    /// The hands-on tutorial over the real editor, grouped by chapter in Help's order. A
    /// step passes only for the asked action: the touch widget's recognised gesture when
    /// the step is a gesture, the editor's own route or source for the action, and a real
    /// change in the editor. Each step leaves the sample as the next one needs it.
    static let practice: [HelpTourStep] = [
        // Navigation: the touch widget moves the playhead three ways; the buttons jump.
        .do("scrub", chapter: .navigation, anchors: [.touchWidget],
            preview: "help-touch-widget-slide-1", gesture: .scrub,
            result: .both(.playheadMoved, .touchWidgetRoute("pan"))),
        .do("slowSearch", chapter: .navigation, anchors: [.touchWidget],
            preview: "help-touch-widget-slide-2", gesture: .slowSearch,
            result: .both(.playheadMoved, .touchWidgetRoute("precise_scrub"))),
        .do("fastSearch", chapter: .navigation, anchors: [.touchWidget],
            preview: "help-touch-widget-slide-3", gesture: .fastShuttle,
            result: .both(.playheadMoved, .touchWidgetRoute("shuttle"))),
        // Special << >> select the previous or next subtitle and park the playhead in
        // its middle (`selectAdjacentSubtitleSegment`); they are not the transport's
        // boundary skip, so neither the landing frame nor slide 9 describes them.
        .do("skipBoundary", chapter: .navigation, anchors: [.specialPrevious, .specialNext],
            preview: nil,
            result: .all(.playheadMoved, .notViaTouchWidget, .subtitleStepped)),
        .do("frameStep", chapter: .navigation, anchors: [.playbackTransport],
            preview: "help-touch-widget-slide-20",
            result: .both(.playheadMoved, .notViaTouchWidget)),
        // Zoom: pinch, then the four buttons. Fit ends at the fit scale.
        .do("pinch", chapter: .zoom, anchors: [.touchWidget],
            preview: "help-touch-widget-slide-4", gesture: .pinch,
            result: .both(.zoomChanged, .touchWidgetRoute("pinch"))),
        .do("zoomIn", chapter: .zoom, anchors: [.zoomIn],
            preview: "help-touch-widget-slide-10",
            result: .both(.zoomIncreased, .notViaTouchWidget)),
        .do("zoomOut", chapter: .zoom, anchors: [.zoomOut],
            preview: "help-touch-widget-slide-10",
            result: .both(.zoomDecreased, .notViaTouchWidget)),
        .do("zoomEightSeconds", chapter: .zoom, anchors: [.zoomWindow],
            preview: "help-touch-widget-slide-10",
            result: .all(.zoomChanged, .notViaTouchWidget, .zoomNotAtFit)),
        .do("zoomFit", chapter: .zoom, anchors: [.zoomFit],
            preview: "help-touch-widget-slide-10",
            result: .both(.zoomReachedFit, .notViaTouchWidget)),
        // Cutting: two-finger slices, the handle, then the scissors and eraser with their holds.
        .do("sliceSubtitle", chapter: .cutting, anchors: [.touchWidget, .subtitleTrack],
            preview: "help-touch-widget-slide-11", gesture: .slice,
            result: .both(.subtitleAdded, .editSource("timeline_trackpad_two_finger"))),
        .do("sliceClip", chapter: .cutting, anchors: [.touchWidget, .clipTimeline],
            preview: "help-touch-widget-slide-12", gesture: .slice,
            result: .both(.clipAdded, .editSource("timeline_trackpad_two_finger"))),
        .do("handleSlice", chapter: .cutting, anchors: [.clipTimeline, .subtitleTrack],
            preview: HelpGestureSpecCatalog.handleDragID,
            result: .both(.subtitleAdded, .editSource("playhead_slice_handle"))),
        .do("scissorsTarget", chapter: .cutting, anchors: [.playbackTransport],
            preview: "help-touch-widget-slide-18",
            result: .both(.sliceTargetChanged, .notViaTouchWidget)),
        .do("scissorsCut", chapter: .cutting, anchors: [.playbackTransport],
            preview: "help-touch-widget-slide-24",
            result: .both(.either(.subtitleAdded, .clipAdded), .editSource("transport_scissors"))),
        .do("eraserTarget", chapter: .cutting, anchors: [.playbackTransport],
            preview: "help-touch-widget-slide-18",
            result: .both(.eraserTargetChanged, .notViaTouchWidget)),
        .do("eraser", chapter: .cutting, anchors: [.playbackTransport],
            preview: "help-touch-widget-slide-26",
            result: .both(.either(.subtitleRemoved, .visibleClipRemoved), .editSourcePrefix("transport_eraser"))),
        // History and alignment.
        .do("undo", chapter: .history, anchors: [.touchWidget],
            preview: "help-touch-widget-slide-13", gesture: .twoFingerUndo, result: .undoDepthFell),
        .do("redo", chapter: .history, anchors: [.touchWidget],
            preview: "help-touch-widget-slide-14", gesture: .threeFingerRedo, result: .redoDepthFell),
        .do("alignBoundary", chapter: .history, anchors: [.touchWidget, .subtitleTrack],
            preview: "help-touch-widget-slide-5", gesture: .twoFingerAlign,
            result: .both(.subtitleBoundariesChanged, .touchWidgetRoute("two_finger_boundary_alignment"))),
        .do("alignTiming", chapter: .history, anchors: [.playbackTransport],
            preview: nil,
            result: .all(.subtitleBoundariesChanged, .subtitleCountSame, .notViaTouchWidget, .noEdit)),
        // Playback and tools.
        .do("play", chapter: .tools, anchors: [.playbackTransport],
            preview: "help-touch-widget-slide-8",
            result: .both(.playbackToggled, .notViaTouchWidget)),
        .do("repeatPlayback", chapter: .tools, anchors: [.specialRepeat],
            preview: "help-touch-widget-slide-22",
            result: .loopPlaybackToggled),
        .do("searchMode", chapter: .tools, anchors: [.playbackTransport],
            preview: "help-touch-widget-slide-17",
            result: .both(.searchModeChanged, .notViaTouchWidget)),
        .do("controlColumnMove", chapter: .tools, anchors: [.specialPlayback, .specialColumn],
            preview: "help-touch-widget-slide-19",
            result: .controlColumnMoved),
        .do("subtitleMoveMode", chapter: .tools, anchors: [.specialPrevious, .specialNext],
            preview: nil,
            result: .all(.subtitleMoveModeUsed, .subtitleBoundariesChanged, .subtitleCountSame),
            setup: .subtitleSelected),
        .do("marker", chapter: .tools, anchors: [.specialMarkerMemo],
            preview: nil,
            result: .markerAdded),
        .do("expression", chapter: .tools, anchors: [.specialSpeakerExpression],
            preview: nil,
            result: .all(.subtitleContentChanged, .subtitleCountSame, .noEdit),
            setup: .subtitleSelected),
        // Keyboard: the software keyboard only; a hardware keyboard skips these.
        .do("pencil", chapter: .keyboard, anchors: [.playbackTransport],
            preview: "help-touch-widget-slide-30",
            result: .both(.keyboardAppeared, .notViaTouchWidget), availability: .softwareKeyboard),
        .do("keyboardScrub", chapter: .keyboard, anchors: [.touchWidget],
            preview: "help-touch-widget-slide-7", gesture: .scrub,
            result: .all(.keyboardVisible, .playheadMoved, .touchWidgetRoute("pan")),
            availability: .softwareKeyboard),
        .do("keyboardToolbar", chapter: .keyboard, anchors: [.playbackTransport],
            preview: nil,
            result: .both(.keyboardVisible, .softwareKeyboardToolbarUsed), availability: .softwareKeyboard),
        // Direct manipulation on the timeline.
        .do("timelineSelect", chapter: .timeline, anchors: [.subtitleTrack],
            preview: nil,
            result: .both(.subtitleSelectionChanged, .notViaTouchWidget)),
        .do("timelineTrim", chapter: .timeline, anchors: [.subtitleTrack],
            preview: nil,
            result: .all(.subtitleBoundariesChanged, .subtitleCountSame, .notViaTouchWidget, .noEdit),
            setup: .subtitleSelected),
        .do("timelineHoldSelect", chapter: .timeline, anchors: [.subtitleTrack],
            preview: nil,
            result: .selectionActionOpened("timeline")),
        .do("clipReorder", chapter: .timeline, anchors: [.specialClipReorder, .clipTimeline],
            preview: nil,
            result: .clipOrderChanged, setup: .twoClips),
        .do("clipTransition", chapter: .timeline, anchors: [.specialClipTransition, .clipTimeline],
            preview: nil,
            result: .transitionAdded, setup: .twoClips),
    ]

    /// The first start's short path: the core six, in this order, taken from `practice`.
    static let firstRunIDs = ["scrub", "pinch", "sliceSubtitle", "undo", "pencil", "play"]

    static var firstRun: [HelpTourStep] {
        firstRunIDs.compactMap { id in practice.first { $0.id == id } }
    }

    /// The keyboard shortcut practice (owner 2026-11-06), opened from Help's Shortcuts
    /// tab. Each step names the action it asks for; the card draws its chord on the
    /// reader's chosen keyboard and the step passes when the editor ran that shortcut.
    /// Every shortcut in Help's list, in six chapters (owner 2026-11-07).
    static let shortcutPractice: [HelpTourStep] = {
        typealias P = HelpShortcutPractice
        let selected = HelpTourSetup.subtitleSelected
        return [
            .press("shortcutPlay", chapter: .shortcutPlayback, action: "play_pause"),
            .press("shortcutStopPlayback", chapter: .shortcutPlayback, action: P.stopPlaybackActionID),
            .press("shortcutFramePrevious", chapter: .shortcutPlayback, action: "step_frame_previous"),
            .press("shortcutFrame", chapter: .shortcutPlayback, action: "step_frame_next"),
            .press("shortcutSubtitleStart", chapter: .shortcutPlayback, action: "move_subtitle_start"),
            .press("shortcutSubtitleEnd", chapter: .shortcutPlayback, action: "move_subtitle_end"),
            .press("shortcutSnapBoundary", chapter: .shortcutPlayback, action: P.snapBoundaryActionID, setup: selected),

            .press("shortcutPullStart", chapter: .shortcutEditing, action: "adjust_start_pull", setup: selected),
            .press("shortcutPushStart", chapter: .shortcutEditing, action: "adjust_start_push", setup: selected),
            .press("shortcutPullEnd", chapter: .shortcutEditing, action: "adjust_end_pull", setup: selected),
            .press("shortcutPushEnd", chapter: .shortcutEditing, action: "adjust_end_push", setup: selected),
            .press("shortcutDelete", chapter: .shortcutEditing, action: "delete_subtitle", setup: selected),
            .press("shortcutUndo", chapter: .shortcutEditing, action: P.undoActionID),
            .press("shortcutRedo", chapter: .shortcutEditing, action: P.redoActionID),

            .press("shortcutMarker", chapter: .shortcutMarkers, action: "toggle_marker"),
            .press("shortcutMarkerPrevious", chapter: .shortcutMarkers, action: "jump_previous_marker"),
            .press("shortcutMarkerNext", chapter: .shortcutMarkers, action: "jump_next_marker"),

            .press("shortcutSplitClip", chapter: .shortcutClips, action: "split_clip"),
            .press("shortcutTrimClipStart", chapter: .shortcutClips, action: "trim_clip_leading"),
            .press("shortcutTrimClipEnd", chapter: .shortcutClips, action: "trim_clip_trailing"),
            .press("shortcutMoveClipNext", chapter: .shortcutClips, action: "move_clip_next"),
            .press("shortcutMoveClipPrevious", chapter: .shortcutClips, action: "move_clip_previous"),

            .press("shortcutSlice", chapter: .shortcutSplitMerge, action: "slice_subtitle", setup: selected),
            .press("shortcutSliceConfirm", chapter: .shortcutSplitMerge, action: P.splitConfirmActionID),
            .press("shortcutMergeNext", chapter: .shortcutSplitMerge, action: "merge_next", setup: selected),
            .press("shortcutPopupChoose", chapter: .shortcutSplitMerge, action: P.popupNavigationActionID),
            .press("shortcutPopupConfirm", chapter: .shortcutSplitMerge, action: P.popupConfirmActionID),
            .press("shortcutMergePrevious", chapter: .shortcutSplitMerge, action: "merge_previous", setup: selected),
            .press("shortcutPopupCancel", chapter: .shortcutSplitMerge, action: P.escapeActionID),

            .press("shortcutEditText", chapter: .shortcutText, action: P.editTextActionID, setup: selected),
            .press("shortcutSoftBreak", chapter: .shortcutText, action: P.softBreakActionID),
            .press("shortcutSelectText", chapter: .shortcutText, action: P.selectTextActionID),
            .press("shortcutCommitText", chapter: .shortcutText, action: P.commitTextActionID),
        ]
    }()

    static var all: [HelpTourStep] { coreTour + practice + shortcutPractice }

    /// Every hands-on step whose completion is saved: the touch widget and the shortcuts.
    static var handsOn: [HelpTourStep] { practice + shortcutPractice }

    /// The shortcut chapter the Shortcuts tab opens: the first with a step not yet done,
    /// or the first chapter again when every shortcut step is done.
    static func shortcutResumeChapter(completed: Set<String>) -> HelpTourChapter {
        HelpTourChapter.shortcutChapters.first { chapter in
            shortcutPractice.contains { $0.chapter == chapter && !completed.contains($0.id) }
        } ?? .shortcutPlayback
    }

    /// The hands-on steps a chapter hand-off chooses from. The shortcut chapters join
    /// after the touch widget only with a hardware keyboard (owner 2026-11-07), and
    /// always continue among themselves once a shortcut chapter is open.
    static func handOnSteps(after chapter: HelpTourChapter?, hasHardwareKeyboard: Bool) -> [HelpTourStep] {
        hasHardwareKeyboard || (chapter?.isShortcutChapter ?? false) ? handsOn : practice
    }

    /// The hands-on chapter that follows `chapter` in Help's order and has a step in
    /// `steps` (this device's available practice); the first such chapter for `nil`,
    /// and `nil` after the last. The start tour and the first run hand on to it.
    static func chapter(after chapter: HelpTourChapter?, in steps: [HelpTourStep]) -> HelpTourChapter? {
        let chapters = HelpTourChapter.allCases.filter { candidate in steps.contains { $0.chapter == candidate } }
        guard let chapter else { return chapters.first }
        guard let position = HelpTourChapter.allCases.firstIndex(of: chapter) else { return nil }
        return chapters.first { HelpTourChapter.allCases.firstIndex(of: $0)! > position }
    }

    static func step(_ id: String) -> HelpTourStep? {
        all.first { $0.id == id }
    }

    /// The steps this device can do: phone or pad steps, and the software keyboard's
    /// steps only when no hardware keyboard is attached.
    static func available(
        _ steps: [HelpTourStep],
        isPad: Bool,
        hasHardwareKeyboard: Bool
    ) -> [HelpTourStep] {
        steps.filter { step in
            (isPad ? step.availability.pad : step.availability.phone)
                && !(hasHardwareKeyboard && step.availability.needsSoftwareKeyboard)
        }
    }
}

/// The chapters Help groups steps under. Order is the Help home's order.
nonisolated enum HelpTourChapter: String, CaseIterable, Sendable {
    case start
    case navigation
    case zoom
    case cutting
    /// Undo, redo and boundary alignment.
    case history
    /// Playback, repeat, search mode, markers, expressions and the bottom menu.
    case tools
    case keyboard
    /// Direct manipulation of clips and subtitles on the timeline.
    case timeline
    /// The keyboard shortcut practice: playback and moving, subtitle editing, markers,
    /// clips, split and merge, subtitle text. None holds a touch widget step.
    case shortcutPlayback
    case shortcutEditing
    case shortcutMarkers
    case shortcutClips
    case shortcutSplitMerge
    case shortcutText
    case finish

    static let shortcutChapters: [HelpTourChapter] = [
        .shortcutPlayback, .shortcutEditing, .shortcutMarkers, .shortcutClips, .shortcutSplitMerge, .shortcutText,
    ]

    var isShortcutChapter: Bool { Self.shortcutChapters.contains(self) }
}

/// One tutorial step. `id` is the copy key stem and the stable identity; the tour's
/// keys stay `help.tutorial.core.<id>.title/body` and the hands-on tutorial's
/// `help.practice.<id>.what/point` until the copy moves.
nonisolated struct HelpTourStep: Identifiable, Sendable {
    nonisolated enum Kind: Equatable, Sendable {
        /// Explains a control; Next moves on.
        case tell
        /// Waits until `requirement` is met in the editor.
        case `do`
    }

    let id: String
    let chapter: HelpTourChapter
    let kind: Kind
    /// Shared stem of the step's two copy keys.
    let copyKeyPrefix: String
    let anchors: HelpTourAnchors
    /// The gesture animation the card previews beside the text, when the step has one.
    let previewSpecID: String?
    /// What must happen in the editor before a `do` step is done. Tell steps have none.
    let requirement: HelpTourRequirement?
    let availability: HelpTourAvailability
    /// What the editor must already show before the step's start observation is taken.
    let setup: HelpTourSetup?
    /// The tour places the card left of the target, so the connector enters at its left centre.
    var prefersLeadingCard = false
    /// A shortcut step's action (`KeyboardShortcutCatalog.RemappableAction.id`, or undo).
    var shortcutActionID: String? = nil
    /// The iPhone shows different controls, so the step has its own `.phoneBody` copy.
    var hasPhoneDetail = false

    /// The bold line: the tour's `.title`, the hands-on tutorial's `.what`.
    var headlineKey: String { "\(copyKeyPrefix).\(kind == .tell ? "title" : "what")" }
    /// The explanation: the tour's `.body`, the hands-on tutorial's `.point`.
    var detailKey: String { "\(copyKeyPrefix).\(kind == .tell ? "body" : "point")" }
    var phoneDetailKey: String { hasPhoneDetail ? "\(copyKeyPrefix).phoneBody" : detailKey }

    /// A long press on the touch widget toggles precise search and the mode outlasts the
    /// drag, so a step that teaches moving the playhead starts from normal search: otherwise
    /// the hold the slow-search step asks for would turn precise search off.
    var startsInNormalSearchMode: Bool {
        switch requirement?.gesture {
        case .scrub, .slowSearch, .fastShuttle: return true
        default: return false
        }
    }

    /// Done only when the editor really changed, and by the asked gesture when there is
    /// one: moving the playhead some other way does not pass the slow-search step.
    func isComplete(
        from start: HelpPracticeObservation,
        to now: HelpPracticeObservation,
        lastGesture: HelpPracticeResult.Kind?
    ) -> Bool {
        requirement?.isSatisfied(from: start, to: now, lastGesture: lastGesture) ?? false
    }

    static func tell(
        _ id: String,
        chapter: HelpTourChapter,
        anchors: HelpTourAnchors,
        availability: HelpTourAvailability = .everywhere,
        prefersLeadingCard: Bool = false,
        hasPhoneDetail: Bool = false
    ) -> HelpTourStep {
        HelpTourStep(
            id: id, chapter: chapter, kind: .tell, copyKeyPrefix: "help.tutorial.core.\(id)",
            anchors: anchors, previewSpecID: nil, requirement: nil, availability: availability, setup: nil,
            prefersLeadingCard: prefersLeadingCard, hasPhoneDetail: hasPhoneDetail
        )
    }

    static func press(
        _ id: String,
        chapter: HelpTourChapter,
        action: String,
        setup: HelpTourSetup? = nil
    ) -> HelpTourStep {
        HelpTourStep(
            id: id, chapter: chapter, kind: .do, copyKeyPrefix: "help.practice.\(id)",
            anchors: .none, previewSpecID: nil,
            requirement: HelpTourRequirement(gesture: nil, result: .shortcutUsed(action)),
            availability: .everywhere, setup: setup, shortcutActionID: action
        )
    }

    static func `do`(
        _ id: String,
        chapter: HelpTourChapter,
        anchors: HelpTourAnchors,
        preview: String?,
        gesture: HelpPracticeResult.Kind? = nil,
        result: HelpTourCondition,
        availability: HelpTourAvailability = .everywhere,
        setup: HelpTourSetup? = nil
    ) -> HelpTourStep {
        HelpTourStep(
            id: id, chapter: chapter, kind: .do, copyKeyPrefix: "help.practice.\(id)",
            anchors: anchors, previewSpecID: preview,
            requirement: HelpTourRequirement(gesture: gesture, result: result),
            availability: availability, setup: setup
        )
    }
}

/// The editor regions a step points at. The spotlight covers their union; `.none` is a
/// centered card, said outright so a forgotten anchor list cannot pass as one.
nonisolated enum HelpTourAnchors: Equatable, Sendable, ExpressibleByArrayLiteral {
    case none
    case regions([HelpCoreTutorialAnchor])

    init(arrayLiteral elements: HelpCoreTutorialAnchor...) {
        self = .regions(elements)
    }

    var regions: [HelpCoreTutorialAnchor] {
        switch self {
        case .none: []
        case .regions(let regions): regions
        }
    }
}

/// What a `do` step waits for: the touch widget's recognised gesture, when the step is
/// a gesture, and a real change between the start and the current observation.
nonisolated struct HelpTourRequirement: Sendable {
    let gesture: HelpPracticeResult.Kind?
    let result: HelpTourCondition

    func isSatisfied(
        from start: HelpPracticeObservation,
        to now: HelpPracticeObservation,
        lastGesture: HelpPracticeResult.Kind?
    ) -> Bool {
        if let gesture, lastGesture != gesture { return false }
        return result.holds(start, now)
    }
}

/// A named test over the start and current observations. Named so a failing step says
/// which result it waited for; combined with `either`/`both`/`all` for steps with two exits.
nonisolated struct HelpTourCondition: Sendable {
    let name: String
    let holds: @Sendable (_ start: HelpPracticeObservation, _ now: HelpPracticeObservation) -> Bool

    static let playheadMoved = HelpTourCondition(name: "playheadMoved") { $0.playheadFrame != $1.playheadFrame }
    /// Special `<<`/`>>` moved to the previous or next subtitle during the step.
    static let subtitleStepped = HelpTourCondition(name: "subtitleStepped") {
        $1.subtitleStepCount > $0.subtitleStepCount
    }
    static let zoomChanged = HelpTourCondition(name: "zoomChanged") { $0.zoomScale != $1.zoomScale }
    static let zoomIncreased = HelpTourCondition(name: "zoomIncreased") { $1.zoomScale > $0.zoomScale }
    static let zoomDecreased = HelpTourCondition(name: "zoomDecreased") { $1.zoomScale < $0.zoomScale }
    static let zoomReachedFit = HelpTourCondition(name: "zoomReachedFit") {
        $0.zoomScale != $1.zoomScale && $1.zoomScale == TimelineZoomState.fitScale
    }
    static let zoomNotAtFit = HelpTourCondition(name: "zoomNotAtFit") { $1.zoomScale != TimelineZoomState.fitScale }
    static let subtitleAdded = HelpTourCondition(name: "subtitleAdded") { $1.subtitleCount > $0.subtitleCount }
    static let subtitleRemoved = HelpTourCondition(name: "subtitleRemoved") { $1.subtitleCount < $0.subtitleCount }
    static let subtitleCountSame = HelpTourCondition(name: "subtitleCountSame") { $1.subtitleCount == $0.subtitleCount }
    static let subtitleContentChanged = HelpTourCondition(name: "subtitleContentChanged") {
        $0.subtitleContentSignature != $1.subtitleContentSignature
    }
    static let clipAdded = HelpTourCondition(name: "clipAdded") { $1.clipCount > $0.clipCount }
    static let visibleClipRemoved = HelpTourCondition(name: "visibleClipRemoved") {
        $1.visibleClipCount < $0.visibleClipCount
    }
    static let clipOrderChanged = HelpTourCondition(name: "clipOrderChanged") {
        $0.clipOrder != $1.clipOrder && Set($0.clipOrder) == Set($1.clipOrder)
    }
    static let transitionAdded = HelpTourCondition(name: "transitionAdded") { $1.transitionCount > $0.transitionCount }
    static let undoDepthFell = HelpTourCondition(name: "undoDepthFell") { $1.undoDepth < $0.undoDepth }
    static let redoDepthFell = HelpTourCondition(name: "redoDepthFell") { $1.redoDepth < $0.redoDepth }
    static let subtitleBoundariesChanged = HelpTourCondition(name: "subtitleBoundariesChanged") {
        $0.subtitleBoundaries != $1.subtitleBoundaries
    }
    static let searchModeChanged = HelpTourCondition(name: "searchModeChanged") { $0.searchMode != $1.searchMode }
    static let sliceTargetChanged = HelpTourCondition(name: "sliceTargetChanged") { $0.sliceTarget != $1.sliceTarget }
    static let eraserTargetChanged = HelpTourCondition(name: "eraserTargetChanged") { $0.eraserTarget != $1.eraserTarget }
    /// The keyboard came up during the step.
    static let keyboardAppeared = HelpTourCondition(name: "keyboardAppeared") {
        $1.isKeyboardVisible && !$0.isKeyboardVisible
    }
    /// The keyboard is up now, however it got there.
    static let keyboardVisible = HelpTourCondition(name: "keyboardVisible") { $1.isKeyboardVisible }
    static let subtitleSelectionChanged = HelpTourCondition(name: "subtitleSelectionChanged") {
        $0.selectedSubtitleID != $1.selectedSubtitleID && !$1.selectedSubtitleID.isEmpty
    }
    static let playbackToggled = HelpTourCondition(name: "playbackToggled") { $0.isPlaying != $1.isPlaying }
    static let loopPlaybackToggled = HelpTourCondition(name: "loopPlaybackToggled") {
        $0.isLoopPlaybackActive != $1.isLoopPlaybackActive
    }
    static let markerAdded = HelpTourCondition(name: "markerAdded") { $1.markerCount > $0.markerCount }
    static let controlColumnMoved = HelpTourCondition(name: "controlColumnMoved") {
        $0.controlColumnSide != $1.controlColumnSide
    }
    /// The `<<`+`>>` chord entered move mode during the step.
    static let subtitleMoveModeUsed = HelpTourCondition(name: "subtitleMoveModeUsed") {
        $1.subtitleMoveModeActivationCount > $0.subtitleMoveModeActivationCount
    }
    static let softwareKeyboardToolbarUsed = HelpTourCondition(name: "softwareKeyboardToolbarUsed") {
        $1.softwareKeyboardToolbarActionCount > $0.softwareKeyboardToolbarActionCount
    }
    /// The selection popup went away after being up at the start.
    /// No touch-widget gesture began during the step: the action came from a button or
    /// the timeline itself.
    static let notViaTouchWidget = HelpTourCondition(name: "notViaTouchWidget") {
        $0.trackpadGestureCount == $1.trackpadGestureCount
    }
    /// No slice or erase command ran during the step.
    static let noEdit = HelpTourCondition(name: "noEdit") { $0.editCount == $1.editCount }

    /// The touch widget resolved `gesture` to the canonical playhead during the step; the
    /// names are the ones `TimelineTrackpadView.logTrackpadGestureRoute` records.
    static func touchWidgetRoute(_ gesture: String) -> HelpTourCondition {
        HelpTourCondition(name: "touchWidgetRoute(\(gesture))") {
            $1.trackpadGestureCount > $0.trackpadGestureCount
                && $1.lastTrackpadGesture == gesture
                && $1.lastTrackpadRoute == "canonical_playhead"
        }
    }

    /// A slice or erase ran during the step from exactly this source.
    static func editSource(_ source: String) -> HelpTourCondition {
        HelpTourCondition(name: "editSource(\(source))") {
            $1.editCount > $0.editCount && $1.lastEditSource == source
        }
    }

    /// The editor ran the hardware-keyboard shortcut for `actionID` during the step.
    static func shortcutUsed(_ actionID: String) -> HelpTourCondition {
        HelpTourCondition(name: "shortcutUsed(\(actionID))") {
            $1.shortcutCount > $0.shortcutCount && $1.lastShortcutActionID == actionID
        }
    }

    static func editSourcePrefix(_ prefix: String) -> HelpTourCondition {
        HelpTourCondition(name: "editSourcePrefix(\(prefix))") {
            $1.editCount > $0.editCount && $1.lastEditSource.hasPrefix(prefix)
        }
    }

    /// The selection popup was requested during the step from this control.
    static func selectionActionOpened(_ source: String) -> HelpTourCondition {
        HelpTourCondition(name: "selectionActionOpened(\(source))") {
            $1.selectionActionCount > $0.selectionActionCount && $1.lastSelectionActionSource == source
        }
    }

    static func either(_ a: HelpTourCondition, _ b: HelpTourCondition) -> HelpTourCondition {
        HelpTourCondition(name: "\(a.name)|\(b.name)") { a.holds($0, $1) || b.holds($0, $1) }
    }

    static func both(_ a: HelpTourCondition, _ b: HelpTourCondition) -> HelpTourCondition {
        HelpTourCondition(name: "\(a.name)&\(b.name)") { a.holds($0, $1) && b.holds($0, $1) }
    }

    static func all(_ conditions: HelpTourCondition...) -> HelpTourCondition {
        HelpTourCondition(name: conditions.map(\.name).joined(separator: "&")) { start, now in
            conditions.allSatisfy { $0.holds(start, now) }
        }
    }
}

/// Where a step applies. The overlay filters on it through `HelpTourCatalog.available`.
nonisolated struct HelpTourAvailability: Equatable, Sendable {
    var pad = true
    var phone = true
    /// The step teaches the software keyboard's tools and means nothing with a hardware one.
    var needsSoftwareKeyboard = false

    static let everywhere = HelpTourAvailability()
    static let softwareKeyboard = HelpTourAvailability(needsSoftwareKeyboard: true)
}

/// A named precondition on the current observation: what the reader must already have on
/// screen (a selected subtitle, say) before a step's start observation is taken.
nonisolated struct HelpTourSetup: Sendable {
    let name: String
    let holds: @Sendable (_ now: HelpPracticeObservation) -> Bool

    static let subtitleSelected = HelpTourSetup(name: "subtitleSelected") { !$0.selectedSubtitleID.isEmpty }
    static let twoClips = HelpTourSetup(name: "twoClips") { $0.clipOrder.count >= 2 }
}
