import AVFoundation
import Foundation
import Photos
import UIKit

struct PhotoLibraryVideoPlaybackAsset: @unchecked Sendable {
    let localIdentifier: String
    let displayName: String
    let asset: AVAsset
}

enum PhotoLibraryVideoPlaybackPipelineError: Error, Equatable, LocalizedError {
    case missingIdentifier
    case assetNotFound
    case requestCancelled
    case avAssetUnavailable
    case notAuthorized
    case photoKit(String)

    var errorDescription: String? {
        switch self {
        case .missingIdentifier:
            return "Photos video identifier is unavailable."
        case .assetNotFound:
            return "Selected Photos video was not found."
        case .requestCancelled:
            return "Photos video request was cancelled."
        case .avAssetUnavailable:
            return "Selected Photos video cannot be opened for playback."
        case .notAuthorized:
            return "Photos access was not granted."
        case .photoKit(let reason):
            return reason
        }
    }
}

enum PhotoLibraryVideoPlaybackPipeline {
    static func load(localIdentifier: String?) async throws -> PhotoLibraryVideoPlaybackAsset {
        let candidateIdentifiers = candidateLocalIdentifiers(from: localIdentifier)
        guard !candidateIdentifiers.isEmpty else {
            throw PhotoLibraryVideoPlaybackPipelineError.missingIdentifier
        }

        try await ensureReadAccess()
        guard let asset = firstAvailableAsset(localIdentifiers: candidateIdentifiers) else {
            throw PhotoLibraryVideoPlaybackPipelineError.assetNotFound
        }

        let displayName = displayName(for: asset)
        let avAsset = try await requestAVAsset(for: asset)
        return PhotoLibraryVideoPlaybackAsset(
            localIdentifier: asset.localIdentifier,
            displayName: displayName,
            asset: avAsset
        )
    }

    nonisolated static func candidateLocalIdentifiers(from localIdentifier: String?) -> [String] {
        guard let localIdentifier else { return [] }
        let trimmed = localIdentifier.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return [] }

        var candidates: [String] = []
        func append(_ value: String?) {
            guard let value else { return }
            let normalized = value.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !normalized.isEmpty, !candidates.contains(normalized) else { return }
            candidates.append(normalized)
        }

        append(trimmed)
        append(trimmed.removingPercentEncoding)

        let lowercased = trimmed.lowercased()
        if lowercased.hasPrefix("ph://") {
            let raw = String(trimmed.dropFirst("ph://".count))
            append(raw)
            append(raw.removingPercentEncoding)
        }

        if let url = URL(string: trimmed),
           url.scheme?.lowercased() == "ph" {
            let raw = "\(url.host ?? "")\(url.path)"
            append(raw)
            append(raw.removingPercentEncoding)
            if let components = URLComponents(url: url, resolvingAgainstBaseURL: false) {
                append(components.percentEncodedHost.map { "\($0)\(components.percentEncodedPath)" })
                append(components.host.map { "\($0)\(components.path)" })
            }
        }

        return candidates
    }

    private static func firstAvailableAsset(localIdentifiers: [String]) -> PHAsset? {
        for identifier in localIdentifiers {
            let fetchResult = PHAsset.fetchAssets(withLocalIdentifiers: [identifier], options: nil)
            if let asset = fetchResult.firstObject {
                return asset
            }
        }
        return nil
    }

    static func ensureReadAccess() async throws {
        let status = PHPhotoLibrary.authorizationStatus(for: .readWrite)
        switch status {
        case .authorized, .limited:
            return
        case .notDetermined:
            let resolvedStatus = await PHPhotoLibrary.requestAuthorization(for: .readWrite)
            guard resolvedStatus == .authorized || resolvedStatus == .limited else {
                throw PhotoLibraryVideoPlaybackPipelineError.notAuthorized
            }
        case .denied, .restricted:
            throw PhotoLibraryVideoPlaybackPipelineError.notAuthorized
        @unknown default:
            throw PhotoLibraryVideoPlaybackPipelineError.notAuthorized
        }
    }

    private static func requestAVAsset(for asset: PHAsset) async throws -> AVAsset {
        let preferredDeliveryMode = preferredDeliveryMode()
        let fallbackDeliveryMode: PHVideoRequestOptionsDeliveryMode = preferredDeliveryMode == .automatic
            ? .fastFormat
            : .automatic

        let preferredAsset: AVAsset
        do {
            preferredAsset = try await requestAVAsset(for: asset, deliveryMode: preferredDeliveryMode)
        } catch {
            let fallbackAsset = try? await requestAVAsset(for: asset, deliveryMode: fallbackDeliveryMode)
            guard let fallbackAsset else {
                throw error
            }
            return fallbackAsset
        }

        if await hasUsableAudioTrack(preferredAsset) {
            return preferredAsset
        }

        let fallbackCandidate = try? await requestAVAsset(
            for: asset,
            deliveryMode: fallbackDeliveryMode
        )
        if let fallbackCandidate,
           await hasUsableAudioTrack(fallbackCandidate) {
            return fallbackCandidate
        }

        return fallbackCandidate ?? preferredAsset
    }

    private static func requestAVAsset(
        for asset: PHAsset,
        deliveryMode: PHVideoRequestOptionsDeliveryMode
    ) async throws -> AVAsset {
        let options = PHVideoRequestOptions()
        options.deliveryMode = deliveryMode
        options.version = .current
        options.isNetworkAccessAllowed = true

        return try await withCheckedThrowingContinuation { continuation in
            PHImageManager.default().requestAVAsset(forVideo: asset, options: options) { avAsset, _, info in
                if let isDegraded = info?[PHImageResultIsDegradedKey] as? Bool,
                   isDegraded {
                    return
                }
                if let isCancelled = info?[PHImageCancelledKey] as? Bool, isCancelled {
                    continuation.resume(throwing: PhotoLibraryVideoPlaybackPipelineError.requestCancelled)
                    return
                }
                if let error = info?[PHImageErrorKey] as? Error {
                    continuation.resume(
                        throwing: PhotoLibraryVideoPlaybackPipelineError.photoKit(error.localizedDescription)
                    )
                    return
                }
                guard let avAsset else {
                    continuation.resume(throwing: PhotoLibraryVideoPlaybackPipelineError.avAssetUnavailable)
                    return
                }
                continuation.resume(returning: avAsset)
            }
        }
    }

    private static func hasUsableAudioTrack(_ asset: AVAsset) async -> Bool {
        do {
            return try await !asset.loadTracks(withMediaType: .audio).isEmpty
        } catch {
            return false
        }
    }

    static func preferredDeliveryMode(
        profile: DeviceResourceProfile = DeviceResourceManager.currentProfile()
    ) -> PHVideoRequestOptionsDeliveryMode {
        if profile.idiom == .phone || profile.performanceTier != .high {
            return .fastFormat
        }
        return .automatic
    }

    private static func displayName(for asset: PHAsset) -> String {
        let resources = PHAssetResource.assetResources(for: asset)
        let preferredTypes: [PHAssetResourceType] = [
            .video,
            .fullSizeVideo,
            .pairedVideo,
            .fullSizePairedVideo
        ]

        for type in preferredTypes {
            if let filename = resources.first(where: { $0.type == type })?.originalFilename,
               !filename.isEmpty {
                return filename
            }
        }

        if let filename = resources.first?.originalFilename, !filename.isEmpty {
            return filename
        }
        return "Photos Video"
    }
}
