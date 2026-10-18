import AVFoundation
import Foundation
import TaptionFileSupportKit

/// Transient, revocable cache for one Start intent. Native project proofs remain
/// authoritative; immutable cut-input copies and metadata are only derivatives.
@MainActor
final class BatchCaptionQueueOutputPreparationSession {
    typealias Child = CollectionCutExportCoordinator.PreparedChild
    struct Identity: Equatable {
        let jobID: UUID
        let item: BatchCaptionQueueItem
        let projectURL: URL
        let proofs: [String: BatchCaptionQueueFileProof]

        /// A `.finalier` package URL gains a trailing slash once the directory
        /// exists (`appendingPathComponent` stats it), so the same package has two
        /// URL spellings. Identity is the path, never the spelling.
        static func == (lhs: Identity, rhs: Identity) -> Bool {
            lhs.jobID == rhs.jobID && lhs.item == rhs.item && lhs.proofs == rhs.proofs
                && lhs.projectURL.standardizedFileURL.path == rhs.projectURL.standardizedFileURL.path
        }
    }
    private struct Entry {
        let identity: Identity
        let snapshot: URL
        var child: Child?
        var subtitleOnly: Bool?
        var media: [String: String] = [:]
        var retainedAccess: [URL] = []
    }
    private var entries: [UUID: Entry] = [:]
    private var recency: [UUID] = []
    private let capacity: Int
    private var prefetchID: UUID?
    private var prefetchTask: Task<Void, Never>?
    private(set) var isActive = true
    private(set) var preparedHits = 0
    private(set) var snapshotHits = 0

    init(capacity: Int = 32) { self.capacity = max(1, capacity) }

    /// Speculate only one native input copy. No player, waveform or encoder work
    /// runs here; the actual preparation still validates identity before reuse.
    func prefetch(itemID: UUID, prepare: @escaping @MainActor () async throws -> Void) {
        guard isActive, prefetchID != itemID else { return }
        prefetchTask?.cancel()
        prefetchID = itemID
        prefetchTask = Task { @MainActor in
            do { try Task.checkCancellation(); try await prepare() }
            catch is CancellationError { }
            catch {
                AutomationLogger.shared.log("caption_queue_output_prefetch_failed", fields: [
                    "item_id": .string(itemID.uuidString), "error": .string(error.localizedDescription)
                ])
            }
        }
    }

    func waitForPrefetch(itemID: UUID) async throws {
        try requireActive()
        guard prefetchID == itemID, let task = prefetchTask else { return }
        await withTaskCancellationHandler(operation: { await task.value }, onCancel: { task.cancel() })
        try requireActive()
        if prefetchID == itemID { prefetchTask = nil; prefetchID = nil }
    }

    func snapshot(for identity: Identity) throws -> URL? {
        try requireActive()
        guard let entry = matching(identity) else { return nil }
        snapshotHits += 1
        return entry.snapshot
    }

    func storeSnapshot(_ snapshot: URL, identity: Identity) throws {
        try requireActive()
        remove(identity.item.id)
        entries[identity.item.id] = .init(identity: identity, snapshot: snapshot)
        touch(identity.item.id)
        while entries.count > capacity, let oldest = recency.first { remove(oldest) }
    }

    func prepared(for identity: Identity, subtitleOnly: Bool) throws -> Child? {
        try requireActive()
        guard let entry = matching(identity), entry.subtitleOnly == subtitleOnly,
              let child = entry.child, let current = Self.mediaIdentity(child),
              current == entry.media else { return nil }
        preparedHits += 1
        return child.withAccessURLs(child.accessURLs.filter { $0.startAccessingSecurityScopedResource() })
    }

    func storePrepared(_ child: Child, identity: Identity, subtitleOnly: Bool) throws {
        try requireActive()
        guard var entry = matching(identity), let media = Self.mediaIdentity(child),
              child.subtitles.count <= 10_000, child.clips.count <= 512 else { return }
        let others = entries.filter { $0.key != identity.item.id }.values.compactMap(\.child)
        guard others.reduce(child.subtitles.count, { $0 + $1.subtitles.count }) <= 20_000,
              others.reduce(child.assets.count, { $0 + $1.assets.count }) <= 64,
              others.reduce(child.clips.count, { $0 + $1.clips.count }) <= 2_048 else { return }
        // Photos and arbitrary compositions are not retained as cache hits.
        let retained = child.accessURLs.filter { $0.startAccessingSecurityScopedResource() }
        entry.retainedAccess.forEach { $0.stopAccessingSecurityScopedResource() }
        entry.child = child
        entry.subtitleOnly = subtitleOnly
        entry.media = media
        entry.retainedAccess = retained
        entries[identity.item.id] = entry
    }

    func invalidate() {
        isActive = false
        prefetchTask?.cancel()
        prefetchTask = nil
        prefetchID = nil
        for id in Array(entries.keys) { remove(id) }
    }

    private func requireActive() throws {
        try Task.checkCancellation()
        guard isActive else { throw CancellationError() }
    }

    private func matching(_ identity: Identity) -> Entry? {
        guard let entry = entries[identity.item.id] else { return nil }
        guard entry.identity == identity else { remove(identity.item.id); return nil }
        touch(identity.item.id)
        return entry
    }

    private func touch(_ id: UUID) {
        recency.removeAll { $0 == id }
        recency.append(id)
    }

    private func remove(_ id: UUID) {
        entries.removeValue(forKey: id)?.retainedAccess.forEach { $0.stopAccessingSecurityScopedResource() }
        recency.removeAll { $0 == id }
    }

    private static func mediaIdentity(_ child: Child) -> [String: String]? {
        var result: [String: String] = [:]
        for asset in child.assets {
            guard let url = (asset as? AVURLAsset)?.url,
                  let stamp = try? TaptionFileChangeStamp.read(at: url) else { return nil }
            // URL resourceValues may retain a prior stat across an in-place edit.
            // A fresh filesystem lookup must see the source change immediately.
            result[url.resolvingSymlinksInPath().path] = stamp.token
        }
        return result
    }
}

extension CollectionCutExportCoordinator.PreparedChild {
    func withAccessURLs(_ urls: [URL]) -> Self {
        .init(id: id, name: name, clips: clips, assets: assets, cues: cues, subtitles: subtitles,
            fps: fps, outputFPS: outputFPS, sourceSize: sourceSize, accessURLs: urls,
            subtitleStyle: subtitleStyle, videoCanvas: videoCanvas)
    }
}
