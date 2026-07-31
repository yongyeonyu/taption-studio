import CoreGraphics

enum VideoCenterPlaybackHitAreaPolicy {
    /// The full rendered video is the play/pause target. Only controls that sit
    /// on top of the video keep their own lanes: the trailing volume slider and
    /// the bottom resize handles. The top menu is already outside the caller's
    /// safe-video rectangle.
    static func surfaceRect(
        in containerSize: CGSize,
        trailingExclusionWidth: CGFloat,
        bottomExclusionHeight: CGFloat
    ) -> CGRect {
        return CGRect(
            x: 0,
            y: 0,
            width: max(0, containerSize.width - max(0, trailingExclusionWidth)),
            height: max(0, containerSize.height - max(0, bottomExclusionHeight))
        )
    }
}
