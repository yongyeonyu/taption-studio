import CoreGraphics

enum VideoCenterPlaybackHitAreaPolicy {
    static let minimumSide: CGFloat = 44
    static let horizontalReservedEdgeWidth: CGFloat = 160
    static let verticalReservedEdgeHeight: CGFloat = 42

    static func size(for containerSize: CGSize) -> CGSize {
        CGSize(
            width: max(minimumSide, containerSize.width - horizontalReservedEdgeWidth * 2),
            height: max(minimumSide, containerSize.height - verticalReservedEdgeHeight * 2)
        )
    }

    static func centeredRect(in containerSize: CGSize) -> CGRect {
        let hitSize = size(for: containerSize)
        return CGRect(
            x: (containerSize.width - hitSize.width) / 2,
            y: (containerSize.height - hitSize.height) / 2,
            width: hitSize.width,
            height: hitSize.height
        )
    }
}
