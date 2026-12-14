import Combine
import SwiftUI

/// Download state of the Cohere checkpoints. One shared owner, so a download
/// keeps going when the Auto Caption popup closes (CTR1208A03).
///
/// STTUNI1213 (owner 2026-12-13): the Cohere rows of the Auto Caption model
/// list (`STTRecognitionPopupView`) are the only surface that drives it. The
/// separate Cohere section that used to sit under the list is gone.
@MainActor
final class CohereTranscribeDownloadCenter: ObservableObject {
    static let shared = CohereTranscribeDownloadCenter()

    @Published private(set) var progress: [CohereTranscribeModelID: Double] = [:]
    @Published private(set) var failureMessage: [CohereTranscribeModelID: String] = [:]
    /// Bumped whenever a set was installed or deleted.
    @Published private(set) var installRevision = 0

    private var tasks: [CohereTranscribeModelID: Task<Void, Never>] = [:]

    func isDownloading(_ id: CohereTranscribeModelID) -> Bool { tasks[id] != nil }

    func download(_ id: CohereTranscribeModelID) {
        guard tasks[id] == nil else { return }
        failureMessage[id] = nil
        progress[id] = 0
        tasks[id] = Task { [weak self] in
            var failure: CohereTranscribeModelInstaller.InstallError?
            do {
                _ = try await CohereTranscribeModelInstaller.download(id) { fraction in
                    Task { @MainActor [weak self] in
                        guard let self, self.tasks[id] != nil else { return }
                        self.progress[id] = max(self.progress[id] ?? 0, fraction)
                    }
                }
            } catch let error as CohereTranscribeModelInstaller.InstallError {
                failure = error
            } catch {
                failure = .downloadFailed(path: "")
            }
            guard let self else { return }
            self.tasks[id] = nil
            self.progress[id] = nil
            self.failureMessage[id] = failure?.errorDescription
            self.installRevision += 1
            AutomationLogger.shared.log("cohere_transcribe_model_download", fields: [
                "model_id": .string(id.rawValue),
                "status": .string(failure == nil ? "installed" : "failed"),
                "failure_category": .string(failure?.logCategory ?? "")
            ])
        }
    }

    func cancelDownload(_ id: CohereTranscribeModelID) {
        tasks[id]?.cancel()
    }

    func delete(_ id: CohereTranscribeModelID) {
        guard tasks[id] == nil else { return }
        CohereTranscribeModelInstaller.delete(id)
        failureMessage[id] = nil
        installRevision += 1
    }
}
