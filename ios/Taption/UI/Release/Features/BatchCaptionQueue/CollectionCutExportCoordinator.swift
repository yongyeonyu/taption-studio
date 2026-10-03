import AVFoundation
import Combine
import Foundation
import UIKit

@MainActor
final class CollectionCutExportCoordinator: ObservableObject {
    enum Scope: String, Codable { case individual, combined, both }
    struct PreparedChild {
        let id: UUID
        let name: String
        let clips: [AISSProjectMappedClip]
        let assets: [AVAsset]
        let cues: [SmartCutSubtitleCue]
        let fps: Double
        let outputFPS: Double
        let sourceSize: CGSize
        let accessURLs: [URL]
    }
    private struct Output: Codable {
        let childIDs: [UUID]
        let filename: String
        let proof: BatchCaptionQueueFileProof
        let reencoded: Bool
        var subtitleFilename: String?
        var subtitleProof: BatchCaptionQueueFileProof?
    }
    private struct Journal: Codable {
        let id: UUID
        let jobID: UUID
        let scope: Scope
        var state: String
        var outputs: [Output] = []
        var error: String?
    }
    @Published private(set) var isRunning = false
    @Published private(set) var progress: Double = 0
    private var task: Task<Void, Never>?
    private var observers = Set<AnyCancellable>()
    private let usesContinuationLease: Bool
    var pendingScope: Scope?

    init(usesContinuationLease: Bool = true) {
        self.usesContinuationLease = usesContinuationLease
        for name in [Notification.Name.taptionContinuedAnalysisExpired,
                     UIApplication.didReceiveMemoryWarningNotification] {
            NotificationCenter.default.publisher(for: name).sink { [weak self] _ in
                Task { @MainActor in self?.cancel() }
            }.store(in: &observers)
        }
        NotificationCenter.default.publisher(for: UIApplication.didEnterBackgroundNotification).sink { [weak self] _ in
            Task { @MainActor in
                if !ContinuedAnalysisTaskCoordinator.shared.allowsBackgroundGPU { self?.cancel() }
            }
        }.store(in: &observers)
        NotificationCenter.default.publisher(for: ProcessInfo.thermalStateDidChangeNotification).sink { [weak self] _ in
            Task { @MainActor in
                if AdaptiveResourceGovernor.shared.currentThermalState == .critical { self?.cancel() }
            }
        }.store(in: &observers)
    }

    func cancel() { task?.cancel() }

    func start(queue: BatchCaptionQueueCoordinator, directory: URL,
               prepare: @escaping @MainActor (BatchCaptionQueueJob, BatchCaptionQueueItem) async throws -> PreparedChild,
               protectEditor: @escaping @MainActor () async throws -> Void,
               canvas: VideoCanvasDisplaySettings) {
        guard !isRunning, let scope = pendingScope, queue.canEditQueue,
              queue.canBeginProcessing() else { return }
        pendingScope = nil
        let job = queue.job
        let items = job.items.filter(\.canOpen)
        guard !items.isEmpty else { return }
        let id = UUID()
        queue.beginForegroundOpen(id)
        isRunning = true
        progress = 0
        let lease = usesContinuationLease
            ? ContinuedAnalysisTaskCoordinator.shared.begin(components: [.captionQueue], requiresGPU: true) : nil
        task = Task { @MainActor [weak self] in
            guard let self else { return }
            var journal = Journal(id: id, jobID: job.id, scope: scope, state: "running")
            let journalURL = directory.appendingPathComponent("collection-cut-\(id.uuidString).json")
            var accessed: [URL] = []
            if directory.startAccessingSecurityScopedResource() { accessed.append(directory) }
            defer {
                accessed.forEach { $0.stopAccessingSecurityScopedResource() }
                queue.finishForegroundOpen(id)
                self.isRunning = false
                self.task = nil
                if let lease {
                    ContinuedAnalysisTaskCoordinator.shared.finish(.captionQueue,
                        success: journal.state == "completed", lease: lease)
                }
            }
            do {
                try await protectEditor()
                try await Self.write(journal, at: journalURL)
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
                                self?.progress = (Double(index) + value) / Double(batches.count)
                            }
                        })
                    let proof = try await Task.detached(priority: .utility) {
                        try BatchCaptionQueueStore.proof(at: result.outputURL)
                    }.value
                    journal.outputs.append(.init(childIDs: batch.map(\.id), filename: result.outputURL.lastPathComponent,
                        proof: proof, reencoded: strategy == .reencode))
                    try await Self.write(journal, at: journalURL)
                    try Task.checkCancellation()
                    let srtURL = result.outputURL.deletingPathExtension().appendingPathExtension("srt")
                    let srt = Self.srt(cues)
                    let srtProof = try await Task.detached(priority: .utility) {
                        try Data(srt.utf8).write(to: srtURL, options: .withoutOverwriting)
                        return try BatchCaptionQueueStore.proof(at: srtURL)
                    }.value
                    journal.outputs[journal.outputs.count - 1].subtitleFilename = srtURL.lastPathComponent
                    journal.outputs[journal.outputs.count - 1].subtitleProof = srtProof
                    try await Self.write(journal, at: journalURL)
                }
                try Task.checkCancellation()
                journal.state = "completed"
                self.progress = 1
                queue.message = BatchCaptionQueueStrings.completed
            } catch {
                journal.state = error is CancellationError ? "cancelled" : "failed"
                journal.error = String(describing: error)
                queue.message = error is CancellationError ? BatchCaptionQueueStrings.stopped : error.localizedDescription
            }
            do { try await Self.write(journal, at: journalURL) }
            catch { queue.message = error.localizedDescription }
        }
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
