import Foundation

/// Every step of the feature tour and the hands-on tutorial, as data. A step is one
/// entry here plus its two copy entries in `Language/screens/help_tutorial_core.json`;
/// a step that needs a new editor signal also adds one `HelpPracticeObservation` field
/// and a condition reading it. Nothing here touches UI: the overlays read the lists.
nonisolated enum HelpTourCatalog {
    /// The tell-only feature tour, in the order the overlay walks it.
    static let coreTour: [HelpTourStep] = [
        .tell("welcome", chapter: .start, anchors: .none),
        .tell("playback", chapter: .tools, anchors: [.playbackTransport]),
        .tell("specialColumn", chapter: .tools, anchors: [.specialColumn]),
        .tell("zoomButtons", chapter: .zoom, anchors: [.zoomIn, .zoomOut]),
        .tell("zoomWindow", chapter: .zoom, anchors: [.zoomWindow, .zoomFit]),
        .tell("specialSkip", chapter: .navigation, anchors: [.specialPrevious, .specialNext]),
        .tell("specialPlayRepeat", chapter: .tools, anchors: [.specialPlayback, .specialRepeat]),
        .tell("specialMarkerSpeaker", chapter: .tools, anchors: [.specialMarkerMemo, .specialSpeakerExpression]),
        .tell("specialClipEdit", chapter: .timeline, anchors: [.specialClipReorder, .specialClipTransition]),
        .tell("specialHistory", chapter: .history, anchors: [.specialUndo, .specialRedo]),
        .tell("clip", chapter: .timeline, anchors: [.clipTimeline]),
        .tell("subtitleSegment", chapter: .timeline, anchors: [.subtitleTrack]),
        .tell("subtitleText", chapter: .timeline, anchors: [.subtitleTrack]),
        .tell("subtitleTiming", chapter: .timeline, anchors: [.subtitleTrack]),
        .tell("splitMerge", chapter: .cutting, anchors: [.clipTimeline]),
        .tell("generate", chapter: .tools, anchors: [.bottomMenu]),
        .tell("done", chapter: .finish, anchors: .none),
    ]

    /// The hands-on tutorial over the real editor, in order. A gesture step passes only
    /// when the touch widget recognised that gesture and the editor really changed.
    static let practice: [HelpTourStep] = [
        .do("scrub", chapter: .navigation, anchors: [.clipTimeline, .subtitleTrack],
            preview: "help-touch-widget-slide-1", gesture: .scrub, result: .playheadMoved),
        .do("slowSearch", chapter: .navigation, anchors: [.clipTimeline, .subtitleTrack],
            preview: "help-touch-widget-slide-2", gesture: .slowSearch, result: .playheadMoved),
        .do("fastSearch", chapter: .navigation, anchors: [.clipTimeline, .subtitleTrack],
            preview: "help-touch-widget-slide-3", gesture: .fastShuttle, result: .playheadMoved),
        .do("pinch", chapter: .zoom, anchors: [.clipTimeline, .subtitleTrack],
            preview: "help-touch-widget-slide-4", gesture: .pinch, result: .zoomChanged),
        .do("sliceSubtitle", chapter: .cutting, anchors: [.subtitleTrack],
            preview: "help-touch-widget-slide-11", gesture: .slice, result: .subtitleAdded),
        .do("sliceClip", chapter: .cutting, anchors: [.clipTimeline],
            preview: "help-touch-widget-slide-12", gesture: .slice, result: .clipAdded),
        .do("undo", chapter: .history, anchors: [.clipTimeline, .subtitleTrack],
            preview: "help-touch-widget-slide-13", gesture: .twoFingerUndo, result: .undoDepthFell),
        .do("redo", chapter: .history, anchors: [.clipTimeline, .subtitleTrack],
            preview: "help-touch-widget-slide-14", gesture: .threeFingerRedo, result: .redoDepthFell),
        .do("alignBoundary", chapter: .history, anchors: [.clipTimeline, .subtitleTrack],
            preview: "help-touch-widget-slide-5", gesture: .twoFingerAlign, result: .subtitleBoundariesChanged),
        .do("handleSlice", chapter: .cutting, anchors: [.clipTimeline, .subtitleTrack],
            preview: HelpGestureSpecCatalog.handleDragID, result: .subtitleAdded),
        .do("searchMode", chapter: .tools, anchors: [.playbackTransport],
            preview: "help-touch-widget-slide-17", result: .searchModeChanged),
        .do("scissorsTarget", chapter: .cutting, anchors: [.playbackTransport],
            preview: "help-touch-widget-slide-18", result: .sliceTargetChanged),
        .do("scissorsCut", chapter: .cutting, anchors: [.playbackTransport],
            preview: "help-touch-widget-slide-24", result: .either(.subtitleAdded, .clipAdded)),
        .do("eraser", chapter: .cutting, anchors: [.playbackTransport],
            preview: "help-touch-widget-slide-26", result: .either(.subtitleRemoved, .visibleClipRemoved)),
        .do("pencil", chapter: .keyboard, anchors: [.playbackTransport],
            preview: "help-touch-widget-slide-30", result: .keyboardAppeared, availability: .softwareKeyboard),
        .do("keyboardScrub", chapter: .keyboard, anchors: [.clipTimeline, .subtitleTrack],
            preview: "help-touch-widget-slide-7", gesture: .scrub,
            result: .both(.keyboardVisible, .playheadMoved), availability: .softwareKeyboard),
    ]

    static var all: [HelpTourStep] { coreTour + practice }

    static func step(_ id: String) -> HelpTourStep? {
        all.first { $0.id == id }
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
    case selection
    case keyboard
    /// Direct manipulation of clips and subtitles on the timeline.
    case timeline
    case finish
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

    /// The bold line: the tour's `.title`, the hands-on tutorial's `.what`.
    var headlineKey: String { "\(copyKeyPrefix).\(kind == .tell ? "title" : "what")" }
    /// The explanation: the tour's `.body`, the hands-on tutorial's `.point`.
    var detailKey: String { "\(copyKeyPrefix).\(kind == .tell ? "body" : "point")" }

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
        availability: HelpTourAvailability = .everywhere
    ) -> HelpTourStep {
        HelpTourStep(
            id: id, chapter: chapter, kind: .tell, copyKeyPrefix: "help.tutorial.core.\(id)",
            anchors: anchors, previewSpecID: nil, requirement: nil, availability: availability, setup: nil
        )
    }

    static func `do`(
        _ id: String,
        chapter: HelpTourChapter,
        anchors: HelpTourAnchors,
        preview: String,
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
/// which result it waited for; combined with `either`/`both` for steps with two exits.
nonisolated struct HelpTourCondition: Sendable {
    let name: String
    let holds: @Sendable (_ start: HelpPracticeObservation, _ now: HelpPracticeObservation) -> Bool

    static let playheadMoved = HelpTourCondition(name: "playheadMoved") { $0.playheadFrame != $1.playheadFrame }
    static let zoomChanged = HelpTourCondition(name: "zoomChanged") { $0.zoomScale != $1.zoomScale }
    static let subtitleAdded = HelpTourCondition(name: "subtitleAdded") { $1.subtitleCount > $0.subtitleCount }
    static let subtitleRemoved = HelpTourCondition(name: "subtitleRemoved") { $1.subtitleCount < $0.subtitleCount }
    static let clipAdded = HelpTourCondition(name: "clipAdded") { $1.clipCount > $0.clipCount }
    static let visibleClipRemoved = HelpTourCondition(name: "visibleClipRemoved") {
        $1.visibleClipCount < $0.visibleClipCount
    }
    static let undoDepthFell = HelpTourCondition(name: "undoDepthFell") { $1.undoDepth < $0.undoDepth }
    static let redoDepthFell = HelpTourCondition(name: "redoDepthFell") { $1.redoDepth < $0.redoDepth }
    static let subtitleBoundariesChanged = HelpTourCondition(name: "subtitleBoundariesChanged") {
        $0.subtitleBoundaries != $1.subtitleBoundaries
    }
    static let searchModeChanged = HelpTourCondition(name: "searchModeChanged") { $0.searchMode != $1.searchMode }
    static let sliceTargetChanged = HelpTourCondition(name: "sliceTargetChanged") { $0.sliceTarget != $1.sliceTarget }
    /// The keyboard came up during the step.
    static let keyboardAppeared = HelpTourCondition(name: "keyboardAppeared") {
        $1.isKeyboardVisible && !$0.isKeyboardVisible
    }
    /// The keyboard is up now, however it got there.
    static let keyboardVisible = HelpTourCondition(name: "keyboardVisible") { $1.isKeyboardVisible }

    static func either(_ a: HelpTourCondition, _ b: HelpTourCondition) -> HelpTourCondition {
        HelpTourCondition(name: "\(a.name)|\(b.name)") { a.holds($0, $1) || b.holds($0, $1) }
    }

    static func both(_ a: HelpTourCondition, _ b: HelpTourCondition) -> HelpTourCondition {
        HelpTourCondition(name: "\(a.name)&\(b.name)") { a.holds($0, $1) && b.holds($0, $1) }
    }
}

/// Where a step applies. The overlays do not filter on it yet; the hardware-keyboard
/// skip and phone-only steps read it later.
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
}
