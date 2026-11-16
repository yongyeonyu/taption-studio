import Combine
import TaptionCoreEngine
import Foundation

/// Transient start intent. Queue/project persistence and renderer ownership stay
/// with their existing coordinators; destinations live only for this run.
@MainActor
final class BatchCaptionQueueRunCoordinator: ObservableObject {
    enum Video: String, CaseIterable, Hashable {
        case subtitleVideo, burnedVideo, cutVideo
        var title: String {
            switch self {
            case .subtitleVideo: BatchCaptionQueueStrings.subtitleVideoOutput
            case .burnedVideo: BatchCaptionQueueStrings.burnedVideoOutput
            case .cutVideo: BatchCaptionQueueStrings.cutVideoOutput
            }
        }
    }
    enum Output: Equatable { case srt, video(Video) }
    enum Phase: Equatable {
        case idle, captionChoice, destination(Output), folder(Output), authorizing, processing, paused, exporting(Output)
    }
    struct Delivery {
        let output: Output
        let destination: CollectionQueueOutputCoordinator.Destination
        let directory: URL?
    }
    typealias Completion = @MainActor (Result<Void, Error>) -> Void
    var export: (Delivery, @escaping Completion) -> Bool = { _, _ in false }
    var cancelExport: () -> Void = {}
    var protectEditorBeforeRegeneration: () async throws -> Void = {}
    var authorizePhotos: () async throws -> Void = { try await BatchCaptionQueuePhotosDelivery.ensureReadWriteAccess() }

    @Published private(set) var selectedVideos: Set<Video> = []
    @Published private(set) var phase: Phase = .idle
    var intentID: UUID? { token }
    var isActive: Bool { phase != .idle }
    var isChoosingDestination: Bool { if case .destination = phase { true } else { false } }
    var isChoosingFolder: Bool { if case .folder = phase { true } else { false } }
    var isChoosingCaptionSource: Bool { phase == .captionChoice }
    var destinationTitle: String {
        if isChoosingCaptionSource { return BatchCaptionQueueStrings.captionChoiceTitle }
        if case .destination(.video(let video)) = phase { return video.title }
        return BatchCaptionQueueStrings.srtFolder
    }
    private weak var queue: BatchCaptionQueueCoordinator?
    private var token: UUID?
    private var jobID: UUID?
    private var outputs: [Output] = []
    private var deliveries: [Delivery] = []
    private var accessed: [URL] = []
    private var requiresProcessing = false
    private var retryFailed = false
    private var beginProcessing: ((Bool) -> Void)?
    private var authorizationTask: Task<Void, Never>?
    private(set) var preparationSession: BatchCaptionQueueOutputPreparationSession?
    private(set) var captionChoice: SubtitleVideoCaptionChoice = .reuse
    private(set) var regenerationInputs: [BatchCaptionQueueSubtitleRegenerationInput] = []

    func toggle(_ video: Video) {
        guard !isActive else { return }
        if !selectedVideos.insert(video).inserted { selectedVideos.remove(video) }
    }

    func resetSelection() { if !isActive { selectedVideos = [] } }

    func canStart(queue: BatchCaptionQueueCoordinator, retryFailed: Bool = false) -> Bool {
        if phase == .paused { return queue.job.id == jobID && queue.canResume }
        guard !isActive else { return false }
        return retryFailed ? queue.canRetryFailed
            : queue.canStartOrResume || (queue.canEditQueue && queue.job.items.contains(where: \.canOpen))
    }

    func requestStart(queue: BatchCaptionQueueCoordinator, retryFailed: Bool = false,
                      beginProcessing: @escaping (Bool) -> Void) {
        guard canStart(queue: queue, retryFailed: retryFailed), queue.canBeginProcessing() else { return }
        if phase == .paused {
            phase = .processing
            continueProcessing()
            return
        }
        self.queue = queue
        requiresProcessing = retryFailed || queue.remainingCount > 0
        self.retryFailed = retryFailed
        captionChoice = .reuse
        regenerationInputs = []
        jobID = queue.job.id
        token = UUID()
        preparationSession = BatchCaptionQueueOutputPreparationSession()
        self.beginProcessing = beginProcessing
        outputs = [.srt] + Video.allCases.filter { selectedVideos.contains($0) }.map(Output.video)
        deliveries = []
        queue.isCollapsed = false
        queue.beginForegroundOpen(token!)
        if !selectedVideos.isDisjoint(with: [.subtitleVideo, .burnedVideo]),
           queue.job.items.contains(where: \.offersExistingCaptions) {
            phase = .captionChoice
            queue.isOutputMenuPresented = true
        } else {
            presentNextDestination()
        }
    }

    func chooseCaptions(_ choice: SubtitleVideoCaptionChoice) {
        guard phase == .captionChoice, let queue, queue.job.id == jobID, !queue.isPanelDismissed else { return }
        captionChoice = choice
        if choice == .regenerate { requiresProcessing = true; retryFailed = false }
        AutomationLogger.shared.log("caption_queue_output_caption_choice", fields: [
            "job_id": .string(queue.job.id.uuidString), "choice": .string(choice.rawValue),
            "existing_item_count": .int(queue.job.items.filter(\.offersExistingCaptions).count)
        ])
        presentNextDestination()
    }

    func choose(_ destination: CollectionQueueOutputCoordinator.Destination) {
        guard case .destination(let output) = phase, let queue else { return }
        guard output != .srt || destination == .files else { return }
        queue.isOutputMenuPresented = false
        if destination == .files {
            // One folder per run: later outputs reuse the first chosen Files folder.
            if let folder = deliveries.first(where: { $0.destination == .files })?.directory {
                deliveries.append(.init(output: output, destination: .files, directory: folder))
                presentNextDestination()
                return
            }
            phase = .folder(output)
            queue.pickerPurpose = .queueOutputFolder
        } else {
            deliveries.append(.init(output: output, destination: .photos, directory: nil))
            presentNextDestination()
        }
    }

    func chooseFolder(_ directory: URL) {
        guard case .folder(let output) = phase, let queue, queue.job.id == jobID else { cancel(); return }
        if directory.startAccessingSecurityScopedResource() { accessed.append(directory) }
        var isDirectory: ObjCBool = false
        guard FileManager.default.fileExists(atPath: directory.path, isDirectory: &isDirectory), isDirectory.boolValue else {
            queue.message = BatchCaptionQueueStrings.projectFolderUnavailable
            cancel()
            return
        }
        deliveries.append(.init(output: output, destination: .files, directory: directory))
        presentNextDestination()
    }

    private func presentNextDestination() {
        guard let queue, queue.job.id == jobID, let token else { cancel(); return }
        if deliveries.count < outputs.count {
            phase = .destination(outputs[deliveries.count])
            queue.isOutputMenuPresented = true
            return
        }
        queue.isOutputMenuPresented = false
        phase = .authorizing
        authorizationTask = Task { @MainActor [weak self] in
            guard let self else { return }
            do {
                if self.deliveries.contains(where: { $0.destination == .photos }) { try await self.authorizePhotos() }
                try Task.checkCancellation()
                guard self.token == token, queue.job.id == self.jobID, !queue.isPanelDismissed else { return }
                if self.captionChoice == .regenerate {
                    try await self.protectEditorBeforeRegeneration()
                    try Task.checkCancellation()
                    guard self.token == token, queue.job.id == self.jobID, !queue.isPanelDismissed else { return }
                    let snapshot = queue.job
                    let inputJob = try queue.jobForCaptionRegeneration()
                    var inputs: [BatchCaptionQueueSubtitleRegenerationInput] = []
                    for item in snapshot.items where item.offersExistingCaptions {
                        inputs.append(try await queue.store.subtitleRegenerationInput(job: inputJob, item: item))
                        try Task.checkCancellation()
                        guard self.token == token, queue.job == snapshot, !queue.isPanelDismissed else { throw CancellationError() }
                    }
                    self.regenerationInputs = inputs
                }
                self.authorizationTask = nil
                queue.finishForegroundOpen(token)
                if self.requiresProcessing {
                    self.phase = .processing
                    self.continueProcessing()
                    if !queue.isRunning, !queue.isProjectFolderCreationPresented, queue.pickerPurpose == nil {
                        self.cancel()
                    }
                } else {
                    self.advanceOutput(index: 0, token: token)
                }
            } catch {
                guard self.token == token else { return }
                queue.message = error.localizedDescription
                self.cancel()
            }
        }
    }

    func continueProcessing() {
        guard phase == .processing, let queue, queue.job.id == jobID, !queue.isRunning else { return }
        beginProcessing?(retryFailed)
        if queue.isRunning {
            retryFailed = false
            regenerationInputs = []
        } else if !queue.isProjectFolderCreationPresented, queue.pickerPurpose == nil {
            // The queue declined to start (gate, fingerprint, folder); release
            // the editor/queue lock instead of holding `.processing` forever.
            phase = .paused
        }
    }

    /// Called only after the queue's terminal snapshot and cleanup have settled.
    func processingSettled() {
        guard let queue, queue.job.id == jobID, let token,
              phase == .processing || phase == .paused else { return }
        if queue.job.phase == .paused { phase = .paused; return }
        guard queue.job.phase == .completed, !queue.isPanelDismissed else { cancel(); return }
        advanceOutput(index: 0, token: token)
    }

    private func advanceOutput(index: Int, token: UUID) {
        guard self.token == token, let queue, queue.job.id == jobID, !queue.isPanelDismissed else { cancel(); return }
        guard queue.job.items.contains(where: \.canOpen) else { finish(); return }
        guard deliveries.indices.contains(index) else {
            if queue.failedCount > 0 { queue.message = BatchCaptionQueueStrings.finishedWithFailures }
            finish()
            return
        }
        let delivery = deliveries[index]
        phase = .exporting(delivery.output)
        let accepted = export(delivery) { [weak self] result in
            guard let self, self.token == token else { return }
            switch result {
            case .success: self.advanceOutput(index: index + 1, token: token)
            case .failure: self.finish()
            }
        }
        if !accepted {
            queue.message = BatchCaptionQueueStrings.unavailable
            finish()
        }
    }

    func cancel() {
        let wasExporting: Bool
        if case .exporting = phase { wasExporting = true } else { wasExporting = false }
        finish()
        if wasExporting { cancelExport() }
    }

    private func finish() {
        preparationSession?.invalidate()
        preparationSession = nil
        authorizationTask?.cancel()
        authorizationTask = nil
        if let token { queue?.finishForegroundOpen(token) }
        token = nil
        jobID = nil
        queue?.isOutputMenuPresented = false
        accessed.forEach { $0.stopAccessingSecurityScopedResource() }
        accessed = []
        outputs = []
        deliveries = []
        beginProcessing = nil
        regenerationInputs = []
        captionChoice = .reuse
        phase = .idle
    }
}

extension BatchCaptionQueueRunCoordinator {
    /// Key paths of every `@Published` property, built at launch by
    /// `PublishedKeyPathPrewarm` (generated, REL1116ALL).
    static func publishedKeyPathsForPrewarm() -> [AnyKeyPath] {
        [
            \BatchCaptionQueueRunCoordinator.selectedVideos,
            \BatchCaptionQueueRunCoordinator._selectedVideos,
            \BatchCaptionQueueRunCoordinator.phase,
            \BatchCaptionQueueRunCoordinator._phase
        ]
    }
}
