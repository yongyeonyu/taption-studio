import Combine
import Foundation
import TaptionSpeechRuntimeKit

/// Owns the Settings storage breakdown (STRGBD1206): which folders are
/// measured and the last measured result. Read-only; deleting models and
/// clearing caches stay with their existing owners.
@MainActor
final class StorageBreakdownCoordinator: ObservableObject {
    @Published private(set) var breakdown: AppStorageBreakdown = .empty
    @Published private(set) var isMeasuring = false

    private let makeRequest: @Sendable () -> AppStorageBreakdownRequest
    private var task: Task<Void, Never>?

    init(
        makeRequest: @escaping @Sendable () -> AppStorageBreakdownRequest = {
            StorageBreakdownCoordinator.appRequest()
        }
    ) {
        self.makeRequest = makeRequest
    }

    /// Measures off the main actor. A newer request replaces a running one, so
    /// the list never shows a result older than the last change.
    func refresh() {
        task?.cancel()
        isMeasuring = true
        let makeRequest = makeRequest
        task = Task { [weak self] in
            // A detached task does not inherit cancellation, so pass it on.
            let scan = Task.detached(priority: .utility) {
                AppStorageBreakdownScanner.scan(makeRequest())
            }
            let measured = await withTaskCancellationHandler {
                await scan.value
            } onCancel: {
                scan.cancel()
            }
            guard let self, !Task.isCancelled else { return }
            self.breakdown = measured
            self.isMeasuring = false
            self.task = nil
        }
    }

    /// Waits for the running measurement (tests).
    func waitUntilMeasured() async {
        await task?.value
    }

    /// The real app container. The model folders come from their owners, so a
    /// model that moves is still found here.
    nonisolated static func appRequest(
        fileManager: FileManager = .default
    ) -> AppStorageBreakdownRequest {
        func directory(_ search: FileManager.SearchPathDirectory) -> URL? {
            fileManager.urls(for: search, in: .userDomainMask).first
        }
        var models: [AppStorageBreakdownRequest.ModelDirectory] = []
        let whisperBase = ContentViewModel.whisperMenuModelBaseURL(fileManager: fileManager)
        let legacyWhisperBase = ContentViewModel.legacyWhisperMenuModelBaseURL(
            fileManager: fileManager
        )
        for descriptor in WhisperRecognitionModelCatalog.descriptors {
            for base in [whisperBase, legacyWhisperBase] {
                models.append(.init(
                    id: "whisper.\(descriptor.id.rawValue)",
                    name: descriptor.displayName,
                    url: ContentViewModel.whisperMenuModelDirectoryURL(
                        for: descriptor.id,
                        baseURL: base
                    )
                ))
            }
        }
        for descriptor in AIModelCatalogStore.descriptors {
            models.append(.init(
                id: "llm.\(descriptor.id.rawValue)",
                name: descriptor.displayName,
                url: AIModelInstaller.installDirectoryURL(
                    for: descriptor.id,
                    fileManager: fileManager
                )
            ))
        }
        for descriptor in SpeakerDiarizationEngineCatalog.descriptors {
            models.append(.init(
                id: "speaker.\(descriptor.id.rawValue)",
                name: descriptor.displayName,
                url: SpeakerDiarizationEngineModelInstaller.installDirectoryURL(
                    for: descriptor.id,
                    fileManager: fileManager
                )
            ))
        }
        return AppStorageBreakdownRequest(
            bundleURL: Bundle.main.bundleURL,
            documentsURL: directory(.documentDirectory),
            libraryURL: directory(.libraryDirectory),
            cachesURL: directory(.cachesDirectory),
            temporaryURL: fileManager.temporaryDirectory,
            coreMLCacheURL: TaptionManagedCacheWorkspace.e5rtCacheDirectory(
                fileManager: fileManager
            ),
            modelDirectories: models,
            modelRootURLs: [
                whisperBase.deletingLastPathComponent(),
                legacyWhisperBase.deletingLastPathComponent(),
                AIModelInstaller.baseURL(fileManager: fileManager),
                SpeakerDiarizationEngineModelInstaller.baseURL(fileManager: fileManager),
                TaptionFileStorageLayout.huggingFaceRootURL(fileManager: fileManager)
            ]
        )
    }
}
