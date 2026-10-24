import SwiftUI
import UIKit

// MARK: - Shared small pieces of the Help guide viewer

/// Wraps its children onto as many lines as needed. Used for key caps, change
/// chips, so large Dynamic Type never clips or truncates them.
struct HelpGuideFlowLayout: Layout {
    var spacing: CGFloat = 6
    var lineSpacing: CGFloat = 6

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let maxWidth = proposal.width ?? .infinity
        var x: CGFloat = 0
        var y: CGFloat = 0
        var lineHeight: CGFloat = 0
        var widest: CGFloat = 0
        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if x > 0, x + size.width > maxWidth {
                y += lineHeight + lineSpacing
                x = 0
                lineHeight = 0
            }
            x += size.width + spacing
            lineHeight = max(lineHeight, size.height)
            widest = max(widest, x - spacing)
        }
        return CGSize(width: widest, height: y + lineHeight)
    }

    func placeSubviews(
        in bounds: CGRect,
        proposal: ProposedViewSize,
        subviews: Subviews,
        cache: inout ()
    ) {
        var x = bounds.minX
        var y = bounds.minY
        var lineHeight: CGFloat = 0
        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if x > bounds.minX, x + size.width > bounds.maxX {
                y += lineHeight + lineSpacing
                x = bounds.minX
                lineHeight = 0
            }
            subview.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(size))
            x += size.width + spacing
            lineHeight = max(lineHeight, size.height)
        }
    }
}

/// A numbered callout badge. Decorative: the numbered legend below the image
/// carries the accessible text.
struct HelpGuideCalloutBadge: View {
    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings
    @ScaledMetric(relativeTo: .body) private var diameter: CGFloat = 26
    @ScaledMetric(relativeTo: .body) private var fontSize: CGFloat = 13
    let number: Int

    var body: some View {
        let palette = editorInterfaceSettings.palette
        Text(verbatim: "\(number)")
            .font(.system(size: fontSize, weight: .bold, design: .rounded))
            .foregroundStyle(palette.accentOnPrimary)
            .frame(width: diameter, height: diameter)
            .background(Circle().fill(palette.accentPrimary))
            .overlay(Circle().stroke(palette.accentOnPrimary.opacity(0.9), lineWidth: 1.5))
            .accessibilityHidden(true)
    }
}

/// One key cap, shaped like the Keyboard Shortcuts sheet's caps.
struct HelpGuideKeyCapView: View {
    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings
    @ScaledMetric(relativeTo: .body) private var fontSize = TaptionTypographyMetrics.timecodeFontSize
    @ScaledMetric(relativeTo: .body) private var minimumSide: CGFloat = 28
    let key: String

    var body: some View {
        let palette = editorInterfaceSettings.palette
        Text(verbatim: key)
            .font(.system(size: fontSize, weight: .semibold, design: .monospaced))
            .foregroundStyle(palette.primaryText)
            .padding(.horizontal, 8)
            .frame(minWidth: minimumSide, minHeight: minimumSide)
            .background(palette.subtleControlFill)
            .clipShape(
                RoundedRectangle(
                    cornerRadius: TaptionDesignMetrics.microCornerRadius,
                    style: .continuous
                )
            )
            .overlay(
                RoundedRectangle(
                    cornerRadius: TaptionDesignMetrics.microCornerRadius,
                    style: .continuous
                )
                .stroke(palette.border, lineWidth: TaptionDesignMetrics.standardBorderWidth)
            )
    }
}

/// Key caps for the catalog key strings of one shortcut.
struct HelpGuideKeyCapRowView: View {
    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings
    @ScaledMetric(relativeTo: .body) private var glyphSize: CGFloat = 13
    let keys: [String]

    private enum Token: Identifiable {
        case cap(Int, String)
        case plus(Int)
        case slash(Int)
        case gap(Int)

        var id: Int {
            switch self {
            case .cap(let id, _), .plus(let id), .slash(let id), .gap(let id): return id
            }
        }
    }

    private var tokens: [Token] {
        var result: [Token] = []
        var next = 0
        func append(_ make: (Int) -> Token) {
            result.append(make(next))
            next += 1
        }
        for (keyIndex, keyString) in keys.enumerated() {
            if keyIndex > 0 { append { .gap($0) } }
            for (altIndex, alternative) in HelpGuideKeyCapParser.alternatives(from: keyString).enumerated() {
                if altIndex > 0 { append { .slash($0) } }
                for (capIndex, cap) in alternative.enumerated() {
                    if capIndex > 0 { append { .plus($0) } }
                    append { .cap($0, cap) }
                }
            }
        }
        return result
    }

    var body: some View {
        let palette = editorInterfaceSettings.palette
        HelpGuideFlowLayout(spacing: 4, lineSpacing: 6) {
            ForEach(tokens) { token in
                switch token {
                case .cap(_, let key):
                    HelpGuideKeyCapView(key: key)
                case .plus:
                    Text(verbatim: "+")
                        .font(.system(size: glyphSize, weight: .semibold))
                        .foregroundStyle(palette.secondaryText)
                case .slash:
                    Text(verbatim: "/")
                        .font(.system(size: glyphSize, weight: .semibold))
                        .foregroundStyle(palette.secondaryText)
                        .padding(.horizontal, TaptionDesignMetrics.hairlineSpacing)
                case .gap:
                    Color.clear.frame(width: 8, height: 1)
                }
            }
        }
        .accessibilityHidden(true)
    }
}

/// "12 / 92" with a thin bar. Position text is numeric, not translatable copy.
struct HelpGuideProgressView: View {
    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings
    @ScaledMetric(relativeTo: .body) private var fontSize: CGFloat = 12
    let progress: HelpGuideProgress
    let accessibilityLabel: String

    var body: some View {
        let palette = editorInterfaceSettings.palette
        VStack(spacing: 4) {
            Text(verbatim: "\(progress.position) / \(progress.total)")
                .font(.system(size: fontSize, weight: .semibold, design: .monospaced))
                .foregroundStyle(palette.chromeInk(0.7))
                .accessibilityIdentifier("label.help.guide.progress")
            GeometryReader { proxy in
                ZStack(alignment: .leading) {
                    Capsule().fill(palette.chromeWash(0.08))
                    Capsule()
                        .fill(palette.accentPrimary)
                        .frame(width: max(4, proxy.size.width * progress.fraction))
                }
            }
            .frame(height: 4)
            .frame(maxWidth: 220)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(accessibilityLabel))
        .accessibilityIdentifier("progress.help.guide")
    }
}
