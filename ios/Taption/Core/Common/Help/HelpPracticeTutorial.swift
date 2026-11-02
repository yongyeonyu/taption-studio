import CoreGraphics
import Foundation

/// The hands-on tutorial: the sample opens in the real editor and each step waits for
/// the reader to really do the action. Copy is `help.practice.<step>.what/point`.
nonisolated enum HelpPracticeStep: String, CaseIterable, Identifiable, Sendable {
    case scrub, slowSearch, fastSearch, pinch
    case sliceSubtitle, sliceClip, undo, redo, alignBoundary, handleSlice
    case searchMode, scissorsTarget, scissorsCut, eraser
    case pencil, keyboardScrub

    var id: String { rawValue }
    var whatKey: String { "help.practice.\(rawValue).what" }
    var pointKey: String { "help.practice.\(rawValue).point" }

    /// The editor regions this step points at.
    var anchors: [HelpCoreTutorialAnchor] {
        switch self {
        case .scrub, .slowSearch, .fastSearch, .pinch, .keyboardScrub, .undo, .redo, .alignBoundary:
            return [.clipTimeline, .subtitleTrack]
        case .sliceSubtitle: return [.subtitleTrack]
        case .sliceClip: return [.clipTimeline]
        case .handleSlice: return [.clipTimeline, .subtitleTrack]
        case .searchMode, .scissorsTarget, .scissorsCut, .eraser, .pencil:
            return [.playbackTransport]
        }
    }

    /// The gesture the touch widget must have recognised, when the step is a gesture.
    var expectedGesture: HelpPracticeResult.Kind? {
        switch self {
        case .scrub: return .scrub
        case .slowSearch: return .slowSearch
        case .fastSearch: return .fastShuttle
        case .pinch: return .pinch
        case .sliceSubtitle, .sliceClip: return .slice
        case .undo: return .twoFingerUndo
        case .redo: return .threeFingerRedo
        case .alignBoundary: return .twoFingerAlign
        case .keyboardScrub: return .scrub
        case .handleSlice, .searchMode, .scissorsTarget, .scissorsCut, .eraser, .pencil: return nil
        }
    }

    /// Done only when the editor really changed, and by the asked gesture when there is one:
    /// moving the playhead some other way does not pass the slow-search step.
    func isComplete(
        from start: HelpPracticeObservation,
        to now: HelpPracticeObservation,
        lastGesture: HelpPracticeResult.Kind?
    ) -> Bool {
        if let expectedGesture, lastGesture != expectedGesture { return false }
        switch self {
        case .scrub, .slowSearch, .fastSearch:
            return now.playheadFrame != start.playheadFrame
        case .pinch:
            return now.zoomScale != start.zoomScale
        case .sliceSubtitle, .handleSlice:
            return now.subtitleCount > start.subtitleCount
        case .sliceClip:
            return now.clipCount > start.clipCount
        case .undo:
            return now.undoDepth < start.undoDepth
        case .redo:
            return now.redoDepth < start.redoDepth
        case .alignBoundary:
            return now.subtitleBoundaries != start.subtitleBoundaries
        case .searchMode:
            return now.searchMode != start.searchMode
        case .scissorsTarget:
            return now.sliceTarget != start.sliceTarget
        case .scissorsCut:
            return now.subtitleCount > start.subtitleCount || now.clipCount > start.clipCount
        case .eraser:
            return now.subtitleCount < start.subtitleCount || now.visibleClipCount < start.visibleClipCount
        case .pencil:
            return now.isKeyboardVisible && !start.isKeyboardVisible
        case .keyboardScrub:
            return now.isKeyboardVisible && now.playheadFrame != start.playheadFrame
        }
    }
}

/// What the tutorial reads from the editor. A value, so a step's check is a pure test.
nonisolated struct HelpPracticeObservation: Equatable, Sendable {
    var playheadFrame = 0
    var zoomScale = 1.0
    var subtitleCount = 0
    var subtitleBoundaries: [Int] = []
    var clipCount = 0
    var visibleClipCount = 0
    var undoDepth = 0
    var redoDepth = 0
    var searchMode = ""
    var sliceTarget = ""
    var isKeyboardVisible = false
}
