import AVFoundation
import Combine
import TaptionCoreEngine
import TaptionFileSupportKit
import Foundation
import UIKit

@MainActor
final class CollectionCutExportCoordinator: ObservableObject {
    nonisolated enum Scope: String, Codable, Hashable, Sendable { case individual, combined, both }
    struct PreparedChild {
        let id: UUID
        let name: String
        let clips: [AISSProjectMappedClip]
        let assets: [AVAsset]
        let cues: [SmartCutSubtitleCue]
        let subtitles: [SubtitleSegment]
        let fps: Double
        let outputFPS: Double
        let sourceSize: CGSize
        let accessURLs: [URL]
        /// SUB018: the project's own saved subtitle style and canvas (project
        /// user settings, then the legacy asset state). `nil` only when the
        /// snapshot carries neither; the output coordinator then falls back to
        /// the same defaults the editor would open the project with.
        var subtitleStyle: SubtitleStyleSettings? = nil
        var videoCanvas: VideoCanvasDisplaySettings? = nil
    }
    nonisolated struct Output: Codable, Sendable {
        let childIDs: [UUID]
        let filename: String
        let proof: BatchCaptionQueueFileProof
        let reencoded: Bool
        var subtitleFilename: String?
        var subtitleProof: BatchCaptionQueueFileProof?
        var inputFingerprint: String?
        var photosAssetIdentifier: String?
    }
    nonisolated struct Journal: Codable, Sendable {
        let id: UUID
        let jobID: UUID
        let scope: Scope
        var state: String
        var outputs: [Output] = []
        var error: String?
        var destination: String?
        var resumedRunIDs: [UUID] = []
    }
    nonisolated struct Recovery: Sendable {
        let runID: UUID
        let ancestors: [UUID]
        let output: Output
        let needsSubtitle: Bool
    }
    @Published private(set) var isRunning = false
    @Published private(set) var progress: Double = 0
    private var task: Task<Void, Never>?
    private(set) var activeOperationID: UUID?
    private(set) var activeContinuationLease: ContinuedAnalysisTaskLease?
    private var observers = Set<AnyCancellable>()
    /// THM018: `.critical` keeps the cut export running (no inner pacing knob
    /// exists for passthrough cuts); a sustained critical stretch cancels it
    /// safely, retaining created results and journal records.
    let thermalEscalation = ThermalCancelEscalation()
    private let usesContinuationLease: Bool
    private let continuationCoordinator: ContinuedAnalysisTaskCoordinator
    private let recoveryRootURL: URL
    var pendingScope: Scope?
    var pendingPhotosDelivery = false

    init(usesContinuationLease: Bool = true, recoveryRootURL: URL? = nil,
         continuationCoordinator: ContinuedAnalysisTaskCoordinator = .shared) {
        self.usesContinuationLease = usesContinuationLease
        self.continuationCoordinator = continuationCoordinator
        self.recoveryRootURL = recoveryRootURL ?? FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("CollectionCutExportReceipts", isDirectory: true)
        NotificationCenter.default.publisher(for: .taptionContinuedAnalysisExpired).sink { [weak self] notification in
            guard let self else { return }
            if let sender = notification.object as? ContinuedAnalysisTaskCoordinator,
               sender !== self.continuationCoordinator {
                return
            }
            Task { @MainActor in self.cancel() }
        }.store(in: &observers)
        NotificationCenter.default.publisher(for: UIApplication.didReceiveMemoryWarningNotification).sink { [weak self] _ in
            Task { @MainActor in self?.cancel() }
        }.store(in: &observers)
        NotificationCenter.default.publisher(for: UIApplication.didEnterBackgroundNotification).sink { [weak self] _ in
            Task { @MainActor in
                // A4: cut exports (SmartCut passthrough + CPU compositor fallback)
                // keep running in background without requiring background GPU.
                guard let self, self.isRunning else { return }
                self.continuationCoordinator.logBackgroundGPUState(
                    context: "collection_cut_export_background_continuing"
                )
            }
        }.store(in: &observers)
        NotificationCenter.default.publisher(for: ProcessInfo.thermalStateDidChangeNotification).sink { [weak self] _ in
            Task { @MainActor in
                self?.thermalEscalation.handle(AdaptiveResourceGovernor.shared.currentThermalState)
            }
        }.store(in: &observers)
        thermalEscalation.onCancel = { [weak self] in self?.cancel() }
    }

    func cancel() {
        activeOperationID = nil
        task?.cancel()
    }

    nonisolated static func monotonicActiveProgress(candidate: Double, previous: Double) -> Double {
        TaptionOutputProgressPolicy.active(candidate: candidate, previous: previous)
    }

    nonisolated static func terminalProgress(after previous: Double, succeeded: Bool) -> Double {
        TaptionOutputProgressPolicy.terminal(previous: previous, succeeded: succeeded)
    }

    func publishActiveProgress(_ candidate: Double, operationID: UUID,
                               lease: ContinuedAnalysisTaskLease? = nil) {
        guard activeOperationID == operationID else { return }
        progress = Self.monotonicActiveProgress(candidate: candidate, previous: progress)
        if let lease = lease ?? activeContinuationLease {
            continuationCoordinator.update(.captionQueue, progress: progress, lease: lease)
        }
    }

    private func publishTerminalProgress(succeeded: Bool, operationID: UUID,
                                         lease: ContinuedAnalysisTaskLease?) {
        guard activeOperationID == operationID else { return }
        progress = Self.terminalProgress(after: progress, succeeded: succeeded)
        if let lease {
            continuationCoordinator.update(.captionQueue, progress: progress, lease: lease)
        }
    }

    @discardableResult
    func start(queue: BatchCaptionQueueCoordinator, directory: URL,
               prepare: @escaping @MainActor (BatchCaptionQueueJob, BatchCaptionQueueItem) async throws -> PreparedChild,
               protectEditor: @escaping @MainActor () async throws -> Void,
               canvas: VideoCanvasDisplaySettings,
               completion: @escaping BatchCaptionQueueRunCoordinator.Completion = { _ in }) -> Bool {
        guard !isRunning, let scope = pendingScope, queue.canEditQueue,
              queue.canBeginProcessing() else { return false }
        pendingScope = nil
        let deliversToPhotos = pendingPhotosDelivery
        pendingPhotosDelivery = false
        let job = queue.job
        let items = job.items.filter(\.canOpen)
        guard !items.isEmpty else { return false }
        let id = UUID()
        queue.beginForegroundOpen(id)
        isRunning = true
        progress = 0
        activeOperationID = id
        thermalEscalation.armForNewRun(AdaptiveResourceGovernor.shared.currentThermalState)
        let lease = usesContinuationLease
            ? continuationCoordinator.begin(components: [.captionQueue], requiresGPU: false) : nil
        activeContinuationLease = lease
        task = Task { @MainActor [weak self] in
            guard let self else { return }
            var outcome: Result<Void, Error> = .success(())
            var journal = Journal(id: id, jobID: job.id, scope: scope, state: "running")
            journal.destination = directory.resolvingSymlinksInPath().standardizedFileURL.path
            let journalURL = directory.appendingPathComponent("collection-cut-\(id.uuidString).json")
            let receiptDirectory = self.recoveryRootURL.appendingPathComponent(job.id.uuidString, isDirectory: true)
            let receiptURL = receiptDirectory.appendingPathComponent("\(id.uuidString).json")
            var accessed: [URL] = []
            if directory.startAccessingSecurityScopedResource() { accessed.append(directory) }
            defer {
                accessed.forEach { $0.stopAccessingSecurityScopedResource() }
                queue.finishForegroundOpen(id)
                let succeeded: Bool
                if case .success = outcome, journal.state == "completed" {
                    succeeded = true
                } else {
                    succeeded = false
                }
                self.publishTerminalProgress(succeeded: succeeded, operationID: id, lease: lease)
                if self.activeOperationID == id { self.activeOperationID = nil }
                self.isRunning = false
                self.task = nil
                if let lease {
                    continuationCoordinator.finish(.captionQueue,
                        success: succeeded, lease: lease)
                }
                self.activeContinuationLease = nil
                completion(outcome)
            }
            do {
                if deliversToPhotos { try await BatchCaptionQueuePhotosDelivery.ensureReadWriteAccess() }
                try await protectEditor()
                try await Self.persist(journal, external: journalURL, receipt: receiptURL)
                let priorRuns = try await Self.loadRecoverableRuns(at: receiptDirectory, excluding: id)
                var children: [PreparedChild] = []
                for item in items {
                    try Task.checkCancellation()
                    guard queue.job.id == job.id else { throw CancellationError() }
                    let child = try await prepare(job, item)
                    accessed.append(contentsOf: child.accessURLs)
                    children.append(child)
                }
                let groups = try Self.outputGroups(scope: scope, itemIDs: children.map(\.id))
                let batches = try groups.map { ids in try ids.map { try Self.child($0, in: children) } }
                var recoveredFilenames = Set<String>()
                for (index, batch) in batches.enumerated() {
                    try Task.checkCancellation()
                    let plan = try CollectionCutTimelinePlanner.plan(children: batch.map {
                        .init(id: $0.id, clips: $0.clips, timelineFPS: $0.fps)
                    })
                    var segments: [SmartCutVideoSegment] = []
                    for reference in plan.clips {
                        let child = try Self.child(reference.childID, in: batch)
                        guard let clipIndex = child.clips.firstIndex(where: { $0.id == reference.clipID }),
                              child.assets.indices.contains(clipIndex) else {
                            throw BatchCaptionQueueError.invalidSnapshot
                        }
                        segments.append(.init(asset: child.assets[clipIndex],
                            sourceStart: reference.sourceRange.start, sourceEnd: reference.sourceRange.end,
                            outputStart: reference.outputRange.start, outputEnd: reference.outputRange.end))
                    }
                    let first = batch[0]
                    var cues: [SmartCutSubtitleCue] = []
                    for child in batch {
                        guard let offset = plan.clips.first(where: { $0.childID == child.id })?.outputRange.start,
                              let end = plan.clips.last(where: { $0.childID == child.id })?.outputRange.end else {
                            throw BatchCaptionQueueError.invalidSnapshot
                        }
                        cues += Self.offsetCues(child.cues, duration: CMTimeSubtract(end, offset), offset: offset)
                    }
                    cues = SmartCutSubtitleTrack.normalizedCues(cues, duration: plan.duration)
                    // Recheck source bytes for each output group; cache only repeated clips inside this group.
                    var mediaProofs = TaptionFileProofMemo()
                    let fingerprint = try await Self.inputFingerprint(children: batch,
                        renderSize: canvas.canvasSize(sourceSize: first.sourceSize), cues: cues, mediaProofs: &mediaProofs)
                    let recovered = try await Self.recover(priorRuns: priorRuns, jobID: job.id, scope: scope,
                        directory: directory, childIDs: batch.map(\.id), inputFingerprint: fingerprint,
                        srt: Self.srt(cues), excludingFilenames: recoveredFilenames)
                    if let recovered {
                        recoveredFilenames.insert(recovered.output.filename)
                        journal.outputs.append(recovered.output)
                        if !journal.resumedRunIDs.contains(recovered.runID) { journal.resumedRunIDs.append(recovered.runID) }
                        for ancestor in recovered.ancestors where !journal.resumedRunIDs.contains(ancestor) {
                            journal.resumedRunIDs.append(ancestor)
                        }
                        try await Self.persist(journal, external: journalURL, receipt: receiptURL)
                        if recovered.needsSubtitle {
                            try Task.checkCancellation()
                            try await Self.finishSubtitle(outputIndex: journal.outputs.count - 1,
                                journal: &journal, directory: directory, text: Self.srt(cues))
                            try await Self.persist(journal, external: journalURL, receipt: receiptURL)
                        }
                        self.publishActiveProgress(Double(index + 1) / Double(batches.count),
                            operationID: id, lease: lease)
                        continue
                    }
                    var strategy = CollectionCutVideoExporter.Strategy.smartCut
                    if batch.contains(where: { FrameTimeQuantizer.rate(for: $0.outputFPS) != FrameTimeQuantizer.rate(for: first.outputFPS) }) {
                        strategy = .reencode
                    } else {
                        do { _ = try await SmartCutSourceCatalog.load(segments.map(\.asset)) }
                        catch SmartCutVideoExportError.incompatibleSources(_) { strategy = .reencode }
                    }
                    let result = try await CollectionCutVideoExporter.export(
                        segments: segments, cues: strategy == .smartCut ? cues : [], strategy: strategy,
                        baseName: batch.count == 1 ? first.name : "TaptionCollection",
                        directory: directory, renderSize: canvas.canvasSize(sourceSize: first.sourceSize), fps: first.outputFPS,
                        reportProgress: { [weak self] value in
                            await MainActor.run {
                                self?.publishActiveProgress((Double(index) + value) / Double(batches.count),
                                    operationID: id, lease: lease)
                            }
                        })
                    let proof = try await Task.detached(priority: .utility) {
                        try BatchCaptionQueueStore.proof(at: result.outputURL)
                    }.value
                    journal.outputs.append(.init(childIDs: batch.map(\.id), filename: result.outputURL.lastPathComponent,
                        proof: proof, reencoded: strategy == .reencode, inputFingerprint: fingerprint))
                    try await Self.persist(journal, external: journalURL, receipt: receiptURL)
                    if deliversToPhotos {
                        try Task.checkCancellation()
                        let identifier = try await PhotoLibraryVideoSavePipeline.saveVideo(
                            at: result.outputURL, originalFilename: result.outputURL.lastPathComponent)
                        guard try await BatchCaptionQueuePhotosDelivery.reconcile(identifier: identifier,
                            filename: result.outputURL.lastPathComponent, proof: proof) == identifier else {
                            throw BatchCaptionQueueError.ambiguousDelivery
                        }
                        journal.outputs[journal.outputs.count - 1].photosAssetIdentifier = identifier
                        try await Self.persist(journal, external: journalURL, receipt: receiptURL)
                    }
                    try Task.checkCancellation()
                    try await Self.finishSubtitle(outputIndex: journal.outputs.count - 1,
                        journal: &journal, directory: directory, text: Self.srt(cues))
                    try await Self.persist(journal, external: journalURL, receipt: receiptURL)
                }
                try Task.checkCancellation()
                journal.state = "completed"
            } catch {
                outcome = .failure(error)
                journal.state = error is CancellationError ? "cancelled" : "failed"
                journal.error = String(describing: error)
                queue.message = error is CancellationError ? BatchCaptionQueueStrings.stopped : error.localizedDescription
            }
            do {
                try Task.checkCancellation()
                try await Self.persist(journal, external: journalURL, receipt: receiptURL)
                try Task.checkCancellation()
                if case .success = outcome, journal.state == "completed" {
                    queue.message = BatchCaptionQueueStrings.completed
                }
            } catch {
                outcome = .failure(error)
                let wasCancelled = Task.isCancelled || error is CancellationError
                journal.state = wasCancelled ? "cancelled" : "failed"
                journal.error = error.localizedDescription
                queue.message = wasCancelled ? BatchCaptionQueueStrings.stopped : error.localizedDescription
                if wasCancelled { try? await Self.persist(journal, external: journalURL, receipt: receiptURL) }
            }
        }
        return true
    }

    static func loadRecoverableRuns(at directory: URL, excluding id: UUID) async throws -> [Journal] {
        try await utility {
            guard FileManager.default.fileExists(atPath: directory.path) else { return [] }
            var runs: [Journal] = []
            for url in try FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil) {
                try Task.checkCancellation()
                guard url.pathExtension == "json", UUID(uuidString: url.deletingPathExtension().lastPathComponent) != id,
                      !((try? url.resourceValues(forKeys: [.isSymbolicLinkKey]).isSymbolicLink) ?? true),
                      let run = try? TaptionJSONFileStore.read(Journal.self, from: url, maximumBytes: 2_000_000),
                      UUID(uuidString: url.deletingPathExtension().lastPathComponent) == run.id else { continue }
                runs.append(run)
            }
            let consumed = Set(runs.filter { $0.state == "completed" }.flatMap(\.resumedRunIDs))
            let completedKeys = Set(runs.filter { $0.state == "completed" }.flatMap { run in
                run.outputs.compactMap { recoveryKey(run: run, output: $0) }
            })
            return runs.filter { ["running", "failed", "cancelled"].contains($0.state) && !consumed.contains($0.id) }
                .map { run in
                    var pending = run
                    pending.outputs = run.outputs.filter { output in
                        guard let key = recoveryKey(run: run, output: output) else { return false }
                        return !completedKeys.contains(key)
                    }
                    return pending
                }.filter { !$0.outputs.isEmpty }
        }
    }
    private nonisolated struct RecoveryKey: Hashable {
        let jobID: UUID
        let scope: Scope
        let destination: String
        let childIDs: [UUID]
        let fingerprint: String
    }
    private nonisolated static func recoveryKey(run: Journal, output: Output) -> RecoveryKey? {
        guard let destination = run.destination, let fingerprint = output.inputFingerprint else { return nil }
        return .init(jobID: run.jobID, scope: run.scope, destination: destination,
            childIDs: output.childIDs, fingerprint: fingerprint)
    }

    static func recover(priorRuns: [Journal], jobID: UUID, scope: Scope, directory: URL,
                        childIDs: [UUID], inputFingerprint: String?, srt: String,
                        excludingFilenames: Set<String> = []) async throws -> Recovery? {
        guard let inputFingerprint else { return nil }
        return try await utility {
            let destination = directory.resolvingSymlinksInPath().standardizedFileURL.path
            let expectedSRT = dataProof(Data(srt.utf8))
            for run in priorRuns where run.jobID == jobID && run.scope == scope && run.destination == destination
                && ["running", "failed", "cancelled"].contains(run.state) {
                for output in run.outputs where output.childIDs == childIDs && output.inputFingerprint == inputFingerprint
                    && !excludingFilenames.contains(output.filename) {
                    try Task.checkCancellation()
                    guard let movie = safeLeaf(output.filename, in: directory), movie.pathExtension.lowercased() == "mov",
                          (try? cancellableProof(at: movie)) == output.proof else { continue }
                    let subtitle = movie.deletingPathExtension().appendingPathExtension("srt")
                    guard output.subtitleFilename == nil || output.subtitleFilename == subtitle.lastPathComponent,
                          !((try? subtitle.resourceValues(forKeys: [.isSymbolicLinkKey]).isSymbolicLink) ?? false) else { continue }
                    if FileManager.default.fileExists(atPath: subtitle.path) {
                        guard let actual = try? cancellableProof(at: subtitle), actual == expectedSRT,
                              output.subtitleProof == nil || output.subtitleProof == actual else { continue }
                        var proven = output
                        proven.subtitleFilename = subtitle.lastPathComponent
                        proven.subtitleProof = actual
                        return Recovery(runID: run.id, ancestors: run.resumedRunIDs, output: proven, needsSubtitle: false)
                    }
                    return Recovery(runID: run.id, ancestors: run.resumedRunIDs, output: output, needsSubtitle: true)
                }
            }
            return nil
        }
    }

    private nonisolated struct FingerprintChild: Codable, Sendable {
        let id: UUID
        let name: String
        let clips: [AISSProjectMappedClip]
        let fps: Double
        let outputFPS: Double
        let media: [BatchCaptionQueueFileProof]
    }
    private nonisolated struct FingerprintCue: Codable, Sendable {
        let start: Int64
        let startScale: Int32
        let end: Int64
        let endScale: Int32
        let text: String
    }
    private nonisolated struct FingerprintInput: Codable, Sendable {
        let policy: String
        let children: [FingerprintChild]
        let width: Double
        let height: Double
        let captions: [FingerprintCue]
    }
    static func inputFingerprint(children: [PreparedChild], renderSize: CGSize, cues: [SmartCutSubtitleCue],
                                 mediaProofs: inout TaptionFileProofMemo) async throws -> String? {
        var inputs: [FingerprintChild] = []
        for child in children {
            var proofs: [BatchCaptionQueueFileProof] = []
            for asset in child.assets {
                guard let asset = asset as? AVURLAsset, asset.url.isFileURL else { return nil }
                let previousMemo = mediaProofs
                let url = asset.url
                let (proof, updatedMemo) = try await utility {
                    var memo = previousMemo
                    let proof = try memo.proof(at: url)
                    return (proof, memo)
                }
                mediaProofs = updatedMemo
                proofs.append(proof)
            }
            inputs.append(.init(id: child.id, name: child.name, clips: child.clips,
                fps: child.fps, outputFPS: child.outputFPS, media: proofs))
        }
        let input = FingerprintInput(policy: "cut-recovery-v1:\(AppVersion.current):\(AppVersion.initialBuildNumber)",
            children: inputs, width: renderSize.width, height: renderSize.height, captions: cues.map {
                .init(start: $0.start.value, startScale: $0.start.timescale,
                    end: $0.end.value, endScale: $0.end.timescale, text: $0.text)
            })
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        return dataProof(try encoder.encode(input)).sha256
    }
    static func finishSubtitle(outputIndex: Int, journal: inout Journal, directory: URL, text: String) async throws {
        guard journal.outputs.indices.contains(outputIndex),
              let movie = safeLeaf(journal.outputs[outputIndex].filename, in: directory) else {
            throw BatchCaptionQueueError.invalidSnapshot
        }
        let url = movie.deletingPathExtension().appendingPathExtension("srt")
        let proof = try await utility {
            try Data(text.utf8).write(to: url, options: .withoutOverwriting)
            return try cancellableProof(at: url)
        }
        journal.outputs[outputIndex].subtitleFilename = url.lastPathComponent
        journal.outputs[outputIndex].subtitleProof = proof
    }
    private nonisolated static func safeLeaf(_ name: String, in directory: URL) -> URL? {
        guard !name.isEmpty, name != ".", name != "..", !name.contains("/"), !name.contains("\\") else { return nil }
        let url = directory.appendingPathComponent(name)
        guard !((try? url.resourceValues(forKeys: [.isSymbolicLinkKey]).isSymbolicLink) ?? false) else { return nil }
        return url
    }
    private nonisolated static func dataProof(_ data: Data) -> BatchCaptionQueueFileProof {
        TaptionFileIntegrity.proof(of: data)
    }
    private nonisolated static func cancellableProof(at url: URL) throws -> BatchCaptionQueueFileProof {
        try TaptionFileIntegrity.proof(at: url)
    }
    private nonisolated static func utility<T: Sendable>(_ work: @escaping @Sendable () throws -> T) async throws -> T {
        let task = Task.detached(priority: .utility, operation: work)
        return try await withTaskCancellationHandler(operation: { try await task.value }, onCancel: { task.cancel() })
    }
    private static func persist(_ journal: Journal, external: URL, receipt: URL) async throws {
        // App-owned receipt is authoritative; external JSON alone cannot admit recovery.
        try await write(journal, at: receipt)
        try await write(journal, at: external)
    }

    private static func child(_ id: UUID, in children: [PreparedChild]) throws -> PreparedChild {
        guard let child = children.first(where: { $0.id == id }) else { throw BatchCaptionQueueError.invalidSnapshot }
        return child
    }
    static func outputGroups(scope: Scope, itemIDs: [UUID]) throws -> [[UUID]] {
        guard Set(itemIDs).count == itemIDs.count else { throw BatchCaptionQueueError.invalidSnapshot }
        guard !itemIDs.isEmpty else { return [] }
        var groups: [[UUID]] = []
        if scope != .combined { groups += itemIDs.map { [$0] } }
        if scope != .individual { groups.append(itemIDs) }
        return groups
    }
    static func srt(_ cues: [SmartCutSubtitleCue]) -> String {
        func timestamp(_ time: CMTime) -> String {
            let ms = max(0, CMTimeConvertScale(time, timescale: 1000, method: .roundTowardZero).value)
            return String(format: "%02lld:%02lld:%02lld,%03lld", ms / 3_600_000,
                ms / 60_000 % 60, ms / 1000 % 60, ms % 1000)
        }
        return cues.enumerated().map { index, cue in
            "\(index + 1)\n\(timestamp(cue.start)) --> \(timestamp(cue.end))\n\(cue.text)\n"
        }.joined(separator: "\n")
    }
    static func offsetCues(_ cues: [SmartCutSubtitleCue], duration: CMTime, offset: CMTime) -> [SmartCutSubtitleCue] {
        SmartCutSubtitleTrack.normalizedCues(cues, duration: duration).map {
            .init(start: CMTimeAdd(offset, $0.start), end: CMTimeAdd(offset, $0.end), text: $0.text)
        }
    }
    private static func write(_ journal: Journal, at url: URL) async throws {
        try await Task.detached(priority: .utility) {
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try JSONEncoder().encode(journal).write(to: url, options: .atomic)
        }.value
    }
}

extension CollectionCutExportCoordinator {
    /// Key paths of every `@Published` property, built at launch by
    /// `PublishedKeyPathPrewarm` (generated, REL1116ALL).
    static func publishedKeyPathsForPrewarm() -> [AnyKeyPath] {
        [
            \CollectionCutExportCoordinator.isRunning,
            \CollectionCutExportCoordinator._isRunning,
            \CollectionCutExportCoordinator.progress,
            \CollectionCutExportCoordinator._progress
        ]
    }
}
