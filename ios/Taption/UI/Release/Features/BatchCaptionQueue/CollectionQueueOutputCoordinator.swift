import AVFoundation
import TaptionFileSupportKit
import Combine
import Foundation
import TaptionCoreEngine
import UIKit

/// Explicit exports from completed queue cards. The queue's automatic delivery
/// receipts are left untouched; each request reads proof-checked edit snapshots.
@MainActor
final class CollectionQueueOutputCoordinator: ObservableObject {
    enum Scope: Equatable, Sendable { case individual, combined }
    enum Kind: Equatable, Sendable {
        case subtitleVideo, burnedVideo, srt, webVTT
        var subtitleExtension: String? {
            switch self {
            case .srt: "srt"
            case .webVTT: "vtt"
            default: nil
            }
        }
    }
    enum Destination: Equatable, Sendable { case photos, files }

    struct Request: Sendable {
        let scope: Scope
        let kind: Kind
        let destination: Destination
    }

    @Published private(set) var isRunning = false
    @Published private(set) var progress = 0.0
    @Published private(set) var activity: CollectionQueueOutputActivity?
    var pendingRequest: Request?
    private var activeOperationID: UUID?
    private var lastLoggedProgressBucket = -1

    func dismissActivity() { if !isRunning { activity = nil } }

    private func publish(_ stage: CollectionQueueOutputActivity.Stage, filename: String,
                         position: Int, total: Int, progress value: Double? = nil,
                         frames: Int = 0, totalFrames: Int = 0, detail: String? = nil) {
        let changed = activity?.stage != stage || activity?.filename != filename
        activity = .init(stage: stage, filename: filename, position: position, total: total,
            stageStartedAt: changed ? Date() : activity?.stageStartedAt ?? Date(),
            completedFrames: frames, totalFrames: totalFrames, detail: detail)
        if stage == .completed {
            progress = TaptionOutputProgressPolicy.terminal(previous: progress, succeeded: true)
        } else if let value {
            progress = TaptionOutputProgressPolicy.active(candidate: value, previous: progress)
        }
        let bucket = Int(progress * 20)
        if changed || bucket != lastLoggedProgressBucket {
            lastLoggedProgressBucket = bucket
            AutomationLogger.shared.log("caption_queue_output_activity", fields: [
                "operation_id": .string(activeOperationID?.uuidString ?? ""), "stage": .string(stage.rawValue),
                "filename": .string(filename), "current": .int(position), "total": .int(total),
                "progress": .double(progress), "completed_frames": .int(frames), "total_frames": .int(totalFrames)
            ])
        }
    }

    private var task: Task<Void, Never>?
    private var observers = Set<AnyCancellable>()
    /// THM018: the child export loops pace themselves at `.critical`; this
    /// run is abandoned only after a sustained critical stretch.
    let thermalEscalation = ThermalCancelEscalation()
    private let usesContinuationLease: Bool
    private let continuationCoordinator: ContinuedAnalysisTaskCoordinator

    init(
        usesContinuationLease: Bool = true,
        continuationCoordinator: ContinuedAnalysisTaskCoordinator = .shared
    ) {
        self.usesContinuationLease = usesContinuationLease
        self.continuationCoordinator = continuationCoordinator
        NotificationCenter.default.publisher(for: .taptionContinuedAnalysisExpired)
            .sink { [weak self] notification in
                guard let self else { return }
                if let sender = notification.object as? ContinuedAnalysisTaskCoordinator,
                   sender !== self.continuationCoordinator {
                    return
                }
                Task { @MainActor in self.cancel() }
            }.store(in: &observers)
        NotificationCenter.default.publisher(for: UIApplication.didReceiveMemoryWarningNotification)
            .sink { [weak self] _ in
                Task { @MainActor in self?.cancel() }
            }.store(in: &observers)
        NotificationCenter.default.publisher(for: ProcessInfo.thermalStateDidChangeNotification)
            .sink { [weak self] _ in
                Task { @MainActor in
                    self?.thermalEscalation.handle(AdaptiveResourceGovernor.shared.currentThermalState)
                }
            }.store(in: &observers)
        thermalEscalation.onCancel = { [weak self] in self?.cancel() }
        NotificationCenter.default.publisher(for: UIApplication.didEnterBackgroundNotification)
            .sink { [weak self] _ in
                Task { @MainActor in
                    // A4: continue queue output in background using CPU CIContext
                    // fallback + VideoToolbox hardware encoding instead of cancelling.
                    guard let self, self.isRunning else { return }
                    self.continuationCoordinator.logBackgroundGPUState(
                        context: "collection_queue_output_background_continuing"
                    )
                }
            }.store(in: &observers)
    }

    func cancel() { task?.cancel() }

    @discardableResult
    func start(queue: BatchCaptionQueueCoordinator, directory: URL?,
               prepare: @escaping @MainActor (BatchCaptionQueueJob, BatchCaptionQueueItem) async throws -> CollectionCutExportCoordinator.PreparedChild,
               prefetch: @escaping @MainActor (BatchCaptionQueueJob, BatchCaptionQueueItem) -> Void = { _, _ in },
               protectEditor: @escaping @MainActor () async throws -> Void,
               style: SubtitleStyleSettings, canvas: VideoCanvasDisplaySettings,
               completion: @escaping BatchCaptionQueueRunCoordinator.Completion = { _ in }) -> Bool {
        guard !isRunning, let request = pendingRequest, queue.canEditQueue,
              queue.canBeginProcessing(), request.destination == .photos || directory != nil,
              request.kind.subtitleExtension == nil || request.destination == .files else { return false }
        pendingRequest = nil
        let job = queue.job
        let items = Self.orderedItems(job.items.filter(\.canOpen))
        guard !items.isEmpty else { return false }
        let operationID = UUID()
        queue.beginForegroundOpen(operationID)
        isRunning = true
        progress = 0
        activeOperationID = operationID
        thermalEscalation.armForNewRun(AdaptiveResourceGovernor.shared.currentThermalState)
        lastLoggedProgressBucket = -1
        publish(.authorization, filename: items[0].displayName, position: 0, total: items.count)
        AutomationLogger.shared.log("caption_queue_output_started", fields: [
            "operation_id": .string(operationID.uuidString), "job_id": .string(job.id.uuidString),
            "scope": .string(String(describing: request.scope)),
            "kind": .string(String(describing: request.kind)),
            "destination": .string(String(describing: request.destination)),
            "item_count": .int(items.count)
        ])
        // SUB018: resolve the authored 100% width now, while the scene that owns
        // the output button is still foreground-active (see `exportSizing`).
        let operationContainerBounds = ContentViewModel.subtitleExportActiveWindowBounds()
        let continuationLease = usesContinuationLease
            ? continuationCoordinator.begin(components: [.captionQueue], requiresGPU: false)
            : nil
        task = Task { @MainActor [weak self] in
            guard let self else { return }
            var outcome: Result<Void, Error> = .success(())
            var accessed: [URL] = []
            var skippedWithoutSubtitles = false
            var wroteSRTWithTextArt = false
            var stage = "authorization"
            var preparingFilename: String?
            if let directory, directory.startAccessingSecurityScopedResource() { accessed.append(directory) }
            defer {
                accessed.forEach { $0.stopAccessingSecurityScopedResource() }
                queue.finishForegroundOpen(operationID)
                let succeeded: Bool
                if case .success = outcome { succeeded = true } else { succeeded = false }
                if let continuationLease {
                    self.continuationCoordinator.finish(
                        .captionQueue,
                        success: succeeded,
                        lease: continuationLease
                    )
                }
                self.task = nil
                self.isRunning = false
                self.activeOperationID = nil
                completion(outcome)
            }
            do {
                if request.destination == .photos {
                    try await BatchCaptionQueuePhotosDelivery.ensureReadWriteAccess()
                }
                stage = "protect_editor"
                self.publish(.protectEditor, filename: items[0].displayName, position: 0, total: items.count)
                try await protectEditor()
                @MainActor func prepareItem(_ item: BatchCaptionQueueItem, index: Int) async throws -> CollectionCutExportCoordinator.PreparedChild {
                    try Task.checkCancellation()
                    guard queue.job.id == job.id else { throw CancellationError() }
                    stage = "preparing"
                    preparingFilename = item.displayName
                    self.publish(.preparing, filename: item.displayName, position: index + 1, total: items.count,
                        progress: request.scope == .individual ? Double(index) / Double(items.count) : 0.2 * Double(index) / Double(items.count))
                    queue.message = "\(index + 1)/\(items.count) · \(item.displayName)"
                    AutomationLogger.shared.log("caption_queue_output_item_preparation", fields: [
                        "operation_id": .string(operationID.uuidString), "item_id": .string(item.id.uuidString),
                        "filename": .string(item.displayName), "current": .int(index + 1),
                        "total": .int(items.count), "status": .string("started")
                    ])
                    let child = try await prepare(job, item)
                    accessed.append(contentsOf: child.accessURLs)
                    self.publish(.preparing, filename: item.displayName, position: index + 1, total: items.count,
                        progress: request.scope == .individual ? (Double(index) + 0.2) / Double(items.count) : 0.2 * Double(index + 1) / Double(items.count))
                    AutomationLogger.shared.log("caption_queue_output_item_preparation", fields: [
                        "operation_id": .string(operationID.uuidString), "item_id": .string(item.id.uuidString),
                        "filename": .string(item.displayName), "subtitle_count": .int(child.subtitles.count),
                        "status": .string("completed")
                    ])
                    return child
                }
                let batchCount = request.scope == .individual ? items.count : 1
                let individual = request.scope == .individual
                let outputProgress: @Sendable (Int, Double) -> Double = { index, value in
                    individual ? (Double(index) + 0.2 + 0.8 * value) / Double(batchCount) : 0.2 + 0.8 * value
                }
                var combinedChildren: [CollectionCutExportCoordinator.PreparedChild] = []
                if !individual {
                    for (index, item) in items.enumerated() {
                        combinedChildren.append(try await prepareItem(item, index: index))
                    }
                }
                for index in 0..<batchCount {
                    try Task.checkCancellation()
                    let batch: [CollectionCutExportCoordinator.PreparedChild]
                    if individual { batch = [try await prepareItem(items[index], index: index)] }
                    else { batch = combinedChildren }
                    defer {
                        if individual {
                            let urls = batch.flatMap(\.accessURLs)
                            urls.forEach { $0.stopAccessingSecurityScopedResource() }
                            accessed.removeLast(urls.count)
                        }
                    }
                    preparingFilename = nil
                    stage = "planning"
                    let outputName = request.scope == .combined ? "TaptionCollection" : Self.stem(batch[0].name)
                    self.publish(.planning, filename: outputName, position: index + 1, total: batchCount)
                    let plan = try Self.plan(for: batch)
                    if individual, index + 1 < items.count { prefetch(job, items[index + 1]) }
                    let baseName = request.scope == .combined ? "TaptionCollection" : Self.stem(batch[0].name)
                    // The window bounds captured when the user pressed the output
                    // button stay the authored 100% for every item of this run;
                    // leaving the app mid-run must not shrink later glyphs.
                    let liveBounds = operationContainerBounds == nil
                        ? ContentViewModel.subtitleExportActiveWindowBounds() : nil
                    let containerBounds = operationContainerBounds ?? liveBounds
                    let sizing = Self.exportSizing(for: batch, fallbackStyle: style, fallbackCanvas: canvas,
                        containerBounds: containerBounds)
                    let renderSize = sizing.renderSize
                    let renderStyle = sizing.style
                    AutomationLogger.shared.log("caption_queue_output_sizing", fields: [
                        "operation_id": .string(operationID.uuidString), "filename": .string(baseName),
                        "style_source": .string(sizing.usesProjectStyle ? "project" : "editor_fallback"),
                        "canvas_source": .string(sizing.usesProjectCanvas ? "project" : "editor_fallback"),
                        "font_size": .int(renderStyle.fontSize),
                        "render_width": .int(Int(renderSize.width)), "render_height": .int(Int(renderSize.height)),
                        "presentation_reference_width": .double(Double(sizing.presentationReferenceWidth
                            ?? SubtitleOverlayPresentationMetrics.referenceVideoWidth)),
                        "reference_source": .string(sizing.presentationReferenceWidth == nil
                            ? "canonical_3840" : (operationContainerBounds != nil ? "window_at_run_start" : "window_live")),
                        "container_width": .double(Double(containerBounds?.width ?? 0)),
                        "container_height": .double(Double(containerBounds?.height ?? 0))
                    ])
                    queue.message = BatchCaptionQueueStrings.exporting
                    AutomationLogger.shared.log("caption_queue_output_batch_started", fields: [
                        "operation_id": .string(operationID.uuidString), "filename": .string(baseName),
                        "kind": .string(String(describing: request.kind)), "current": .int(index + 1),
                        "total": .int(batchCount), "subtitle_count": .int(plan.subtitles.count),
                        "duration_seconds": .double(CMTimeGetSeconds(plan.duration))
                    ])
                    let outputURL: URL
                    if let subtitleExtension = request.kind.subtitleExtension {
                        stage = "writing_subtitles"
                        self.publish(.writingSubtitles, filename: baseName, position: index + 1, total: batchCount)
                        let staging = try TaptionTemporaryWorkspace.makeScopedDirectory(
                            in: TaptionTemporaryWorkspace.exportDirectory(), prefix: "queue-srt")
                        outputURL = staging.appendingPathComponent("\(baseName).\(subtitleExtension)")
                        do {
                            let contents = request.kind == .webVTT
                                ? WebVTTFormatter.format(plan.subtitles, minimumCueDuration: 0)
                                : CollectionCutExportCoordinator.srt(plan.cues)
                            try Data(contents.utf8).write(to: outputURL, options: .atomic)
                            if request.kind == .srt, !wroteSRTWithTextArt {
                                wroteSRTWithTextArt = TextArtSRTExportNotice.containsTextArt(
                                    plan.cues.lazy.map(\.text))
                            }
                        } catch {
                            try? FileManager.default.removeItem(at: staging)
                            throw error
                        }
                    } else if request.kind == .subtitleVideo {
                        guard !plan.subtitles.isEmpty else {
                            skippedWithoutSubtitles = true
                            self.progress = TaptionOutputProgressPolicy.active(
                                candidate: outputProgress(index, 1), previous: self.progress)
                            continue
                        }
                        stage = "rendering_subtitle_video"
                        AutomationLogger.shared.log("caption_queue_output_render_started", fields: [
                            "operation_id": .string(operationID.uuidString), "stage": .string(stage)
                        ])
                        let overlay = try SubtitleVideoExportRenderer.makePlan(
                            subtitles: plan.subtitles, settings: renderStyle, outputFormat: .mov,
                            widthMode: .matchLoadedVideo, customWidth: nil,
                            loadedVideoWidth: Int(renderSize.width), loadedVideoHeight: Int(renderSize.height),
                            loadedVideoDuration: CMTimeGetSeconds(plan.duration),
                            canvasSettings: Self.fixedCanvas(renderSize),
                            presentationReferenceWidth: sizing.presentationReferenceWidth,
                            sourceDisplayName: baseName, fallbackBaseName: baseName, fps: batch[0].outputFPS)
                        outputURL = try await SubtitleVideoExportRenderer.renderSync(
                            plan: overlay, subtitles: plan.subtitles, settings: renderStyle,
                            reportProgress: { [weak self] value in
                                guard let self else { return }
                                await MainActor.run {
                                    guard self.activeOperationID == operationID else { return }
                                    let current = self.activity
                                    self.publish(current?.stage ?? .encoding, filename: baseName,
                                        position: index + 1, total: batchCount,
                                        progress: outputProgress(index, 0.9 * value),
                                        frames: Int(max(0, min(1, value)) * Double(current?.totalFrames ?? 0)),
                                        totalFrames: current?.totalFrames ?? 0)
                                }
                            }, reportActivity: { [weak self] activity in
                                guard let self else { return }
                                await MainActor.run {
                                    guard self.activeOperationID == operationID else { return }
                                    let stage: CollectionQueueOutputActivity.Stage
                                    switch activity.stage {
                                    case .preparingEncoder: stage = .preparingEncoder
                                    case .rasterizing: stage = .rasterizing
                                    case .encoding: stage = .encoding
                                    case .cooling: stage = .cooling
                                    case .finalizing: stage = .finalizing
                                    }
                                    self.publish(stage, filename: baseName, position: index + 1, total: batchCount,
                                        frames: activity.completedFrames, totalFrames: activity.totalFrames)
                                }
                            }, forceActualRenderInTests: true)
                    } else {
                        stage = "composing_video"
                        self.publish(.planning, filename: baseName, position: index + 1, total: batchCount)
                        let runtime = try await CollectionCutCompositionBuilder.build(
                            segments: plan.segments, renderSize: renderSize,
                            fps: batch[0].outputFPS, displayName: baseName)
                        stage = "rendering_burned_video"
                        self.publish(.encoding, filename: baseName, position: index + 1, total: batchCount)
                        AutomationLogger.shared.log("caption_queue_output_render_started", fields: [
                            "operation_id": .string(operationID.uuidString), "stage": .string(stage)
                        ])
                        if plan.subtitles.isEmpty {
                            outputURL = try await BurnedSubtitleVideoExportRenderer.prepareAndRenderFlattenedVideo(
                                source: .runtimeAsset(runtime), outputFormat: .mov,
                                fallbackBaseName: baseName, fps: batch[0].outputFPS,
                                canvasSettings: Self.fixedCanvas(renderSize),
                                reportProgress: { [weak self] value in
                                    guard let self else { return }
                                    await MainActor.run {
                                        guard self.activeOperationID == operationID else { return }
                                        let current = self.activity
                                        self.publish(current?.stage ?? .encoding, filename: baseName,
                                            position: index + 1, total: batchCount,
                                            progress: outputProgress(index, 0.9 * value),
                                            frames: Int(max(0, min(1, value)) * Double(current?.totalFrames ?? 0)),
                                            totalFrames: current?.totalFrames ?? 0)
                                    }
                                }).0
                        } else {
                            outputURL = try await BurnedSubtitleVideoExportRenderer.prepareAndRender(
                                source: .runtimeAsset(runtime), subtitles: plan.subtitles,
                                settings: renderStyle, outputFormat: .mov, fallbackBaseName: baseName,
                                fps: batch[0].outputFPS, canvasSettings: Self.fixedCanvas(renderSize),
                                presentationReferenceWidth: sizing.presentationReferenceWidth,
                                reportProgress: { [weak self] value in
                                    guard let self else { return }
                                    await MainActor.run {
                                        guard self.activeOperationID == operationID else { return }
                                        let current = self.activity
                                        self.publish(current?.stage ?? .encoding, filename: baseName,
                                            position: index + 1, total: batchCount,
                                            progress: outputProgress(index, 0.9 * value),
                                            frames: Int(max(0, min(1, value)) * Double(current?.totalFrames ?? 0)),
                                            totalFrames: current?.totalFrames ?? 0)
                                    }
                                }).0
                        }
                    }
                    defer { Self.removeOwnedStagingOutput(at: outputURL) }
                    try Task.checkCancellation()
                    stage = "verifying_output"
                    self.publish(.verifying, filename: outputURL.lastPathComponent, position: index + 1, total: batchCount,
                        progress: outputProgress(index, 0.9))
                    let proof = try await Self.cancellableProof {
                        try BatchCaptionQueueStore.proof(at: outputURL)
                    }
                    try Task.checkCancellation()
                    stage = "delivering"
                    self.publish(.delivering, filename: outputURL.lastPathComponent, position: index + 1, total: batchCount,
                        progress: outputProgress(index, 0.95))
                    // `availableURL` suffixes `_2`, `_3`… when an older output with
                    // the same name is already in the folder; log the final name so
                    // a stale file next to the new one is visible in the evidence.
                    var deliveredFilename = outputURL.lastPathComponent
                    switch request.destination {
                    case .files:
                        guard let directory else { throw BatchCaptionQueueError.invalidSnapshot }
                        let destination = Self.availableURL(for: outputURL.lastPathComponent, in: directory)
                        try await queue.store.deliverFile(from: outputURL, to: destination, proof: proof)
                        deliveredFilename = destination.lastPathComponent
                    case .photos:
                        let identifier = try await PhotoLibraryVideoSavePipeline.saveVideo(
                            at: outputURL, originalFilename: outputURL.lastPathComponent)
                        guard try await BatchCaptionQueuePhotosDelivery.reconcile(
                            identifier: identifier, filename: outputURL.lastPathComponent, proof: proof) == identifier else {
                            throw BatchCaptionQueueError.ambiguousDelivery
                        }
                    }
                    try Task.checkCancellation()
                    AutomationLogger.shared.log("caption_queue_output_delivered", fields: [
                        "operation_id": .string(operationID.uuidString),
                        "filename": .string(outputURL.lastPathComponent),
                        "delivered_filename": .string(deliveredFilename),
                        "current": .int(index + 1), "total": .int(batchCount)
                    ])
                    self.progress = TaptionOutputProgressPolicy.active(
                        candidate: outputProgress(index, 1), previous: self.progress)
                }
                self.publish(.completed, filename: self.activity?.filename ?? "", position: batchCount,
                    total: batchCount, progress: 1)
                queue.message = TextArtSRTExportNotice.queueOutputCompleted(
                    skippedWithoutSubtitles: skippedWithoutSubtitles,
                    wroteSRTWithTextArt: wroteSRTWithTextArt)
                AutomationLogger.shared.log("caption_queue_output_completed", fields: [
                    "operation_id": .string(operationID.uuidString),
                    "skipped_without_subtitles": .bool(skippedWithoutSubtitles)
                ])
            } catch {
                outcome = .failure(error)
                let previousActivity = self.activity
                let wasCancelled = Task.isCancelled || error is CancellationError
                self.publish(wasCancelled ? .cancelled : .failed,
                    filename: preparingFilename ?? previousActivity?.filename ?? "",
                    position: previousActivity?.position ?? 0, total: previousActivity?.total ?? items.count,
                    detail: error.localizedDescription)
                let failure = error as NSError
                let underlying = failure.userInfo[NSUnderlyingErrorKey] as? NSError
                AutomationLogger.shared.log("caption_queue_output_failed", fields: [
                    "operation_id": .string(operationID.uuidString), "stage": .string(stage),
                    "filename": .string(preparingFilename ?? previousActivity?.filename ?? ""), "error": .string(error.localizedDescription),
                    "error_domain": .string(failure.domain), "error_code": .int(failure.code),
                    "underlying_error_domain": .string(underlying?.domain ?? ""),
                    "underlying_error_code": .int(underlying?.code ?? 0),
                    "cancelled": .bool(wasCancelled)
                ])
                queue.message = wasCancelled ? BatchCaptionQueueStrings.stopped
                    : preparingFilename.map { "\($0)\n\(error.localizedDescription)" } ?? error.localizedDescription
            }
        }
        return true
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

    typealias PlannedBatch = CollectionQueueOutputPlan.Plan

    static func plan(for batch: [CollectionCutExportCoordinator.PreparedChild]) throws -> PlannedBatch {
        try CollectionQueueOutputPlan.make(for: batch)
    }

    /// SUB018: every input that sets burned glyph size for one output batch.
    /// The project's saved style/canvas win; the editor's live values are only
    /// the fallback for a snapshot without saved settings. The presentation
    /// reference is the same fullscreen aspect-fit width the editor export
    /// uses, so the queue no longer renders against the 3840 px canonical
    /// reference while the editor renders against the device window.
    struct ExportSizing: Equatable {
        let style: SubtitleStyleSettings
        let canvas: VideoCanvasDisplaySettings
        let renderSize: CGSize
        let presentationReferenceWidth: CGFloat?
        let usesProjectStyle: Bool
        let usesProjectCanvas: Bool
    }

    nonisolated static func exportSizing(for batch: [CollectionCutExportCoordinator.PreparedChild],
                                         fallbackStyle: SubtitleStyleSettings,
                                         fallbackCanvas: VideoCanvasDisplaySettings,
                                         containerBounds: CGRect?) -> ExportSizing {
        let first = batch.first
        let style = (first?.subtitleStyle ?? fallbackStyle).normalized
        let canvas = first?.videoCanvas ?? fallbackCanvas
        let sourceSize = first?.sourceSize ?? CGSize(width: 1920, height: 1080)
        let renderSize = canvas.canvasSize(sourceSize: sourceSize)
        let reference = containerBounds.flatMap {
            ContentViewModel.subtitleExportPresentationReferenceWidth(
                sourceSize: sourceSize, canvasSettings: canvas, containerBounds: $0)
        }
        return ExportSizing(style: style, canvas: canvas, renderSize: renderSize,
            presentationReferenceWidth: reference,
            usesProjectStyle: first?.subtitleStyle != nil, usesProjectCanvas: first?.videoCanvas != nil)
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

extension CollectionQueueOutputCoordinator {
    /// Key paths of every `@Published` property, built at launch by
    /// `PublishedKeyPathPrewarm` (generated, REL1116ALL).
    static func publishedKeyPathsForPrewarm() -> [AnyKeyPath] {
        [
            \CollectionQueueOutputCoordinator.isRunning,
            \CollectionQueueOutputCoordinator._isRunning,
            \CollectionQueueOutputCoordinator.progress,
            \CollectionQueueOutputCoordinator._progress,
            \CollectionQueueOutputCoordinator.activity,
            \CollectionQueueOutputCoordinator._activity
        ]
    }
}
