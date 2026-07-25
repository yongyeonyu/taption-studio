import AVFoundation
import Foundation
import Photos
import UIKit

struct PhotoLibraryVideoPlaybackAsset: @unchecked Sendable {
    let localIdentifier: String
    let displayName: String
    let asset: AVAsset
}

/// Short-lived bridge between project-card thumbnail decoding and the actual
/// project-open player attach. Both paths need the exact same Photos `AVAsset`;
/// keeping that already-resolved handle avoids a second PhotoKit request when
/// the owner taps a card whose ten-frame strip is already visible.
///
/// `NSCache` is intentional: iOS may discard these handles immediately under
/// memory pressure. Expiry also prevents a long-lived browser session from
/// treating an old Photos lookup as current indefinitely.
nonisolated final class PhotoLibraryVideoPlaybackAssetMemoryCache: @unchecked Sendable {
    private final class Entry: NSObject {
        let value: PhotoLibraryVideoPlaybackAsset
        let storedUptime: TimeInterval

        init(value: PhotoLibraryVideoPlaybackAsset, storedUptime: TimeInterval) {
            self.value = value
            self.storedUptime = storedUptime
        }
    }

    private let entries = NSCache<NSString, Entry>()
    private let maximumEntryAge: TimeInterval
    private let uptime: () -> TimeInterval

    init(
        countLimit: Int = 8,
        maximumEntryAge: TimeInterval = 120,
        uptime: @escaping () -> TimeInterval = { ProcessInfo.processInfo.systemUptime }
    ) {
        entries.countLimit = max(1, countLimit)
        self.maximumEntryAge = max(0, maximumEntryAge)
        self.uptime = uptime
    }

    func value(for localIdentifier: String) -> PhotoLibraryVideoPlaybackAsset? {
        let key = normalizedKey(localIdentifier)
        guard !key.isEmpty,
              let entry = entries.object(forKey: key as NSString) else {
            return nil
        }
        guard uptime() - entry.storedUptime <= maximumEntryAge else {
            entries.removeObject(forKey: key as NSString)
            return nil
        }
        return entry.value
    }

    func insert(_ value: PhotoLibraryVideoPlaybackAsset) {
        let key = normalizedKey(value.localIdentifier)
        guard !key.isEmpty else { return }
        entries.setObject(
            Entry(value: value, storedUptime: uptime()),
            forKey: key as NSString
        )
    }

    func removeAll() {
        entries.removeAllObjects()
    }

    private func normalizedKey(_ localIdentifier: String) -> String {
        localIdentifier.trimmingCharacters(in: .whitespacesAndNewlines)
    }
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
    private static let playbackAssetCache = PhotoLibraryVideoPlaybackAssetMemoryCache()

    static func load(localIdentifier: String?) async throws -> PhotoLibraryVideoPlaybackAsset {
        let loadStartedUptime = ProcessInfo.processInfo.systemUptime
        let candidateIdentifiers = candidateLocalIdentifiers(from: localIdentifier)
        guard !candidateIdentifiers.isEmpty else {
            throw PhotoLibraryVideoPlaybackPipelineError.missingIdentifier
        }

        try await ensureReadAccess()
        let authorizationFinishedUptime = ProcessInfo.processInfo.systemUptime
        guard let asset = firstAvailableAsset(localIdentifiers: candidateIdentifiers) else {
            throw PhotoLibraryVideoPlaybackPipelineError.assetNotFound
        }
        let assetLookupFinishedUptime = ProcessInfo.processInfo.systemUptime

        if let cached = playbackAssetCache.value(for: asset.localIdentifier) {
            let finishedUptime = ProcessInfo.processInfo.systemUptime
            logSuccessfulLoad(
                cacheHit: true,
                preferredDeliveryMode: preferredDeliveryMode(),
                loadStartedUptime: loadStartedUptime,
                authorizationFinishedUptime: authorizationFinishedUptime,
                assetLookupFinishedUptime: assetLookupFinishedUptime,
                resourceLookupFinishedUptime: assetLookupFinishedUptime,
                finishedUptime: finishedUptime
            )
            return cached
        }

        let displayName = displayName(for: asset)
        let resourceLookupFinishedUptime = ProcessInfo.processInfo.systemUptime
        let deliveryMode = preferredDeliveryMode()
        let avAsset = try await requestAVAsset(
            for: asset,
            preferredDeliveryMode: deliveryMode
        )
        let result = PhotoLibraryVideoPlaybackAsset(
            localIdentifier: asset.localIdentifier,
            displayName: displayName,
            asset: avAsset
        )
        playbackAssetCache.insert(result)
        let finishedUptime = ProcessInfo.processInfo.systemUptime
        logSuccessfulLoad(
            cacheHit: false,
            preferredDeliveryMode: deliveryMode,
            loadStartedUptime: loadStartedUptime,
            authorizationFinishedUptime: authorizationFinishedUptime,
            assetLookupFinishedUptime: assetLookupFinishedUptime,
            resourceLookupFinishedUptime: resourceLookupFinishedUptime,
            finishedUptime: finishedUptime
        )
        return result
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

    private static func requestAVAsset(
        for asset: PHAsset,
        preferredDeliveryMode: PHVideoRequestOptionsDeliveryMode
    ) async throws -> AVAsset {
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

    private static func logSuccessfulLoad(
        cacheHit: Bool,
        preferredDeliveryMode: PHVideoRequestOptionsDeliveryMode,
        loadStartedUptime: TimeInterval,
        authorizationFinishedUptime: TimeInterval,
        assetLookupFinishedUptime: TimeInterval,
        resourceLookupFinishedUptime: TimeInterval,
        finishedUptime: TimeInterval
    ) {
        func milliseconds(_ start: TimeInterval, _ end: TimeInterval) -> Double {
            max(0, end - start) * 1_000
        }
        AutomationLogger.shared.log(
            "photo_library_playback_asset_load",
            fields: [
                "authorization_elapsed_ms": .double(
                    milliseconds(loadStartedUptime, authorizationFinishedUptime)
                ),
                "asset_lookup_elapsed_ms": .double(
                    milliseconds(authorizationFinishedUptime, assetLookupFinishedUptime)
                ),
                "resource_lookup_elapsed_ms": .double(
                    milliseconds(assetLookupFinishedUptime, resourceLookupFinishedUptime)
                ),
                "asset_prepare_elapsed_ms": .double(
                    milliseconds(resourceLookupFinishedUptime, finishedUptime)
                ),
                "total_elapsed_ms": .double(
                    milliseconds(loadStartedUptime, finishedUptime)
                ),
                "cache_hit": .bool(cacheHit),
                "preferred_delivery_mode_raw": .int(preferredDeliveryMode.rawValue),
                "status": .string("ok")
            ]
        )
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
