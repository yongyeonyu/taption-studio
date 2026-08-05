import CoreGraphics
import Foundation

/// Owner 2026-08-05: "메뉴 하단 음성을 누르면 팝업이 나오는데 '?' 도움말 버튼보다
/// 앞에 나오게 해줘. 지금 '?' 버튼이 가림."
///
/// The touch widget stacks three things in the same corner region: the trackpad
/// surface, the context-help "?" badge and the popups that rise out of the
/// bottom menu. The badge is attached with `.overlay`, and a SwiftUI overlay
/// paints above the view it modifies no matter what `zIndex` that view's own
/// children carry — so a popup mounted INSIDE the trackpad stack can never come
/// out in front of the badge. The fix is structural (mount the popup as a later
/// overlay); this enum records the resulting contract so it stays provable.
///
/// The badge is deliberately NOT lowered: with no popup on screen it must stay
/// fully visible and tappable, which is why the ordering is expressed as "the
/// popup layer is above" rather than "the badge is below".
nonisolated enum EditorTouchWidgetPopupZOrder {
    /// The trackpad's own drawing surface.
    static let trackpadSurface: Double = 0

    /// The context-help "?" badge, layered over the trackpad surface.
    static let contextHelpBadge: Double = 10

    /// Any bottom-menu popup that rises into the touch-widget region — the
    /// voice panel is the one the owner reported, and every sibling shares the
    /// same lane so one report cannot be fixed while the others regress.
    static let voicePanel: Double = 20

    /// True when `popup` paints in front of the help badge.
    static func popupIsInFrontOfContextHelpBadge(_ popup: Double) -> Bool {
        popup > contextHelpBadge
    }

    /// The badge still sits above the bare trackpad, so it keeps its own
    /// visibility and hit target while no popup is presented.
    static var contextHelpBadgeRemainsAboveTrackpad: Bool {
        contextHelpBadge > trackpadSurface
    }
}
