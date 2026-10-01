import Foundation
import Photos

enum PhotoLibraryVideoSavePipelineError: Error, Equatable, LocalizedError {
    case notAuthorized
    case saveFailed(String)

    var errorDescription: String? {
        switch self {
        case .notAuthorized:
            return "Photos save access was not granted."
        case .saveFailed(let reason):
            return reason
        }
    }
}

enum PhotoLibraryVideoSavePipeline {
    static func saveVideo(at url: URL, originalFilename: String? = nil) async throws -> String {
        try await ensureAddAccess()

        return try await withCheckedThrowingContinuation { continuation in
            var placeholderIdentifier: String?
            PHPhotoLibrary.shared().performChanges({
                if let originalFilename {
                    let request = PHAssetCreationRequest.forAsset()
                    let options = PHAssetResourceCreationOptions()
                    options.originalFilename = originalFilename
                    request.addResource(with: .video, fileURL: url, options: options)
                    placeholderIdentifier = request.placeholderForCreatedAsset?.localIdentifier
                } else {
                    let creationRequest = PHAssetChangeRequest.creationRequestForAssetFromVideo(atFileURL: url)
                    placeholderIdentifier = creationRequest?.placeholderForCreatedAsset?.localIdentifier
                }
            }) { success, error in
                if let error {
                    continuation.resume(
                        throwing: PhotoLibraryVideoSavePipelineError.saveFailed(error.localizedDescription)
                    )
                    return
                }
                guard success else {
                    continuation.resume(
                        throwing: PhotoLibraryVideoSavePipelineError.saveFailed("Photos save did not complete.")
                    )
                    return
                }
                continuation.resume(returning: placeholderIdentifier ?? "")
            }
        }
    }

    private static func ensureAddAccess() async throws {
        if NSClassFromString("XCTestCase") != nil || ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil {
            throw PhotoLibraryVideoSavePipelineError.notAuthorized
        }
        let status = PHPhotoLibrary.authorizationStatus(for: .addOnly)
        switch status {
        case .authorized, .limited:
            return
        case .notDetermined:
            let resolvedStatus = await PHPhotoLibrary.requestAuthorization(for: .addOnly)
            guard resolvedStatus == .authorized || resolvedStatus == .limited else {
                throw PhotoLibraryVideoSavePipelineError.notAuthorized
            }
        case .denied, .restricted:
            throw PhotoLibraryVideoSavePipelineError.notAuthorized
        @unknown default:
            throw PhotoLibraryVideoSavePipelineError.notAuthorized
        }
    }
}
