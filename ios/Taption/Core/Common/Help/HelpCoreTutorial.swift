import CoreGraphics
import Foundation

/// The core editing tour shown on first install or after an update, and replayed
/// from Help's Get started tab. Copy lives in the localization catalog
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

/// Where the tour's card goes for one step. Pure, so a phone-sized layout is
/// checked without running the tour. All frames share the overlay's space.
nonisolated struct HelpCoreTutorialCardLayout: Equatable, Sendable {
    nonisolated enum Side: Equatable, Sendable {
        case center, above, below, leading, trailing
    }

    let side: Side
    let frame: CGRect

    /// The narrowest card that still reads; a side placement may shrink to this.
    static let minimumSideWidth: CGFloat = 220

    /// Prefers the side of the target with more room, then the other, then beside
    /// it. When nothing clears the target, the placement covering the least of it wins.
    static func place(
        target: CGRect?,
        cardSize: CGSize,
        in container: CGSize,
        margin: CGFloat,
        gap: CGFloat
    ) -> HelpCoreTutorialCardLayout {
        let centeredX = (container.width - cardSize.width) / 2
        guard let target else {
            return HelpCoreTutorialCardLayout(
                side: .center,
                frame: CGRect(
                    x: centeredX,
                    y: (container.height - cardSize.height) / 2,
                    width: cardSize.width,
                    height: cardSize.height
                )
            )
        }
        let maximumY = max(margin, container.height - cardSize.height - margin)
        let clampY = { (y: CGFloat) in min(max(y, margin), maximumY) }

        func sized(_ side: Side, _ x: CGFloat, _ y: CGFloat, _ width: CGFloat) -> HelpCoreTutorialCardLayout {
            HelpCoreTutorialCardLayout(
                side: side,
                frame: CGRect(x: x, y: clampY(y), width: width, height: cardSize.height)
            )
        }
        let above = sized(.above, centeredX, target.minY - gap - cardSize.height, cardSize.width)
        let below = sized(.below, centeredX, target.maxY + gap, cardSize.width)
        let vertical = target.midY > container.height / 2 ? [above, below] : [below, above]

        var candidates = vertical
        let leadingWidth = min(cardSize.width, target.minX - gap - margin)
        if leadingWidth >= minimumSideWidth {
            candidates.append(sized(
                .leading,
                target.minX - gap - leadingWidth,
                target.midY - cardSize.height / 2,
                leadingWidth
            ))
        }
        let trailingWidth = min(cardSize.width, container.width - target.maxX - gap - margin)
        if trailingWidth >= minimumSideWidth {
            candidates.append(sized(
                .trailing,
                target.maxX + gap,
                target.midY - cardSize.height / 2,
                trailingWidth
            ))
        }

        if let clear = candidates.first(where: { $0.overlapArea(with: target) == 0 }) {
            return clear
        }
        return candidates.min { $0.overlapArea(with: target) < $1.overlapArea(with: target) } ?? vertical[0]
    }

    func overlapArea(with target: CGRect) -> CGFloat {
        let overlap = frame.intersection(target)
        return overlap.isNull ? 0 : overlap.width * overlap.height
    }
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
