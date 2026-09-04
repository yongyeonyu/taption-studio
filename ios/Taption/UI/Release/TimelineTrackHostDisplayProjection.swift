import CoreGraphics

struct TimelineTrackHostDisplayProjection: Equatable {
    let x: CGFloat
    let isVisible: Bool

    static func resolve(
        snapshot: TimelineSnapshot,
        frameInput: TimelineFrameInput,
        xOffset: CGFloat
    ) -> Self {
        let x = xOffset + frameInput.playheadScreenX(snapshot: snapshot)
        return Self(
            x: x,
            isVisible: x.isFinite
                && x >= xOffset
                && x <= xOffset + frameInput.viewportWidth
                && snapshot.totalFrames > 0
        )
    }
}
