import CoreGraphics

/// Maps a short tap inside a rendered clip box to the same integer-frame
/// timeline truth used by the playhead and exact-seek pipeline.
nonisolated enum NLEClipTapSeekPolicy {
    static func targetFrame(
        localX: CGFloat,
        visualWidth: CGFloat,
        startFrame: Int,
        endFrame: Int
    ) -> Int {
        let lowerFrame = min(startFrame, endFrame)
        let upperFrame = max(startFrame, endFrame)
        guard upperFrame > lowerFrame, visualWidth > 0 else { return lowerFrame }

        let fraction = min(1, max(0, localX / visualWidth))
        let projected = Double(lowerFrame) + (Double(upperFrame - lowerFrame) * Double(fraction))
        return min(upperFrame, max(lowerFrame, Int(projected.rounded())))
    }
}
