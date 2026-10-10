import Foundation

/// Keeps one prepared model and coalesces concurrent loads of the same path.
/// Clearing a path also invalidates its pending generation, so an old load
/// cannot repopulate the cache after deletion or a memory-pressure release.
actor SpeechRuntimePreparedModelCache<Resource: Sendable> {
    struct Acquisition: Sendable {
        let resource: Resource
        let cacheHit: Bool
        let joinedInFlight: Bool
    }

    private struct Pending: Sendable {
        let id: UUID
        let task: Task<Resource, Error>
        var waiterIDs: Set<UUID>
    }

    private var cached: (key: String, resource: Resource)?
    private var pending: [String: Pending] = [:]
    private var generations: [String: UUID] = [:]
    private var epoch = UUID()

    func acquire(
        key: String,
        load: @escaping @Sendable () async throws -> Resource
    ) async throws -> Acquisition {
        try Task.checkCancellation()
        if let cached, cached.key == key {
            return Acquisition(resource: cached.resource, cacheHit: true, joinedInFlight: false)
        }
        let currentEpoch = epoch
        let generation = generations[key] ?? UUID()
        generations[key] = generation
        let joined = pending[key] != nil
        let waiterID = UUID()
        let entry: Pending
        if var existing = pending[key] {
            existing.waiterIDs.insert(waiterID)
            pending[key] = existing
            entry = existing
        } else {
            let task = Task {
                try Task.checkCancellation()
                let resource = try await load()
                try Task.checkCancellation()
                return resource
            }
            entry = Pending(id: UUID(), task: task, waiterIDs: [waiterID])
            pending[key] = entry
        }
        defer {
            removeWaiter(key: key, pendingID: entry.id, waiterID: waiterID)
        }
        return try await withTaskCancellationHandler {
            let resource = try await entry.task.value
            try Task.checkCancellation()
            guard epoch == currentEpoch, generations[key] == generation else {
                throw CancellationError()
            }
            cached = (key, resource)
            return Acquisition(resource: resource, cacheHit: false, joinedInFlight: joined)
        } onCancel: {
            Task { await self.removeWaiter(key: key, pendingID: entry.id, waiterID: waiterID) }
        }
    }

    private func removeWaiter(key: String, pendingID: UUID, waiterID: UUID) {
        guard var entry = pending[key], entry.id == pendingID else { return }
        entry.waiterIDs.remove(waiterID)
        if entry.waiterIDs.isEmpty {
            pending.removeValue(forKey: key)
            // Preserve another request's load, but propagate cancellation when
            // the last owner expires/cancels instead of orphaning Core ML work.
            entry.task.cancel()
        } else {
            pending[key] = entry
        }
    }

    @discardableResult
    func invalidate(key: String? = nil) -> Bool {
        if let key {
            let existed = cached?.key == key || pending[key] != nil
            generations[key] = UUID()
            pending.removeValue(forKey: key)?.task.cancel()
            if cached?.key == key { cached = nil }
            return existed
        }
        let existed = cached != nil || !pending.isEmpty
        epoch = UUID()
        generations.removeAll()
        for entry in pending.values { entry.task.cancel() }
        pending.removeAll()
        cached = nil
        return existed
    }

    func pendingWaiterCount(for key: String) -> Int {
        pending[key]?.waiterIDs.count ?? 0
    }
}
