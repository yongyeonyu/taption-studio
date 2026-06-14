import CoreGraphics

enum VideoPlayerPanelLayoutRefreshPolicy {
    static func shouldRefreshPausedAV1Frame(
        previousSize: CGSize,
        nextSize: CGSize,
        hasAV1SoftwarePlayer: Bool,
        isPlaying: Bool
    ) -> Bool {
        guard hasAV1SoftwarePlayer,
              !isPlaying,
              previousSize.width > 0,
              previousSize.height > 0,
              nextSize.width > 0,
              nextSize.height > 0 else {
            return false
        }

        return previousSize != nextSize
    }
}
