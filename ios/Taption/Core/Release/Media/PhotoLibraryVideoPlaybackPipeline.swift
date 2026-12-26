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
    private let byteLimitProvider: () -> Int
    private let normalCountLimit: Int

    init(
        countLimit: Int = 8,
        maximumEntryAge: TimeInterval = 120,
        uptime: @escaping () -> TimeInterval = { ProcessInfo.processInfo.systemUptime },
        byteLimitProvider: @escaping () -> Int = {
            AdaptiveCacheByteAllocationPolicy.currentByteLimit(
                for: .previewPlaybackAssets
            )
        }
    ) {
        normalCountLimit = max(1, countLimit)
        entries.countLimit = normalCountLimit
        self.maximumEntryAge = max(0, maximumEntryAge)
        self.uptime = uptime
        self.byteLimitProvider = byteLimitProvider
        applyAdaptiveCacheBudget(.none)
    }

    func value(for localIdentifier: String) -> PhotoLibraryVideoPlaybackAsset? {
        applyLiveByteLimit()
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
        applyLiveByteLimit()
        let key = normalizedKey(value.localIdentifier)
        guard !key.isEmpty else { return }
        let byteLimit = max(0, byteLimitProvider())
        let cost = Self.estimatedByteCost(value)
        guard byteLimit > 0, cost <= byteLimit else { return }
        entries.setObject(
            Entry(value: value, storedUptime: uptime()),
            forKey: key as NSString,
            cost: cost
        )
    }

    func removeAll() {
        entries.removeAllObjects()
    }

    func applyAdaptiveCacheBudget(_ level: AdaptiveCacheSheddingLevel) {
        switch level {
        case .none:
            entries.countLimit = normalCountLimit
        case .trimHalf:
            entries.countLimit = max(1, normalCountLimit / 2)
        case .purgeAll:
            entries.removeAllObjects()
        }
        applyLiveByteLimit()
    }

    private func applyLiveByteLimit() {
        let byteLimit = max(0, byteLimitProvider())
        entries.totalCostLimit = max(1, byteLimit)
        if byteLimit == 0 {
            entries.removeAllObjects()
        }
    }

    /// `AVAsset` owns opaque framework allocations that cannot be queried.
    /// Charge a conservative fixed handle cost plus visible identifier data;
    /// iOS may still evict earlier through NSCache under real pressure.
    private static func estimatedByteCost(
        _ value: PhotoLibraryVideoPlaybackAsset
    ) -> Int {
        256 * 1_024
            + value.localIdentifier.utf8.count
            + value.displayName.utf8.count
    }

    private func normalizedKey(_ localIdentifier: String) -> String {
        localIdentifier.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

nonisolated struct PhotoLibraryVideoPlaybackPreparedAsset: @unchecked Sendable {
    let value: PhotoLibraryVideoPlaybackAsset
    let resourceLookupElapsedMilliseconds: Double
    let assetPrepareElapsedMilliseconds: Double
    let preferredDeliveryModeRaw: Int
}

nonisolated struct PhotoLibraryVideoPlaybackCoordinatedLoad: @unchecked Sendable {
    let prepared: PhotoLibraryVideoPlaybackPreparedAsset
    let reusedInFlight: Bool
}

/// Coalesces simultaneous project-open consumers before the memory cache has
/// been populated. A Photos-backed project attaches the same source to the
/// direct player, clip runtime and composition runtime at nearly the same
/// instant; only one of those consumers should issue the expensive PhotoKit
/// AVAsset request.
@MainActor
final class PhotoLibraryVideoPlaybackAssetLoadCoordinator {
    private typealias Waiter = CheckedContinuation<
        PhotoLibraryVideoPlaybackPreparedAsset,
        Error
    >
    private var waiters: [String: [Waiter]] = [:]

    /// Returns an already in-flight result to consumers. `nil` means this
    /// caller atomically claimed producer ownership and must later call
    /// `finish`. The producer itself remains on its current MainActor task, so
    /// project-open work cannot be delayed by scheduling a second task.
    func preparedAssetIfInFlightOrClaimProducer(
        localIdentifier: String
    ) async throws -> PhotoLibraryVideoPlaybackPreparedAsset? {
        let key = localIdentifier.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !key.isEmpty else { return nil }
        if waiters[key] == nil {
            waiters[key] = []
            return nil
        }
        return try await withCheckedThrowingContinuation { continuation in
            waiters[key, default: []].append(continuation)
        }
    }

    func finish(
        localIdentifier: String,
        result: Result<PhotoLibraryVideoPlaybackPreparedAsset, Error>
    ) {
        let key = localIdentifier.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !key.isEmpty, let pending = waiters.removeValue(forKey: key) else {
            return
        }
        for continuation in pending {
            continuation.resume(with: result)
        }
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
    private static let assetLoadCoordinator = PhotoLibraryVideoPlaybackAssetLoadCoordinator()

    nonisolated static func applyAdaptiveCacheBudget(
        _ level: AdaptiveCacheSheddingLevel
    ) {
        playbackAssetCache.applyAdaptiveCacheBudget(level)
    }

    static func load(localIdentifier: String?) async throws -> PhotoLibraryVideoPlaybackAsset {
        let loadStartedUptime = ProcessInfo.processInfo.systemUptime
        let candidateIdentifiers = candidateLocalIdentifiers(from: localIdentifier)
        guard !candidateIdentifiers.isEmpty else {
            throw PhotoLibraryVideoPlaybackPipelineError.missingIdentifier
        }

        // Fast memory-cache hit before PhotoKit auth/fetch IPC when read access
        // is already granted (eliminates redundant lookups across 178-clip projects).
        let currentAuth = PHPhotoLibrary.authorizationStatus(for: .readWrite)
        if currentAuth == .authorized || currentAuth == .limited {
            for candidate in candidateIdentifiers {
                if let cached = playbackAssetCache.value(for: candidate) {
                    let finishedUptime = ProcessInfo.processInfo.systemUptime
                    logSuccessfulLoad(
                        cacheHit: true,
                        inFlightReuse: false,
                        reuseSource: "memory_cache_fast",
                        preferredDeliveryMode: preferredDeliveryMode(),
                        loadStartedUptime: loadStartedUptime,
                        authorizationFinishedUptime: finishedUptime,
                        assetLookupFinishedUptime: finishedUptime,
                        resourceLookupElapsedMilliseconds: 0,
                        assetPrepareElapsedMilliseconds: 0,
                        finishedUptime: finishedUptime
                    )
                    return cached
                }
            }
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
                inFlightReuse: false,
                reuseSource: "memory_cache",
                preferredDeliveryMode: preferredDeliveryMode(),
                loadStartedUptime: loadStartedUptime,
                authorizationFinishedUptime: authorizationFinishedUptime,
                assetLookupFinishedUptime: assetLookupFinishedUptime,
                resourceLookupElapsedMilliseconds: 0,
                assetPrepareElapsedMilliseconds: milliseconds(
                    assetLookupFinishedUptime,
                    finishedUptime
                ),
                finishedUptime: finishedUptime
            )
            return cached
        }

        let coordinated: PhotoLibraryVideoPlaybackCoordinatedLoad
        if let inFlight = try await assetLoadCoordinator
            .preparedAssetIfInFlightOrClaimProducer(
                localIdentifier: asset.localIdentifier
            ) {
            coordinated = PhotoLibraryVideoPlaybackCoordinatedLoad(
                prepared: inFlight,
                reusedInFlight: true
            )
        } else {
            do {
                let resourceLookupStartedUptime = ProcessInfo.processInfo.systemUptime
                let displayName = displayName(for: asset)
                let resourceLookupFinishedUptime = ProcessInfo.processInfo.systemUptime
                let deliveryMode = preferredDeliveryMode()
                let assetPrepareStartedUptime = ProcessInfo.processInfo.systemUptime
                let avAsset = try await requestAVAsset(
                    for: asset,
                    preferredDeliveryMode: deliveryMode
                )
                let assetPrepareFinishedUptime = ProcessInfo.processInfo.systemUptime
                let result = PhotoLibraryVideoPlaybackAsset(
                    localIdentifier: asset.localIdentifier,
                    displayName: displayName,
                    asset: avAsset
                )
                playbackAssetCache.insert(result)
                let prepared = PhotoLibraryVideoPlaybackPreparedAsset(
                    value: result,
                    resourceLookupElapsedMilliseconds: milliseconds(
                        resourceLookupStartedUptime,
                        resourceLookupFinishedUptime
                    ),
                    assetPrepareElapsedMilliseconds: milliseconds(
                        assetPrepareStartedUptime,
                        assetPrepareFinishedUptime
                    ),
                    preferredDeliveryModeRaw: deliveryMode.rawValue
                )
                assetLoadCoordinator.finish(
                    localIdentifier: asset.localIdentifier,
                    result: .success(prepared)
                )
                coordinated = PhotoLibraryVideoPlaybackCoordinatedLoad(
                    prepared: prepared,
                    reusedInFlight: false
                )
            } catch {
                assetLoadCoordinator.finish(
                    localIdentifier: asset.localIdentifier,
                    result: .failure(error)
                )
                throw error
            }
        }
        let finishedUptime = ProcessInfo.processInfo.systemUptime
        let prepared = coordinated.prepared
        logSuccessfulLoad(
            cacheHit: false,
            inFlightReuse: coordinated.reusedInFlight,
            reuseSource: coordinated.reusedInFlight ? "in_flight" : "photo_kit",
            preferredDeliveryModeRaw: prepared.preferredDeliveryModeRaw,
            loadStartedUptime: loadStartedUptime,
            authorizationFinishedUptime: authorizationFinishedUptime,
            assetLookupFinishedUptime: assetLookupFinishedUptime,
            resourceLookupElapsedMilliseconds: coordinated.reusedInFlight
                ? 0
                : prepared.resourceLookupElapsedMilliseconds,
            assetPrepareElapsedMilliseconds: coordinated.reusedInFlight
                ? milliseconds(assetLookupFinishedUptime, finishedUptime)
                : prepared.assetPrepareElapsedMilliseconds,
            finishedUptime: finishedUptime
        )
        return prepared.value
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
        inFlightReuse: Bool,
        reuseSource: String,
        preferredDeliveryMode: PHVideoRequestOptionsDeliveryMode? = nil,
        preferredDeliveryModeRaw: Int? = nil,
        loadStartedUptime: TimeInterval,
        authorizationFinishedUptime: TimeInterval,
        assetLookupFinishedUptime: TimeInterval,
        resourceLookupElapsedMilliseconds: Double,
        assetPrepareElapsedMilliseconds: Double,
        finishedUptime: TimeInterval
    ) {
        AutomationLogger.shared.log(
            "photo_library_playback_asset_load",
            fields: [
                "authorization_elapsed_ms": .double(
                    milliseconds(loadStartedUptime, authorizationFinishedUptime)
                ),
                "asset_lookup_elapsed_ms": .double(
                    milliseconds(authorizationFinishedUptime, assetLookupFinishedUptime)
                ),
                "resource_lookup_elapsed_ms": .double(resourceLookupElapsedMilliseconds),
                "asset_prepare_elapsed_ms": .double(assetPrepareElapsedMilliseconds),
                "total_elapsed_ms": .double(
                    milliseconds(loadStartedUptime, finishedUptime)
                ),
                "cache_hit": .bool(cacheHit),
                "in_flight_reuse": .bool(inFlightReuse),
                "reuse_source": .string(reuseSource),
                "preferred_delivery_mode_raw": .int(
                    preferredDeliveryModeRaw ?? preferredDeliveryMode?.rawValue ?? -1
                ),
                "status": .string("ok")
            ]
        )
    }

    private static func milliseconds(_ start: TimeInterval, _ end: TimeInterval) -> Double {
        max(0, end - start) * 1_000
    }

    static func displayName(for asset: PHAsset) -> String {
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
