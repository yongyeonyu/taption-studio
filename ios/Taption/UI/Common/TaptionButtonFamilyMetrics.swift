import CoreGraphics
import SwiftUI
import TaptionThemeKit

/// Owner (build 38): "버튼 부분 확인해서 유아이가 이상한건 수정하고 높이랑
/// 글자크기 같은거 비슷한 것 끼리는 스타일 통일."
///
/// One policy table for every app-owned action control, so two buttons doing
/// the same KIND of job cannot drift apart in visible height, type size,
/// padding or corner radius. Families are behavioral rather than per-view: the
/// same family is reachable from a card popup, a contextual touch popup and a
/// popup list, and before this table each of those had invented its own
/// 30/32/34/36/44pt height for the identical role.
///
/// This extends the Studio Soft system rather than forking it: every value
/// resolves from the matching `TaptionThemeKit` component token, while the
/// existing app metrics remain compatibility adapters for current call sites.
///
/// Deliberately NOT part of this table:
///
/// * semantic color (destructive red, premium gold, theme accents) — it stays
///   with the call site, which is the only place that knows the meaning;
/// * the primary/secondary emphasis split — that is carried by two families,
///   not by one family with per-view exceptions;
/// * timeline/trackpad interaction hit contracts (52/72pt handles, the
///   silence-add 28pt slot). Those are interaction geometry owned by their own
///   policies, not button style.
nonisolated enum TaptionButtonFamily: String, CaseIterable, Sendable {
    /// The confirming action of a modal card popup (Repair, Transcode, Apply,
    /// Save). Highest emphasis: filled accent, widest horizontal padding.
    case popupPrimary

    /// The dismissing or alternate action of that same card (Cancel, Later).
    /// Same box as `popupPrimary`, one step less horizontal padding, outlined
    /// instead of filled.
    case popupSecondary

    /// A contextual touch-widget popup action — subtitle split/merge, playhead
    /// slice, frame jump, marker memo. These stay visually compact because the
    /// editor behind them remains interactive, so the family buys its 44pt
    /// finger target with symmetric outer padding instead of a taller box.
    case touchWidgetAction

    /// A full-width command row inside a popup list: project menu rows, the
    /// Auto Caption popup commands, the playhead-knob action rows.
    case listRowAction

    /// One bottom-menu text item. Its visible box is deliberately shorter than
    /// 44pt because the iPad footer band is only 44pt tall; the finger target
    /// is grown to the full band without moving the label.
    case menuBarItem

    /// A compact stepper/chevron that sits beside a numeric readout.
    case compactStep

    var metrics: TaptionButtonFamilyMetrics {
        let tokens = TaptionDesignTokens.components.button(packagedRole)
        return TaptionButtonFamilyMetrics(
            visibleHeight: CGFloat(tokens.visibleHeight),
            fontSize: CGFloat(tokens.fontSize),
            fontWeight: tokens.fontWeight.swiftUIWeight,
            horizontalPadding: CGFloat(tokens.horizontalPadding),
            cornerRadius: CGFloat(tokens.cornerRadius),
            minimumHitHeight: CGFloat(tokens.minimumHitHeight)
        )
    }

    private var packagedRole: TaptionButtonComponentRole {
        switch self {
        case .popupPrimary: .popupPrimary
        case .popupSecondary: .popupSecondary
        case .touchWidgetAction: .touchWidgetAction
        case .listRowAction: .listRowAction
        case .menuBarItem: .menuBarItem
        case .compactStep: .compactStep
        }
    }
}

private extension TaptionDesignFontWeight {
    var swiftUIWeight: Font.Weight {
        switch self {
        case .regular: .regular
        case .medium: .medium
        case .semibold: .semibold
        case .bold: .bold
        }
    }
}

nonisolated struct TaptionButtonFamilyMetrics: Equatable, Sendable {
    /// The drawn box: background, border and corner radius live here.
    let visibleHeight: CGFloat
    let fontSize: CGFloat
    let fontWeight: Font.Weight
    let horizontalPadding: CGFloat
    let cornerRadius: CGFloat
    private let resolvedMinimumHitHeight: CGFloat

    init(
        visibleHeight: CGFloat,
        fontSize: CGFloat,
        fontWeight: Font.Weight,
        horizontalPadding: CGFloat,
        cornerRadius: CGFloat,
        minimumHitHeight: CGFloat
    ) {
        self.visibleHeight = visibleHeight
        self.fontSize = fontSize
        self.fontWeight = fontWeight
        self.horizontalPadding = horizontalPadding
        self.cornerRadius = cornerRadius
        resolvedMinimumHitHeight = minimumHitHeight
    }

    /// Every family clears the 44pt finger target. A family whose VISIBLE box
    /// is smaller buys the difference outside its chrome, so a compact popup
    /// stays compact while still being reliably tappable.
    var minimumHitHeight: CGFloat {
        resolvedMinimumHitHeight
    }

    /// Symmetric outer padding that lifts `visibleHeight` to `minimumHitHeight`.
    /// Zero for the families that are already 44pt tall.
    var outerVerticalPadding: CGFloat {
        max(0, (minimumHitHeight - visibleHeight) / 2)
    }

    /// Minimum width for an icon-only member of the family, so a chevron and a
    /// short label never present different finger targets.
    var minimumHitWidth: CGFloat {
        resolvedMinimumHitHeight
    }

    func font() -> Font {
        .system(size: fontSize, weight: fontWeight)
    }
}

extension View {
    /// Applies one family's type, visible box and 44pt finger target.
    ///
    /// The caller keeps ownership of background, border and semantic color:
    /// this modifier deliberately sets no color at all, so a destructive or
    /// premium action can join a family without losing its meaning.
    func taptionButtonFamilyBox(
        _ family: TaptionButtonFamily,
        expandsWidth: Bool = false
    ) -> some View {
        let metrics = family.metrics
        return font(metrics.font())
            .padding(.horizontal, metrics.horizontalPadding)
            .frame(maxWidth: expandsWidth ? .infinity : nil)
            .frame(height: metrics.visibleHeight)
    }

    /// Grows the finger target to 44pt around an already-drawn compact box.
    /// Applied OUTSIDE the chrome, so the visible control is untouched.
    func taptionButtonFamilyHitTarget(_ family: TaptionButtonFamily) -> some View {
        padding(.vertical, family.metrics.outerVerticalPadding)
            .contentShape(Rectangle())
    }

    /// Same 44pt finger target, but layout-neutral: the extra region is added
    /// for hit testing and then removed again from the layout, so a control
    /// that has to keep its exact reported size (the bottom-menu band is only
    /// 44pt tall) becomes tappable without moving a pixel.
    /// `visibleHeight` overrides the family's own box for a call site that is
    /// already sized by its container (the bottom menu bar hands its items the
    /// band height, which differs between iPad and iPhone).
    func taptionButtonFamilyLayoutNeutralHitTarget(
        _ family: TaptionButtonFamily,
        visibleHeight: CGFloat? = nil,
        horizontalInset: CGFloat = 0
    ) -> some View {
        let metrics = family.metrics
        let height = visibleHeight ?? metrics.visibleHeight
        let verticalInset = max(0, (metrics.minimumHitHeight - height) / 2)
        let resolvedHorizontalInset = max(0, horizontalInset)
        return padding(.horizontal, resolvedHorizontalInset)
            .padding(.vertical, verticalInset)
            .contentShape(Rectangle())
            .padding(.horizontal, -resolvedHorizontalInset)
            .padding(.vertical, -verticalInset)
    }
}
