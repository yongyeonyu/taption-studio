import Foundation
import AVFoundation

// MARK: - Extension
extension ContentViewModel {
        func loadVideo(from url: URL) {
            loadVideoDirectlyIfAllowed(
                from: url,
                displayName: url.lastPathComponent,
                skipAV1Prompt: false
            )
        }

        func loadPhotoLibraryVideo(_ video: PhotoLibraryVideoPlaybackAsset) {
            openPhotoLibraryVideoDirectlyIfAllowed(
                video,
                skipAV1Prompt: false
            )
        }

        func replaceSelectedVideoURL(with url: URL) {
            selectedVideoURL?.stopAccessingSecurityScopedResource()
            selectedPhotoLibraryVideoIdentifier = nil
            loadedMediaRuntimeOverrides = nil
            _ = url.startAccessingSecurityScopedResource()
            selectedVideoURL = url
            #if TAPTION_TESTS_APP
            recordBetaDeviceTestCurrentMediaReferenceIfNeeded(url: url)
            #endif
        }
    
        func replaceSelectedPhotoLibraryVideo(with localIdentifier: String) {
            selectedVideoURL?.stopAccessingSecurityScopedResource()
            selectedVideoURL = nil
            loadedMediaRuntimeOverrides = nil
            selectedPhotoLibraryVideoIdentifier = localIdentifier
        }
    
        func clearSelectedSrtURL() {
            selectedSrtURL?.stopAccessingSecurityScopedResource()
            selectedSrtURL = nil
        }
    
        func replaceSelectedSrtURL(with url: URL) {
            clearSelectedSrtURL()
            _ = url.startAccessingSecurityScopedResource()
            selectedSrtURL = url
        }
    
        static func previewAsset(for url: URL) -> AVURLAsset {
            VideoPlaybackCodecRegistration.registerSupplementalDecodersForPlayback()
            return CameraProxyVideoAsset.make(
                url: url,
                options: [AVURLAssetPreferPreciseDurationAndTimingKey: false]
            )
        }
}
