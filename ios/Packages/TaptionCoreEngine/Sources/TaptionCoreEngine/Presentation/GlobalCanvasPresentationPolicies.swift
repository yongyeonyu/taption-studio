/// UI-free selection of the frame presented by the global overview.
///
/// The app owns navigation and playback state. This policy owns only the
/// deterministic choice and frame-domain clamp, so every host applies the
/// same rule without importing a view framework.
public enum GlobalCanvasPreviewFramePolicy {
    public static func frame(
        navigationFocusFrame: Int?,
        currentFrame: Int,
        totalFrames: Int,
        followsPlaybackCentered: Bool
    ) -> Int {
        let candidate = followsPlaybackCentered
            ? currentFrame
            : navigationFocusFrame ?? currentFrame
        return FrameTimeQuantizer.clampedFrame(
            candidate,
            totalFrames: max(1, totalFrames)
        )
    }
}
