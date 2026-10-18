import CoreGraphics
import SwiftUI
import UIKit

/// WCAG 2.2 SC 1.4.1 (UXD015H non-colour cue 3): the silence-gap "+" add
/// target must not rely on accent colour alone to say whether it is the
/// active add target. The active "+" is drawn heavier than the inactive one.
///
/// The SwiftUI tile (`SegmentTimelineBlockView`) and the retained UIKit
/// segment surface (`TimelineSegmentSurfaceHostView`) both read this one
/// policy, so the two renderers can never disagree. Only the glyph stroke
/// weight changes: point size, alignment, layer frames, hit areas and lane
/// heights stay exactly as before.
nonisolated enum TimelineSilenceAddGlyphCuePolicy {
    enum Weight: Equatable, Sendable {
        case light
        case bold

        var uiFontWeight: UIFont.Weight {
            switch self {
            case .light: .light
            case .bold: .bold
            }
        }

        var fontWeight: Font.Weight {
            switch self {
            case .light: .light
            case .bold: .bold
            }
        }
    }

    /// Unchanged glyph point size shared by both renderers.
    static let glyphPointSize: CGFloat = 28

    static func weight(isActive: Bool) -> Weight {
        isActive ? .bold : .light
    }
}

/// WCAG 2.2 SC 1.4.1 (UXD015H non-colour cue 5): marker kinds
/// (unannotated / chapter / memo / chapter+memo) were told apart only by the
/// flag tint. Every marker surface now adds one composable shape cue:
///
/// * a chapter title draws a rectangular banner instead of the triangle
///   pennant (drawn pennants) or adds a small square badge (glyph surfaces);
/// * a memo adds a small round dot;
/// * chapter+memo shows both; an unannotated marker shows neither and keeps
///   the original triangle pennant.
///
/// The retained clip-lane marker, the global-canvas mini-map and the SwiftUI
/// flag glyph surfaces all read this one policy. The cue is drawn inside each
/// surface's existing marker bounds, so marker frames, hit areas and lane
/// geometry do not change. The owner-approved `flag.checkered` glyph (P6) and
/// the palette tint (P1) are kept.
nonisolated enum TimelineMarkerKindCuePolicy {
    enum PennantShape: Equatable, Sendable {
        case triangle
        case banner
    }

    struct Cue: Equatable, Sendable {
        let pennant: PennantShape
        let showsChapterSquare: Bool
        let showsMemoDot: Bool
    }

    static func cue(for kind: TimelineMarkerContentKind) -> Cue {
        switch kind {
        case .unannotated:
            Cue(pennant: .triangle, showsChapterSquare: false, showsMemoDot: false)
        case .chapter:
            Cue(pennant: .banner, showsChapterSquare: true, showsMemoDot: false)
        case .memo:
            Cue(pennant: .triangle, showsChapterSquare: false, showsMemoDot: true)
        case .chapterAndMemo:
            Cue(pennant: .banner, showsChapterSquare: true, showsMemoDot: true)
        }
    }

    /// The pennant attached to the pole. `rect` is the existing pennant box:
    /// its leading edge sits on the pole and it points to the trailing edge.
    static func pennantPath(for kind: TimelineMarkerContentKind, in rect: CGRect) -> CGPath {
        let path = CGMutablePath()
        switch cue(for: kind).pennant {
        case .triangle:
            path.move(to: CGPoint(x: rect.minX, y: rect.minY))
            path.addLine(to: CGPoint(x: rect.maxX, y: rect.midY))
            path.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
            path.closeSubpath()
        case .banner:
            path.addRect(rect)
        }
        return path
    }

    /// The memo dot sits directly below the pennant, centred on its trailing
    /// half. Returns nil when the kind has no memo.
    static func memoDotRect(
        for kind: TimelineMarkerContentKind,
        belowPennant pennantRect: CGRect,
        diameter: CGFloat
    ) -> CGRect? {
        guard cue(for: kind).showsMemoDot, diameter > 0 else { return nil }
        let gap = max(1, diameter * 0.5)
        return CGRect(
            x: pennantRect.maxX - diameter,
            y: pennantRect.maxY + gap,
            width: diameter,
            height: diameter
        )
    }
}

/// Small badge for the SF Symbol flag surfaces (ruler pin, editor-row flag,
/// marker popups). Overlay it on the existing glyph; it never takes layout
/// space or hit testing, so the glyph frame stays unchanged.
struct TimelineMarkerKindCueBadge: View {
    let kind: TimelineMarkerContentKind
    let color: Color
    var size: CGFloat = 5

    var body: some View {
        let cue = TimelineMarkerKindCuePolicy.cue(for: kind)
        HStack(spacing: 1) {
            if cue.showsChapterSquare {
                Rectangle()
                    .fill(color)
                    .frame(width: size, height: size)
                    .overlay(Rectangle().stroke(Color.black.opacity(0.45), lineWidth: 0.5))
            }
            if cue.showsMemoDot {
                Circle()
                    .fill(color)
                    .frame(width: size, height: size)
                    .overlay(Circle().stroke(Color.black.opacity(0.45), lineWidth: 0.5))
            }
        }
        .fixedSize()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}
