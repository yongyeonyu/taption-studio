import CoreGraphics
import Foundation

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
    /// The touch widget's gesture surface, where the hands-on tutorial's finger steps happen.
    case touchWidget
    /// The example project's row in Home's recent projects.
    case recentExample
    case openProject
    /// The bottom menu's automatic captioning button.
    case autoCaption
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
    /// `prefersLeading` tries the left of the target first, so the connector enters at
    /// its left centre; a screen with no room there falls back to the same order.
    static func place(
        target: CGRect?,
        cardSize: CGSize,
        in container: CGSize,
        margin: CGFloat,
        gap: CGFloat,
        prefersLeading: Bool = false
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
            let leading = sized(
                .leading,
                target.minX - gap - leadingWidth,
                target.midY - cardSize.height / 2,
                leadingWidth
            )
            if prefersLeading, leading.overlapArea(with: target) == 0 {
                return leading
            }
            candidates.append(leading)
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

/// Where the hands-on tutorial's card sits. Centred on the screen (owner 2026-11-06:
/// the top band read as too high). When the centred card would cover the spotlight it
/// moves just above the target, then just below, and only then to the top band, because
/// the fingers need the highlighted control.
nonisolated enum HelpPracticeCardPlacement {
    static let targetGap: CGFloat = 32

    static func layout(
        container: CGSize,
        cardSize: CGSize,
        topInset: CGFloat,
        spotlight: CGRect?
    ) -> HelpCoreTutorialCardLayout {
        let x = (container.width - cardSize.width) / 2
        let top = CGRect(x: x, y: max(topInset, 56), width: cardSize.width, height: cardSize.height)
        let centered = CGRect(
            x: x,
            y: max(top.minY, (container.height - cardSize.height) / 2),
            width: cardSize.width,
            height: cardSize.height
        )
        guard let spotlight, !spotlight.isEmpty else {
            return HelpCoreTutorialCardLayout(side: .center, frame: centered)
        }
        guard centered.intersects(spotlight) else {
            return HelpCoreTutorialCardLayout(side: spotlight.midY < centered.midY ? .below : .above, frame: centered)
        }
        let above = centered.offsetBy(dx: 0, dy: spotlight.minY - targetGap - centered.maxY)
        if above.minY >= top.minY {
            return HelpCoreTutorialCardLayout(side: .above, frame: above)
        }
        let below = centered.offsetBy(dx: 0, dy: spotlight.maxY + targetGap - centered.minY)
        if below.maxY <= container.height - 16 {
            return HelpCoreTutorialCardLayout(side: .below, frame: below)
        }
        return HelpCoreTutorialCardLayout(side: spotlight.midY < top.midY ? .below : .above, frame: top)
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
