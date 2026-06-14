import Foundation

struct AV1TranscodingAlertPromptState: Equatable {
    let sourceURL: URL?
    let photoAsset: PhotoLibraryVideoPlaybackAsset?

    static func == (lhs: AV1TranscodingAlertPromptState, rhs: AV1TranscodingAlertPromptState) -> Bool {
        return lhs.sourceURL == rhs.sourceURL &&
            lhs.photoAsset?.localIdentifier == rhs.photoAsset?.localIdentifier
    }
}
