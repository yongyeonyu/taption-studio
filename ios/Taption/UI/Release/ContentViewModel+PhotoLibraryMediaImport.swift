import Foundation

extension ContentViewModel {
    func handlePhotoLibraryVideoSelection(localIdentifier: String?) async {
        let requestID = UUID()
        photoLibraryVideoLoadRequestID = requestID
        selectedPhotoLibraryVideoIdentifier = localIdentifier
        statusMessage = AppUIStrings.photoVideoOpeningMessage
        logAutomation(
            "photo_video_open_requested",
            fields: [
                "source": .string("photo_library"),
                "has_identifier": .bool(localIdentifier?.isEmpty == false),
                "local_identifier": .string(localIdentifier ?? ""),
                "status": .string("requested")
            ]
        )

        do {
            let video = try await PhotoLibraryVideoPlaybackPipeline.load(localIdentifier: localIdentifier)
            guard photoLibraryVideoLoadRequestID == requestID else { return }
            loadPhotoLibraryVideo(video)
        } catch {
            guard photoLibraryVideoLoadRequestID == requestID else { return }
            handlePhotoLibraryVideoOpenFailure(error)
        }
    }

    func handlePhotoLibraryVideoSelections(localIdentifiers: [String]) async {
        let orderedIdentifiers = localIdentifiers.filter { !$0.isEmpty }
        guard orderedIdentifiers.count > 1 else {
            await handlePhotoLibraryVideoSelection(localIdentifier: orderedIdentifiers.first)
            return
        }

        let requestID = UUID()
        photoLibraryVideoLoadRequestID = requestID
        selectedPhotoLibraryVideoIdentifier = orderedIdentifiers.first
        statusMessage = AppUIStrings.photoVideoOpeningMessage
        logAutomation(
            "photo_video_open_requested",
            fields: [
                "source": .string("photo_library_batch"),
                "selected_count": .int(orderedIdentifiers.count),
                "has_identifier": .bool(true),
                "status": .string("requested")
            ]
        )

        var loadedVideos: [PhotoLibraryVideoPlaybackAsset] = []
        loadedVideos.reserveCapacity(orderedIdentifiers.count)
        var failedIdentifiers: [String] = []
        for identifier in orderedIdentifiers {
            do {
                let video = try await PhotoLibraryVideoPlaybackPipeline.load(localIdentifier: identifier)
                guard photoLibraryVideoLoadRequestID == requestID else { return }
                loadedVideos.append(video)
            } catch {
                guard photoLibraryVideoLoadRequestID == requestID else { return }
                failedIdentifiers.append(identifier)
            }
        }

        guard !loadedVideos.isEmpty else {
            handlePhotoLibraryVideoOpenFailure(
                NSError(
                    domain: "TaptionPhotoLibraryBatchImport",
                    code: 1,
                    userInfo: [NSLocalizedDescriptionKey: "Unable to open selected videos."]
                )
            )
            return
        }
        loadPhotoLibraryVideosAsNLEMulticlip(loadedVideos)
        logAutomation(
            "photo_video_batch_loaded",
            fields: [
                "source": .string("photo_library_batch"),
                "requested_count": .int(orderedIdentifiers.count),
                "loaded_count": .int(loadedVideos.count),
                "failed_count": .int(failedIdentifiers.count),
                "failed_identifiers": .string(failedIdentifiers.joined(separator: ",")),
                "status": .string(failedIdentifiers.isEmpty ? "ok" : "partial")
            ]
        )
    }

    func preparePhotoLibraryVideoImport() async -> Bool {
        do {
            try await PhotoLibraryVideoPlaybackPipeline.ensureReadAccess()
            return true
        } catch {
            handlePhotoLibraryVideoOpenFailure(error)
            return false
        }
    }

    func handlePhotoLibraryVideoOpenFailure(_ error: Error) {
        selectedPhotoLibraryVideoIdentifier = nil
        statusMessage = AppUIStrings.photoVideoOpenFailed(error.localizedDescription)
        logAutomation(
            "photo_video_open_failed",
            fields: [
                "source": .string("photo_library"),
                "status": .string("error"),
                "reason": .string(error.localizedDescription)
            ]
        )
    }
}
