import CoreGraphics
import Foundation

/// Row metrics of the bottom status log: one line's type size, its line box and
/// the gap between lines. Enough to size a rendered group without a font, a
/// text engine or a view.
public struct BottomMenuStatusLineLayout: Equatable, Sendable {
    public let fontSize: CGFloat
    public let lineHeight: CGFloat
    public let lineSpacing: CGFloat

    public init(fontSize: CGFloat, lineHeight: CGFloat, lineSpacing: CGFloat) {
        self.fontSize = fontSize
        self.lineHeight = lineHeight
        self.lineSpacing = lineSpacing
    }

    /// Height of a rendered group of `lineCount` rows.
    public func stackHeight(forLineCount lineCount: Int) -> CGFloat {
        guard lineCount > 0 else { return 0 }
        return lineHeight * CGFloat(lineCount)
            + lineSpacing * CGFloat(lineCount - 1)
    }
}

/// Placement of the bottom status log inside the footer band.
///
/// Two independent placements, both expressed in the band's own coordinate
/// space:
///
/// - `groupCenterY` centers the visible group of rows in the band, so the top
///   and bottom margins are equal by construction for every line count.
/// - the `strip*` values place the horizontally centered log strip against the
///   band's BOTTOM edge. Centering keeps it off the menu labels, which are laid
///   out as leading group / spacer / trailing group, leaving the horizontal
///   middle as the one empty column.
///
/// `stripCenterY` steps ABOVE the playback transport only when the transport
/// actually occupies the band's bottom edge. In the resting lanes the transport
/// is lifted and overhangs the band's top edge, and stepping up for that
/// overhang would put the log back above the band entirely.
public enum BottomMenuStatusStripPlacementPolicy {
    public static let stripBottomGap: CGFloat = 2
    public static let stripVerticalPadding: CGFloat = 4
    /// Horizontal breathing room used to derive the strip width from the band.
    /// The strip itself is centered, not inset from one side.
    public static let stripLeadingInset: CGFloat = 40
    public static let stripTrailingInset: CGFloat = 40
    public static let stripMinimumWidth: CGFloat = 150
    public static let stripMaximumWidth: CGFloat = 420

    /// Center Y of the visible group of log lines inside the footer band.
    public static func groupCenterY(inFooterBandHeight bandHeight: CGFloat) -> CGFloat {
        max(0, bandHeight) / 2
    }

    public static func stripHeight(stackHeight: CGFloat) -> CGFloat {
        stackHeight + stripVerticalPadding
    }

    /// Center Y of the strip inside the footer band, anchored to the band's
    /// bottom edge with `stripBottomGap` of clearance.
    ///
    /// `transportTopY`/`transportBottomY` are the playback transport's edges in
    /// the same band coordinate space.
    public static func stripCenterY(
        stripHeight: CGFloat,
        bandHeight: CGFloat,
        transportTopY: CGFloat,
        transportBottomY: CGFloat
    ) -> CGFloat {
        let restingCenterY = max(0, bandHeight) - stripBottomGap - stripHeight / 2
        let restingMaxY = restingCenterY + stripHeight / 2
        guard transportBottomY >= restingMaxY, transportTopY < restingMaxY else {
            return restingCenterY
        }
        return transportTopY - stripBottomGap - stripHeight / 2
    }

    public static func stripWidth(bandWidth: CGFloat) -> CGFloat {
        let available = max(0, bandWidth) - stripLeadingInset - stripTrailingInset
        return max(stripMinimumWidth, min(stripMaximumWidth, available))
    }

    public static func stripCenterX(bandWidth: CGFloat) -> CGFloat {
        max(0, bandWidth) / 2
    }
}
