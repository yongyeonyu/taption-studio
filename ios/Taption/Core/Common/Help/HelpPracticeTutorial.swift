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
