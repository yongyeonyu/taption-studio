import AVFoundation
import Combine
import Foundation
import UIKit

/// Explicit exports from completed queue cards. The queue's automatic delivery
/// receipts are left untouched; each request reads proof-checked edit snapshots.
@MainActor
final class CollectionQueueOutputCoordinator: ObservableObject {
    enum Scope: Equatable, Sendable { case individual, combined }
    enum Kind: Equatable, Sendable { case subtitleVideo, burnedVideo, srt }
    enum Destination: Equatable, Sendable { case photos, files }

    struct Request: Sendable {
        let scope: Scope
        let kind: Kind
        let destination: Destination
    }

    @Published private(set) var isRunning = false
    @Published private(set) var progress = 0.0
    var pendingRequest: Request?

    private var task: Task<Void, Never>?
    private var observers = Set<AnyCancellable>()

    init() {
        for name in [Notification.Name.taptionContinuedAnalysisExpired,
                     UIApplication.didReceiveMemoryWarningNotification] {
            NotificationCenter.default.publisher(for: name).sink { [weak self] _ in
                Task { @MainActor in self?.cancel() }
            }.store(in: &observers)
        }
        NotificationCenter.default.publisher(for: ProcessInfo.thermalStateDidChangeNotification)
            .sink { [weak self] _ in
                Task { @MainActor in
                    if AdaptiveResourceGovernor.shared.currentThermalState == .critical { self?.cancel() }
                }
            }.store(in: &observers)
        NotificationCenter.default.publisher(for: UIApplication.didEnterBackgroundNotification)
            .sink { [weak self] _ in
                Task { @MainActor in
                    if !ContinuedAnalysisTaskCoordinator.shared.allowsBackgroundGPU { self?.cancel() }
                }
            }.store(in: &observers)
    }

    func cancel() { task?.cancel() }

    func start(queue: BatchCaptionQueueCoordinator, directory: URL?,
               prepare: @escaping @MainActor (BatchCaptionQueueJob, BatchCaptionQueueItem) async throws -> CollectionCutExportCoordinator.PreparedChild,
               protectEditor: @escaping @MainActor () async throws -> Void,
               style: SubtitleStyleSettings, canvas: VideoCanvasDisplaySettings) {
        guard !isRunning, let request = pendingRequest, queue.canEditQueue,
              queue.canBeginProcessing(), request.destination == .photos || directory != nil,
              request.kind != .srt || request.destination == .files else { return }
        pendingRequest = nil
        let job = queue.job
        let items = Self.orderedItems(job.items.filter(\.canOpen))
        guard !items.isEmpty else { return }
        let operationID = UUID()
        queue.beginForegroundOpen(operationID)
        isRunning = true
        progress = 0
        task = Task { @MainActor [weak self] in
            guard let self else { return }
            var accessed: [URL] = []
            var skippedWithoutSubtitles = false
            if let directory, directory.startAccessingSecurityScopedResource() { accessed.append(directory) }
            defer {
                accessed.forEach { $0.stopAccessingSecurityScopedResource() }
                queue.finishForegroundOpen(operationID)
                self.task = nil
                self.isRunning = false
            }
            do {
                if request.destination == .photos {
                    try await BatchCaptionQueuePhotosDelivery.ensureReadWriteAccess()
                }
                try await protectEditor()
                var children: [CollectionCutExportCoordinator.PreparedChild] = []
                for item in items {
                    try Task.checkCancellation()
                    guard queue.job.id == job.id else { throw CancellationError() }
                    let child = try await prepare(job, item)
                    accessed.append(contentsOf: child.accessURLs)
                    children.append(child)
                }
                let batches = request.scope == .individual ? children.map { [$0] } : [children]
                for (index, batch) in batches.enumerated() {
                    try Task.checkCancellation()
                    let plan = try Self.plan(for: batch)
                    let baseName = request.scope == .combined ? "TaptionCollection" : Self.stem(batch[0].name)
                    let sourceSize = batch[0].sourceSize
                    let renderSize = canvas.canvasSize(sourceSize: sourceSize)
                    let outputURL: URL
                    if request.kind == .srt {
                        let staging = try TaptionTemporaryWorkspace.makeScopedDirectory(
                            in: TaptionTemporaryWorkspace.exportDirectory(), prefix: "queue-srt")
                        outputURL = staging.appendingPathComponent("\(baseName).srt")
                        do {
                            try Data(CollectionCutExportCoordinator.srt(plan.cues).utf8).write(to: outputURL, options: .atomic)
                        } catch {
                            try? FileManager.default.removeItem(at: staging)
                            throw error
                        }
                    } else if request.kind == .subtitleVideo {
                        guard !plan.subtitles.isEmpty else {
                            skippedWithoutSubtitles = true
                            self.progress = Double(index + 1) / Double(batches.count)
                            continue
                        }
                        let overlay = try SubtitleVideoExportRenderer.makePlan(
                            subtitles: plan.subtitles, settings: style, outputFormat: .mov,
                            widthMode: .matchLoadedVideo, customWidth: nil,
                            loadedVideoWidth: Int(renderSize.width), loadedVideoHeight: Int(renderSize.height),
                            loadedVideoDuration: CMTimeGetSeconds(plan.duration),
                            canvasSettings: Self.fixedCanvas(renderSize),
                            sourceDisplayName: baseName, fallbackBaseName: baseName, fps: batch[0].outputFPS)
                        outputURL = try await SubtitleVideoExportRenderer.renderSync(
                            plan: overlay, subtitles: plan.subtitles, settings: style,
                            reportProgress: { [weak self] value in
                                await MainActor.run { self?.progress = (Double(index) + value) / Double(batches.count) }
                            }, forceActualRenderInTests: true)
                    } else {
                        let runtime = try await CollectionCutCompositionBuilder.build(
                            segments: plan.segments, renderSize: renderSize,
                            fps: batch[0].outputFPS, displayName: baseName)
                        if plan.subtitles.isEmpty {
                            outputURL = try await BurnedSubtitleVideoExportRenderer.prepareAndRenderFlattenedVideo(
                                source: .runtimeAsset(runtime), outputFormat: .mov,
                                fallbackBaseName: baseName, fps: batch[0].outputFPS,
                                canvasSettings: Self.fixedCanvas(renderSize),
                                reportProgress: { [weak self] value in
                                    await MainActor.run { self?.progress = (Double(index) + value) / Double(batches.count) }
                                }).0
                        } else {
                            outputURL = try await BurnedSubtitleVideoExportRenderer.prepareAndRender(
                                source: .runtimeAsset(runtime), subtitles: plan.subtitles,
                                settings: style, outputFormat: .mov, fallbackBaseName: baseName,
                                fps: batch[0].outputFPS, canvasSettings: Self.fixedCanvas(renderSize),
                                reportProgress: { [weak self] value in
                                    await MainActor.run { self?.progress = (Double(index) + value) / Double(batches.count) }
                                }).0
                        }
                    }
                    defer { Self.removeOwnedStagingOutput(at: outputURL) }
                    try Task.checkCancellation()
                    let proof = try await Self.cancellableProof {
                        try BatchCaptionQueueStore.proof(at: outputURL)
                    }
                    try Task.checkCancellation()
                    switch request.destination {
                    case .files:
                        guard let directory else { throw BatchCaptionQueueError.invalidSnapshot }
                        let destination = Self.availableURL(for: outputURL.lastPathComponent, in: directory)
                        try await queue.store.deliverFile(from: outputURL, to: destination, proof: proof)
                    case .photos:
                        let identifier = try await PhotoLibraryVideoSavePipeline.saveVideo(
                            at: outputURL, originalFilename: outputURL.lastPathComponent)
                        guard try await BatchCaptionQueuePhotosDelivery.reconcile(
                            identifier: identifier, filename: outputURL.lastPathComponent, proof: proof) == identifier else {
                            throw BatchCaptionQueueError.ambiguousDelivery
                        }
                    }
                    try Task.checkCancellation()
                    self.progress = Double(index + 1) / Double(batches.count)
                }
                queue.message = skippedWithoutSubtitles
                    ? BatchCaptionQueueStrings.subtitleVideoSkippedNoSpeech
                    : BatchCaptionQueueStrings.completed
            } catch {
                queue.message = error is CancellationError ? BatchCaptionQueueStrings.stopped : error.localizedDescription
            }
        }
    }

    static func orderedItems(_ items: [BatchCaptionQueueItem]) -> [BatchCaptionQueueItem] {
        items.sorted {
            let comparison = $0.displayName.localizedStandardCompare($1.displayName)
            return comparison == .orderedSame ? $0.id.uuidString < $1.id.uuidString : comparison == .orderedAscending
        }
    }

    /// The file digest runs off the main actor, but its result may authorize
    /// delivery only while the foreground export task still owns that intent.
    static func cancellableProof(
        _ calculate: @escaping @Sendable () throws -> BatchCaptionQueueFileProof
    ) async throws -> BatchCaptionQueueFileProof {
        let proofTask = Task.detached(priority: .utility, operation: calculate)
        let proof = try await withTaskCancellationHandler {
            try await proofTask.value
        } onCancel: {
            proofTask.cancel()
        }
        try Task.checkCancellation()
        return proof
    }

    struct PlannedBatch {
        let duration: CMTime
        let segments: [SmartCutVideoSegment]
        let cues: [SmartCutSubtitleCue]
        let subtitles: [SubtitleSegment]
    }

    static func plan(for batch: [CollectionCutExportCoordinator.PreparedChild]) throws -> PlannedBatch {
        let timeline = try CollectionCutTimelinePlanner.plan(children: batch.map {
            .init(id: $0.id, clips: $0.clips, timelineFPS: $0.fps)
        })
        var segments: [SmartCutVideoSegment] = []
        for reference in timeline.clips {
            guard let child = batch.first(where: { $0.id == reference.childID }),
                  let clipIndex = child.clips.firstIndex(where: { $0.id == reference.clipID }),
                  child.assets.indices.contains(clipIndex) else { throw BatchCaptionQueueError.invalidSnapshot }
            segments.append(.init(asset: child.assets[clipIndex],
                sourceStart: reference.sourceRange.start, sourceEnd: reference.sourceRange.end,
                outputStart: reference.outputRange.start, outputEnd: reference.outputRange.end))
        }
        var cues: [SmartCutSubtitleCue] = []
        var subtitles: [SubtitleSegment] = []
        for child in batch {
            guard let first = timeline.clips.first(where: { $0.childID == child.id }),
                  let last = timeline.clips.last(where: { $0.childID == child.id }) else {
                throw BatchCaptionQueueError.invalidSnapshot
            }
            let duration = CMTimeSubtract(last.outputRange.end, first.outputRange.start)
            cues += CollectionCutExportCoordinator.offsetCues(child.cues,
                duration: duration, offset: first.outputRange.start)
            let offsetSeconds = CMTimeGetSeconds(first.outputRange.start)
            let durationSeconds = CMTimeGetSeconds(duration)
            var nextIndex = subtitles.count + 1
            let shifted = child.subtitles.compactMap { subtitle -> SubtitleSegment? in
                guard !subtitle.isGap, !subtitle.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
                let start = max(0, min(durationSeconds, subtitle.start))
                let end = max(start, min(durationSeconds, subtitle.end))
                guard end > start else { return nil }
                defer { nextIndex += 1 }
                return SubtitleSegment(id: subtitle.id, index: nextIndex,
                    start: offsetSeconds + start, end: offsetSeconds + end,
                    text: subtitle.text, speaker: subtitle.speaker,
                    speakerLineAssignments: subtitle.speakerLineAssignments,
                    speakerAvatarLinePerformances: subtitle.speakerAvatarLinePerformances,
                    source: subtitle.source)
            }
            subtitles.append(contentsOf: shifted)
        }
        return PlannedBatch(duration: timeline.duration, segments: segments,
            cues: SmartCutSubtitleTrack.normalizedCues(cues, duration: timeline.duration), subtitles: subtitles)
    }

    private static func fixedCanvas(_ size: CGSize) -> VideoCanvasDisplaySettings {
        VideoCanvasDisplaySettings(resolutionPreset: .custom, aspectRatioPreset: .custom,
            customWidth: Int(size.width), customHeight: Int(size.height),
            customAspectWidth: Int(size.width), customAspectHeight: Int(size.height))
    }

    private static func stem(_ name: String) -> String {
        let stem = URL(fileURLWithPath: name).deletingPathExtension().lastPathComponent
        return stem.isEmpty ? "TaptionVideo" : stem
    }

    static func availableURL(for filename: String, in directory: URL) -> URL {
        let original = directory.appendingPathComponent(filename)
        if !FileManager.default.fileExists(atPath: original.path) { return original }
        let stem = original.deletingPathExtension().lastPathComponent
        let ext = original.pathExtension
        for index in 2...10_000 {
            let name = "\(stem)_\(index)"
            let candidate = directory.appendingPathComponent(name).appendingPathExtension(ext)
            if !FileManager.default.fileExists(atPath: candidate.path) { return candidate }
        }
        return directory.appendingPathComponent("\(stem)_\(UUID().uuidString)").appendingPathExtension(ext)
    }

    private static func removeOwnedStagingOutput(at url: URL) {
        let directory = url.deletingLastPathComponent().standardizedFileURL
        let exportRoot = TaptionTemporaryWorkspace.exportDirectory().standardizedFileURL
        guard directory.deletingLastPathComponent() == exportRoot,
              ["queue-srt-", "subtitle-video-export-", "burned-subtitle-video-writer-export-"].contains(where: {
                  directory.lastPathComponent.hasPrefix($0)
              }) else { return }
        try? FileManager.default.removeItem(at: directory)
    }
}
