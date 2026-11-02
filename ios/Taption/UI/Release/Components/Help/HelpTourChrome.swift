import SwiftUI

/// The chrome the tour and the hands-on coach share over the editor: a scrim with
/// a rounded spotlight cutout and ring, and one connector from the card to the
/// target. Sizes come from `HelpTourChromeMetrics`, geometry from
/// `HelpConnectorGeometry`, colours from the editor palette. Nothing here
/// animates, so Reduce Motion needs no branch, and it takes no touch: the card
/// owns its buttons and the editor keeps everything else.
struct HelpTourChrome: View {
    /// The tour dims like a marker popup so the cutout reads; the coach stays light
    /// because the reader works in the editor under it.
    enum Dim {
        case tour
        case practice

        var opacity: Double {
            switch self {
            case .tour: TaptionDesignMetrics.markerPopupScrimOpacity
            case .practice: TaptionDesignMetrics.modalScrimOpacity
            }
        }
    }

    let target: CGRect?
    let card: CGRect
    let side: HelpCoreTutorialCardLayout.Side
    let size: CGSize
    let dim: Dim
    let palette: EditorChromePalette
    var metrics: HelpTourChromeMetrics = .standard

    private var spotlight: CGRect? {
        target.map { HelpConnectorGeometry.spotlight(around: $0, metrics: metrics) }
    }

    var body: some View {
        ZStack {
            scrim
            if let spotlight {
                RoundedRectangle(cornerRadius: metrics.spotlightCornerRadius, style: .continuous)
                    .path(in: spotlight)
                    .stroke(palette.accentPrimary, lineWidth: metrics.strokeWidth)
            }
            if let target,
               let geometry = HelpConnectorGeometry.connector(card: card, target: target, side: side, metrics: metrics) {
                HelpCalloutConnector(geometry: geometry, color: palette.accentPrimary, lineWidth: metrics.strokeWidth)
            }
        }
        .frame(width: size.width, height: size.height)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private var scrim: some View {
        Path { path in
            path.addRect(CGRect(origin: .zero, size: size))
            if let spotlight {
                path.addRoundedRect(
                    in: spotlight,
                    cornerSize: CGSize(width: metrics.spotlightCornerRadius, height: metrics.spotlightCornerRadius),
                    style: .continuous
                )
            }
        }
        .fill(Color.black.opacity(dim.opacity), style: FillStyle(eoFill: true))
    }
}

/// A solid shaft with round caps that stops at the base of a filled arrowhead.
struct HelpCalloutConnector: View {
    let geometry: HelpConnectorGeometry
    let color: Color
    let lineWidth: CGFloat

    var body: some View {
        ZStack {
            Path { path in
                path.move(to: geometry.tail)
                path.addCurve(to: geometry.shaftEnd, control1: geometry.control1, control2: geometry.control2)
            }
            .stroke(color, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round, lineJoin: .round))
            Path { path in
                path.move(to: geometry.tip)
                path.addLine(to: geometry.headLeft)
                path.addLine(to: geometry.headRight)
                path.closeSubpath()
            }
            .fill(color)
        }
    }
}
