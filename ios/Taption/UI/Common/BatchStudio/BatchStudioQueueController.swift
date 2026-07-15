import Foundation
import SwiftUI

/// Placeholder pipeline used until the production `ContentViewModel` bridge is
/// wired. Every item fails with a clear reason, so a mis-wired build is obvious
/// on device rather than silently doing nothing.
struct BatchStudioUnwiredPipeline: BatchStudioPipeline {
    struct NotWiredError: LocalizedError {
        var errorDescription: String? { "Batch pipeline not wired" }
    }

    func process(
        _ sourceURL: URL,
        options: BatchStudioProcessingOptions,
        onProgress: @escaping @Sendable (Double) -> Void
    ) async throws -> BatchStudioItemOutcome {
        throw NotWiredError()
    }
}

/// Main-actor bridge between the `BatchStudioQueue` actor engine and SwiftUI.
///
/// Owns the engine, mirrors its Sendable snapshots into a `@Published` property
/// the `.batchQueue` panel observes, and translates UI intents (open folder,
/// Start All, Stop, toggle selection) plus app-lifecycle signals (background →
/// finish-then-pause, foreground → resume) into engine calls.
@MainActor
final class BatchStudioQueueController: ObservableObject {
    @Published private(set) var snapshot: BatchStudioQueueSnapshot = .empty

    /// The queue is "active" (batch mode) once a folder has been opened. Drives
    /// the auto-subtitle menu's "Start All" enablement.
    var isBatchModeActive: Bool { snapshot.folderName != nil }

    var isRunning: Bool { snapshot.isRunning }

    private let queue: BatchStudioQueue
    private var options: BatchStudioProcessingOptions
    /// Held security-scoped folder access, released when batch mode closes.
    private var accessedFolderURL: URL?

    init(
        pipeline: BatchStudioPipeline = BatchStudioUnwiredPipeline(),
        environment: BatchStudioSystemEnvironment = BatchStudioQueueController.defaultEnvironment(),
        exportsSubtitleVideo: Bool = false
    ) {
        self.queue = BatchStudioQueue(pipeline: pipeline, environment: environment)
        self.options = BatchStudioProcessingOptions(exportsSubtitleVideo: exportsSubtitleVideo)
        Task { [weak self] in
            await self?.installObserver()
        }
    }

    private static func defaultEnvironment() -> BatchStudioSystemEnvironment {
        #if canImport(UIKit)
        return LiveBatchStudioSystemEnvironment()
        #else
        return BatchStudioUnwiredEnvironment()
        #endif
    }

    private func installObserver() async {
        await queue.setObserver { [weak self] snapshot in
            Task { @MainActor in self?.snapshot = snapshot }
        }
    }

    /// Whether to also render a subtitle video per item (inherits the editor's
    /// export setting). Update before a run.
    func setExportsSubtitleVideo(_ enabled: Bool) {
        options = BatchStudioProcessingOptions(exportsSubtitleVideo: enabled)
    }

    // MARK: - Folder

    /// Opens `folderURL` (from the folder document picker), scans it, and enters
    /// batch mode. Security-scoped access is held until `closeBatchMode()`.
    func openFolder(_ folderURL: URL) {
        releaseFolderAccess()
        if folderURL.startAccessingSecurityScopedResource() {
            accessedFolderURL = folderURL
        }
        Task { await queue.openFolder(folderURL) }
    }

    func closeBatchMode() {
        Task { await queue.cancel() }
        releaseFolderAccess()
    }

    private func releaseFolderAccess() {
        accessedFolderURL?.stopAccessingSecurityScopedResource()
        accessedFolderURL = nil
    }

    // MARK: - Selection

    func setSelection(id: UUID, isSelected: Bool) {
        Task { await queue.setSelection(id: id, isSelected: isSelected) }
    }

    func setAllSelected(_ isSelected: Bool) {
        Task { await queue.setAllSelected(isSelected) }
    }

    // MARK: - Run

    /// Starts the whole queue. The engine validates the start policy; a returned
    /// block reason (e.g. not charging) is published for the panel to surface.
    func startAll() {
        Task { [options] in
            _ = await queue.startAll(options: options)
        }
    }

    func stop() {
        Task { await queue.cancel() }
    }

    // MARK: - App lifecycle

    /// App entered background: finish the current item, then pause (resumable).
    func handleEnteredBackground() {
        Task { await queue.requestBackgroundPauseAfterCurrentItem() }
    }

    /// App returned to foreground: resume if the last stop was a background pause.
    func handleBecameActive() {
        guard snapshot.lastStopReason?.isResumablePause == true, !snapshot.isRunning else { return }
        startAll()
    }
}

#if !canImport(UIKit)
/// Non-UIKit fallback so the controller compiles on platforms without UIKit.
private struct BatchStudioUnwiredEnvironment: BatchStudioSystemEnvironment {
    func powerSnapshot() async -> BatchStudioPowerSnapshot { .unknown }
    func setKeepAwake(_ enabled: Bool) async {}
}
#endif
