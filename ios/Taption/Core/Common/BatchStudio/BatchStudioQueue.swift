import Foundation

/// The Batch Studio queue engine.
///
/// Owns everything device-independent about a batch run: the opened folder's
/// security-scoped bookmark, the scanned item list and its state machine, the
/// checkbox selection, and the run policy (power-required-to-start,
/// low-battery-stop, keep-awake, background finish-then-pause). It drives a
/// `BatchStudioPipeline` per item and publishes immutable `snapshot`s to a
/// single observer (the `@MainActor` UI controller).
///
/// It is an `actor`, so all mutation is serialized off the main thread; the UI
/// only ever sees Sendable snapshots. Security-scoped folder access is started
/// and stopped by the caller (UI) around the queue's lifetime — the engine only
/// reads directory contents while that access is held.
actor BatchStudioQueue {
    private var items: [BatchStudioItem] = []
    private var folderURL: URL?
    private var folderName: String?
    private var isRunning = false
    private var currentItemID: UUID?
    private var lastStopReason: BatchStudioStopReason?

    /// Set when a stop/pause is requested mid-run; consumed at the next item
    /// boundary so the current item always finishes first.
    private var cancelRequested = false
    private var backgroundPauseRequested = false

    private let pipeline: BatchStudioPipeline
    private let environment: BatchStudioSystemEnvironment
    private let bookmarkStore: CompanionFolderAccessStore
    private var observer: (@Sendable (BatchStudioQueueSnapshot) -> Void)?

    /// A dedicated bookmark storage key so Batch Studio's single working folder
    /// does not collide with the companion-folder access list.
    static let bookmarkStorageKey = "taption.batch_studio_folder.v1"

    init(
        pipeline: BatchStudioPipeline,
        environment: BatchStudioSystemEnvironment,
        bookmarkStore: CompanionFolderAccessStore = CompanionFolderAccessStore(
            storageKey: BatchStudioQueue.bookmarkStorageKey,
            limit: 1
        )
    ) {
        self.pipeline = pipeline
        self.environment = environment
        self.bookmarkStore = bookmarkStore
    }

    // MARK: - Observation

    func setObserver(_ observer: (@Sendable (BatchStudioQueueSnapshot) -> Void)?) {
        self.observer = observer
        emit()
    }

    func snapshot() -> BatchStudioQueueSnapshot { snapshotValue() }

    // MARK: - Folder + scan

    /// Persists a security-scoped bookmark for `folderURL` and scans it into
    /// queue items. The caller must already hold security-scoped access to the
    /// folder. Returns the resulting snapshot.
    @discardableResult
    func openFolder(_ folderURL: URL) -> BatchStudioQueueSnapshot {
        bookmarkStore.recordFolder(url: folderURL)
        let scanned = BatchStudioMediaScanner.scanFolder(folderURL)
        self.folderURL = folderURL
        self.folderName = folderURL.lastPathComponent
        self.items = scanned
        self.lastStopReason = nil
        return emit()
    }

    /// Test/UI seam: install a pre-scanned item list without touching disk.
    @discardableResult
    func setItems(
        _ items: [BatchStudioItem],
        folderName: String? = nil
    ) -> BatchStudioQueueSnapshot {
        self.items = items
        if let folderName { self.folderName = folderName }
        return emit()
    }

    // MARK: - Selection

    @discardableResult
    func setSelection(id: UUID, isSelected: Bool) -> BatchStudioQueueSnapshot {
        guard !isRunning, let index = indexOf(id) else { return snapshotValue() }
        items[index].isSelected = isSelected
        return emit()
    }

    @discardableResult
    func setAllSelected(_ isSelected: Bool) -> BatchStudioQueueSnapshot {
        guard !isRunning else { return snapshotValue() }
        for index in items.indices where !items[index].state.isTerminalCompleted {
            items[index].isSelected = isSelected
        }
        return emit()
    }

    // MARK: - Lifecycle signals

    /// App backgrounded: finish the current item, then pause (resumable).
    func requestBackgroundPauseAfterCurrentItem() {
        guard isRunning else { return }
        backgroundPauseRequested = true
    }

    /// Owner cancel: finish the current item, then stop.
    func cancel() {
        guard isRunning else { return }
        cancelRequested = true
    }

    // MARK: - Run

    /// Validates the start policy and, if allowed, runs every runnable item in
    /// order. Returns a block reason when the run cannot start (nil = it ran).
    /// Resuming after a background pause is just calling this again: already-
    /// completed items are no longer runnable, so it continues where it left off.
    @discardableResult
    func startAll(options: BatchStudioProcessingOptions) async -> BatchStudioStartBlockReason? {
        let power = await environment.powerSnapshot()
        let runnableCount = items.filter(\.isRunnable).count
        if let block = BatchStudioPolicy.startBlockReason(
            isPowerConnected: power.isPowerConnected,
            hasFolder: folderURL != nil || !items.isEmpty,
            runnableItemCount: runnableCount,
            isRunning: isRunning
        ) {
            return block
        }

        isRunning = true
        cancelRequested = false
        backgroundPauseRequested = false
        lastStopReason = nil
        await environment.setKeepAwake(true)
        emit()

        for index in items.indices {
            guard items[index].isRunnable else { continue }

            // Boundary policy: decide before starting each item whether the
            // previous item was the last one we should run.
            let boundaryPower = await environment.powerSnapshot()
            if let stop = BatchStudioPolicy.stopReasonAfterCurrentItem(
                isCancelled: cancelRequested,
                hasEnteredBackground: backgroundPauseRequested,
                isPowerConnected: boundaryPower.isPowerConnected,
                batteryLevel: boundaryPower.batteryLevel
            ) {
                lastStopReason = stop
                break
            }

            let id = items[index].id
            let sourceURL = items[index].sourceURL
            currentItemID = id
            items[index].state = .inProgress
            items[index].progress = 0
            emit()

            do {
                let outcome = try await pipeline.process(
                    sourceURL,
                    options: options,
                    onProgress: { [weak self] fraction in
                        Task { await self?.updateProgress(id: id, fraction: fraction) }
                    }
                )
                if let idx = indexOf(id) {
                    items[idx].state = .completed
                    items[idx].progress = 1
                    _ = outcome
                }
            } catch is CancellationError {
                if let idx = indexOf(id) {
                    items[idx].state = .pending
                    items[idx].progress = 0
                }
                lastStopReason = .cancelled
                currentItemID = nil
                emit()
                break
            } catch {
                if let idx = indexOf(id) {
                    items[idx].state = .failed(reason: Self.shortReason(from: error))
                    items[idx].progress = 0
                }
            }
            currentItemID = nil
            emit()
        }

        if lastStopReason == nil {
            lastStopReason = .completedAll
        }
        isRunning = false
        currentItemID = nil
        await environment.setKeepAwake(false)
        emit()
        return nil
    }

    // MARK: - Internals

    private func updateProgress(id: UUID, fraction: Double) {
        guard let index = indexOf(id), items[index].state == .inProgress else { return }
        items[index].progress = min(1, max(0, fraction))
        emit()
    }

    private func indexOf(_ id: UUID) -> Int? {
        items.firstIndex { $0.id == id }
    }

    private func snapshotValue() -> BatchStudioQueueSnapshot {
        BatchStudioQueueSnapshot(
            items: items,
            isRunning: isRunning,
            currentItemID: currentItemID,
            lastStopReason: lastStopReason,
            folderName: folderName
        )
    }

    @discardableResult
    private func emit() -> BatchStudioQueueSnapshot {
        let snapshot = snapshotValue()
        observer?(snapshot)
        return snapshot
    }

    /// A short, single-line failure reason for the table's status column.
    private static func shortReason(from error: Error) -> String {
        let description = (error as? LocalizedError)?.errorDescription
            ?? String(describing: error)
        let firstLine = description.split(whereSeparator: \.isNewline).first.map(String.init)
            ?? description
        return String(firstLine.prefix(120))
    }
}

private extension BatchStudioItemState {
    /// `setAllSelected` should not re-check an already-completed item.
    var isTerminalCompleted: Bool { self == .completed }
}
