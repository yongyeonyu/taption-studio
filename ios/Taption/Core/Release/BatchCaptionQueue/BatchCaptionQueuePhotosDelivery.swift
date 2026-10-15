import CryptoKit
import TaptionFileSupportKit
import Foundation
import Photos

nonisolated enum BatchCaptionQueuePhotosDelivery {
    /// Explicit exports verify the saved resource by reading it back. Resolve
    /// that permission before creating an asset; add-only access would allow a
    /// save that the verifier must then report as a failure.
    static func ensureReadWriteAccess(
        authorizationStatus: () -> PHAuthorizationStatus = {
            PHPhotoLibrary.authorizationStatus(for: .readWrite)
        },
        requestAuthorization: () async -> PHAuthorizationStatus = {
            await PHPhotoLibrary.requestAuthorization(for: .readWrite)
        }
    ) async throws {
        let current = authorizationStatus()
        let resolved = current == .notDetermined ? await requestAuthorization() : current
        guard resolved == .authorized || resolved == .limited else {
            throw BatchCaptionQueueError.accessExpired
        }
    }

    static func existingNames() throws -> Set<String> {
        let status = PHPhotoLibrary.authorizationStatus(for: .readWrite)
        guard status == .authorized || status == .limited else { throw BatchCaptionQueueError.accessExpired }
        var names = Set<String>()
        PHAsset.fetchAssets(with: .video, options: nil).enumerateObjects { asset, _, _ in
            for resource in PHAssetResource.assetResources(for: asset) where resource.type == .video || resource.type == .fullSizeVideo {
                names.insert(resource.originalFilename)
            }
        }
        return names
    }

    /// A journaled identifier belongs to this item. Without that receipt, only
    /// an exact original-resource hash can resolve an interrupted Photos save.
    static func reconcile(identifier: String?, filename: String, proof: BatchCaptionQueueFileProof) async throws -> String? {
        let status = PHPhotoLibrary.authorizationStatus(for: .readWrite)
        guard status == .authorized || status == .limited else { throw BatchCaptionQueueError.ambiguousDelivery }
        if let identifier,
           let asset = PHAsset.fetchAssets(withLocalIdentifiers: [identifier], options: nil).firstObject,
           let resource = PHAssetResource.assetResources(for: asset).first(where: {
               ($0.type == .video || $0.type == .fullSizeVideo) && $0.originalFilename == filename
           }) {
            guard try await resourceProof(resource) == proof else { throw BatchCaptionQueueError.invalidSnapshot }
            return identifier
        }
        var candidates: [(String, PHAssetResource)] = []
        PHAsset.fetchAssets(with: .video, options: nil).enumerateObjects { asset, _, _ in
            if let resource = PHAssetResource.assetResources(for: asset).first(where: {
                ($0.type == .video || $0.type == .fullSizeVideo) && $0.originalFilename == filename
            }) {
                candidates.append((asset.localIdentifier, resource))
            }
        }
        var matches: [String] = []
        for (id, resource) in candidates {
            try Task.checkCancellation()
            if try await resourceProof(resource) == proof { matches.append(id) }
        }
        guard matches.count <= 1 else { throw BatchCaptionQueueError.ambiguousDelivery }
        if let match = matches.first { return match }
        // A limited library cannot establish that an earlier output is absent.
        guard status == .authorized else { throw BatchCaptionQueueError.ambiguousDelivery }
        return nil
    }

    private static func resourceProof(_ resource: PHAssetResource) async throws -> BatchCaptionQueueFileProof {
        let accumulator = ResourceHash()
        let options = PHAssetResourceRequestOptions()
        options.isNetworkAccessAllowed = true
        return try await withTaskCancellationHandler(operation: {
            try await withCheckedThrowingContinuation { continuation in
                guard accumulator.start(continuation) else { return }
                let id = PHAssetResourceManager.default().requestData(for: resource, options: options,
                    dataReceivedHandler: { accumulator.append($0) },
                    completionHandler: { accumulator.complete(error: $0) })
                accumulator.setRequestID(id)
            }
        }, onCancel: { accumulator.cancel() })
    }

    private final class ResourceHash: @unchecked Sendable {
        private let lock = NSLock()
        private var hash = SHA256()
        private var count: Int64 = 0
        private var continuation: CheckedContinuation<BatchCaptionQueueFileProof, Error>?
        private var requestID: PHAssetResourceDataRequestID?
        private var cancelled = false
        func start(_ continuation: CheckedContinuation<BatchCaptionQueueFileProof, Error>) -> Bool {
            lock.lock()
            if cancelled {
                lock.unlock()
                continuation.resume(throwing: CancellationError())
                return false
            }
            self.continuation = continuation
            lock.unlock()
            return true
        }
        func setRequestID(_ id: PHAssetResourceDataRequestID) {
            lock.lock()
            requestID = id
            let shouldCancel = cancelled
            lock.unlock()
            if shouldCancel { PHAssetResourceManager.default().cancelDataRequest(id) }
        }
        func append(_ data: Data) {
            lock.lock()
            defer { lock.unlock() }
            guard !cancelled else { return }
            hash.update(data: data)
            count += Int64(data.count)
        }
        func complete(error: Error?) {
            lock.lock()
            let waiter = continuation
            continuation = nil
            let proof = BatchCaptionQueueFileProof(byteCount: count,
                sha256: hash.finalize().map { String(format: "%02x", $0) }.joined())
            lock.unlock()
            if let error { waiter?.resume(throwing: error) }
            else { waiter?.resume(returning: proof) }
        }
        func cancel() {
            lock.lock()
            cancelled = true
            let waiter = continuation
            continuation = nil
            let id = requestID
            lock.unlock()
            if let id { PHAssetResourceManager.default().cancelDataRequest(id) }
            waiter?.resume(throwing: CancellationError())
        }
    }
}
