import Foundation

struct AV1TranscodingAlertPromptState: Equatable {
    let sourceURL: URL?
    let photoAsset: PhotoLibraryVideoPlaybackAsset?
    let displayName: String
    let sourceDuration: TimeInterval
    let sourceCodec: MediaCodecVideoCodec
    let sourceContainer: String

    static func == (lhs: AV1TranscodingAlertPromptState, rhs: AV1TranscodingAlertPromptState) -> Bool {
        return lhs.sourceURL == rhs.sourceURL &&
            lhs.photoAsset?.localIdentifier == rhs.photoAsset?.localIdentifier &&
            lhs.displayName == rhs.displayName &&
            lhs.sourceDuration == rhs.sourceDuration &&
            lhs.sourceCodec == rhs.sourceCodec &&
            lhs.sourceContainer == rhs.sourceContainer
    }
}
