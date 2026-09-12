import Foundation

/// Resident registry of source-domain captions, keyed by the canonical media
/// identity — the caption counterpart of `NLEWaveformSourcePeakStore`.
///
/// The key is deliberately the SAME string the waveform store uses
/// (`NLEWaveformSourceIdentity`: Photos identity or canonical file identity),
/// never a cut list. One media identity therefore addresses one waveform domain
/// and one caption domain, and a trim that cannot invalidate the peaks cannot
/// invalidate the captions either.
///
/// Everything the editor needs while editing lives here: raw captions, the
/// user's revision overlay, and the resolved source-domain caption list. The
/// resolution is cached per source and invalidated on any mutation, so the
/// per-frame projection path never re-walks the overlay and never touches disk.
@MainActor
final class NLESourceSubtitleStore {
    /// Captions are two to three orders of magnitude smaller than peaks
    /// (~256 KB vs ~700 KB for a 30-minute source, and captions compress to a
    /// handful of arrays), so this bound is set by how many sources one project
    /// realistically references rather than by memory pressure.
    static let maximumDomainCount = 8

    private(set) var domains: [String: NLESourceSubtitleDomain] = [:]
    /// Overlays are the user's own edits and are never evicted: dropping one
    /// would silently discard editing effort the raw layer cannot reproduce.
    private(set) var overlays: [String: NLESourceSubtitleOverlay] = [:]
    private var accessOrder: [String] = []
    private var resolvedCache: [String: [NLEResolvedSourceSubtitle]] = [:]
    /// `projectPath|sourceKey` pairs already persisted at their current content,
    /// a pure I/O dedupe — correctness never depends on it because the bundle
    /// save is idempotent.
    private var persistedDomainPairs: Set<String> = []
    private var persistedOverlayPairs: Set<String> = []
    private var overlayPersistenceTasks: [String: (id: UUID, task: Task<Void, Never>)] = [:]
    private var persistenceSessionID = UUID()

    // MARK: - Raw domain

    func domain(for key: String) -> NLESourceSubtitleDomain? {
        guard let domain = domains[key] else { return nil }
        touch(key)
        return domain
    }

    /// Merges newly recognized (or newly imported) captions into the resident
    /// domain, applying the fail-closed seam rule in `NLESourceSubtitleDomain`.
    @discardableResult
    func promote(
        _ incoming: NLESourceSubtitleDomain,
        for key: String
    ) -> NLESourceSubtitleDomain.PromotionOutcome {
        guard !key.isEmpty else {
            return .ignored(reason: "empty_key")
        }
        let (merged, outcome) = NLESourceSubtitleDomain.merging(
            existing: domains[key],
            incoming: incoming
        )
        if case .ignored = outcome {
            return outcome
        }
        domains[key] = merged
        resolvedCache.removeValue(forKey: key)
        unmarkDomainPersisted(sourceKey: key)
        touch(key)
        while accessOrder.count > Self.maximumDomainCount {
            let evicted = accessOrder.removeFirst()
            domains.removeValue(forKey: evicted)
            resolvedCache.removeValue(forKey: evicted)
        }
        return outcome
    }

    // MARK: - Revision overlay

    func overlay(for key: String) -> NLESourceSubtitleOverlay {
        overlays[key] ?? .empty
    }

    /// The single write seam for user edits. Every caption mutation the editor
    /// performs must land here in SOURCE frames — that is what makes the edit
    /// survive a re-trim, a reorder and a reopen.
    func updateOverlay(
        for key: String,
        _ transform: (NLESourceSubtitleOverlay) -> NLESourceSubtitleOverlay
    ) {
        guard !key.isEmpty else { return }
        let updated = transform(overlay(for: key))
        guard updated != overlays[key] else { return }
        overlays[key] = updated
        resolvedCache.removeValue(forKey: key)
        unmarkOverlayPersisted(sourceKey: key)
    }

    func setOverlay(_ overlay: NLESourceSubtitleOverlay, for key: String) {
        updateOverlay(for: key) { _ in overlay }
    }

    // MARK: - Resolution

    /// Raw + overlay, resolved by the owner's priority rule and memoized.
    func resolved(for key: String) -> [NLEResolvedSourceSubtitle] {
        if let cached = resolvedCache[key] {
            return cached
        }
        let resolved = NLESourceSubtitleResolver.resolve(
            domain: domains[key],
            overlay: overlay(for: key)
        )
        resolvedCache[key] = resolved
        return resolved
    }

    // MARK: - Persistence bookkeeping

    func markDomainPersisted(projectPath: String, sourceKey: String) {
        persistedDomainPairs.insert("\(projectPath)|\(sourceKey)")
    }

    func isDomainPersisted(projectPath: String, sourceKey: String) -> Bool {
        persistedDomainPairs.contains("\(projectPath)|\(sourceKey)")
    }

    func markOverlayPersisted(projectPath: String, sourceKey: String) {
        persistedOverlayPairs.insert("\(projectPath)|\(sourceKey)")
    }

    func isOverlayPersisted(projectPath: String, sourceKey: String) -> Bool {
        persistedOverlayPairs.contains("\(projectPath)|\(sourceKey)")
    }

    /// Order writes to one project/source and acknowledge only the saved value.
    /// The writer stays outside this resident store; its task includes disk
    /// completion so an older write cannot overtake a newer revision.
    @discardableResult
    func persistOverlay(
        _ overlay: NLESourceSubtitleOverlay,
        projectPath: String,
        sourceKey: String,
        write: @escaping @Sendable () async -> Bool
    ) -> Task<Void, Never> {
        let pair = "\(projectPath)|\(sourceKey)"
        let predecessor = overlayPersistenceTasks[pair]?.task
        let requestID = UUID()
        let sessionID = persistenceSessionID
        let task = Task { [weak self] in
            await predecessor?.value
            guard let self else { return }
            defer {
                if self.overlayPersistenceTasks[pair]?.id == requestID {
                    self.overlayPersistenceTasks.removeValue(forKey: pair)
                }
            }
            guard !Task.isCancelled, self.persistenceSessionID == sessionID,
                  self.overlays[sourceKey] == overlay else { return }
            let saved = await write()
            guard saved, !Task.isCancelled, self.persistenceSessionID == sessionID,
                  self.overlays[sourceKey] == overlay else { return }
            self.markOverlayPersisted(projectPath: projectPath, sourceKey: sourceKey)
        }
        overlayPersistenceTasks[pair] = (requestID, task)
        return task
    }

    func removeAll() {
        persistenceSessionID = UUID()
        // Keep the chains until in-flight disk writes drain, including when the
        // same project is reopened immediately. Their completions cannot mark
        // the new session clean.
        for pending in overlayPersistenceTasks.values { pending.task.cancel() }
        domains.removeAll()
        overlays.removeAll()
        accessOrder.removeAll()
        resolvedCache.removeAll()
        persistedDomainPairs.removeAll()
        persistedOverlayPairs.removeAll()
    }

    private func unmarkDomainPersisted(sourceKey: String) {
        persistedDomainPairs = persistedDomainPairs.filter { !$0.hasSuffix("|\(sourceKey)") }
    }

    private func unmarkOverlayPersisted(sourceKey: String) {
        persistedOverlayPairs = persistedOverlayPairs.filter { !$0.hasSuffix("|\(sourceKey)") }
    }

    private func touch(_ key: String) {
        accessOrder.removeAll { $0 == key }
        accessOrder.append(key)
    }
}
