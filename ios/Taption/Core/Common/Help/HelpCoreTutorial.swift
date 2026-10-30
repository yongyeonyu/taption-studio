import Foundation

/// The core editing tour shown on first install or after an update, and replayed
/// from Help's Getting Started tab. Copy lives in the localization catalog
/// (English source; Korean authored; other languages translated automatically).
nonisolated enum HelpCoreTutorialStep: String, CaseIterable, Identifiable, Sendable {
    case welcome
    case playback
    case specialColumn
    case zoomButtons
    case zoomWindow
    case specialSkip
    case specialPlayRepeat
    case specialMarkerSpeaker
    case specialClipEdit
    case specialHistory
    case clip
    case subtitleSegment
    case subtitleText
    case subtitleTiming
    case splitMerge
    case generate
    case done

    var id: String { rawValue }

    var titleKey: String { "help.tutorial.core.\(rawValue).title" }
    var bodyKey: String { "help.tutorial.core.\(rawValue).body" }

    /// The editor regions this step points at. The spotlight covers their union.
    /// Steps without one get a centered card.
    var anchors: [HelpCoreTutorialAnchor] {
        switch self {
        case .welcome, .done: []
        case .playback: [.playbackTransport]
        case .specialColumn: [.specialColumn]
        case .zoomButtons: [.zoomIn, .zoomOut]
        case .zoomWindow: [.zoomWindow, .zoomFit]
        case .specialSkip: [.specialPrevious, .specialNext]
        case .specialPlayRepeat: [.specialPlayback, .specialRepeat]
        case .specialMarkerSpeaker: [.specialMarkerMemo, .specialSpeakerExpression]
        case .specialClipEdit: [.specialClipReorder, .specialClipTransition]
        case .specialHistory: [.specialUndo, .specialRedo]
        case .clip, .splitMerge: [.clipTimeline]
        case .subtitleSegment, .subtitleText, .subtitleTiming: [.subtitleTrack]
        case .generate: [.bottomMenu]
        }
    }
}

/// Real editor regions a tour step can point at. The editor canvas publishes
/// their frames in its root coordinate space.
enum HelpCoreTutorialAnchor: Hashable, Sendable {
    case playbackTransport
    case clipTimeline
    case subtitleTrack
    case bottomMenu
    /// The whole right-hand special-button column.
    case specialColumn
    case zoomIn
    case zoomOut
    /// The `8s` button: shows the configured zoom window around the playhead.
    case zoomWindow
    /// The percentage button: fits the whole timeline to the view.
    case zoomFit
    case specialPrevious
    case specialNext
    case specialPlayback
    case specialRepeat
    case specialMarkerMemo
    case specialSpeakerExpression
    case specialClipReorder
    case specialClipTransition
    case specialUndo
    case specialRedo
}

/// Decides when the tour appears. It is shown once per app version: a fresh
/// install and an update both differ from the last version seen.
nonisolated enum HelpCoreTutorialStore {
    static let seenVersionKey = "help.coreTutorial.seenVersion"

    static func shouldAutoShow(
        currentVersion: String,
        defaults: UserDefaults = .standard
    ) -> Bool {
        defaults.string(forKey: seenVersionKey) != currentVersion
    }

    static func markSeen(
        currentVersion: String,
        defaults: UserDefaults = .standard
    ) {
        defaults.set(currentVersion, forKey: seenVersionKey)
    }
}
